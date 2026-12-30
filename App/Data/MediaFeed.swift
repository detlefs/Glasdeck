import AppKit
import GlasdeckKit
import os

/// What plays in Music, Spotify or Radio Paradise. The first two send a message to all apps when
/// the title or the state changes; everything else is read with Apple events, after the user has
/// given the permission. Radio Paradise is read from its menu, see `RadioParadiseApp`.
@Observable @MainActor
final class MediaFeed {
    nonisolated enum Player: String, CaseIterable, Sendable {
        case music = "com.apple.Music", spotify = "com.spotify.client", radioParadise = "dev.rybr.radioparadise"
        var suite: String { self == .music ? "hook" : "spfy" }
        var message: Notification.Name? {
            switch self {
            case .music: .init("com.apple.Music.playerInfo")
            case .spotify: .init("com.spotify.client.PlaybackStateChanged")
            case .radioParadise: nil
            }
        }
        var isRunning: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: rawValue).isEmpty }
    }

    nonisolated enum Command { case playPause, next, previous }
    nonisolated enum Repeats: String, Sendable { case off = "kRpO", all = "kAll", one = "kRp1" }

    nonisolated struct State: Sendable, Equatable {
        var title = "", artist = "", album = ""
        var isPlaying = false
        /// Seconds; nil for radio stations.
        var duration: Double?
        /// Seconds at the time `measured`; nil without the permission.
        var position: Double?
        var measured = Date.now
        /// 0...1, of the player and not of the Mac.
        var volume: Double?
        var isShuffled: Bool?
        var repeats: Repeats?
        /// nil if the player does not offer it for this title.
        var isFavorite: Bool?
        /// Only of a radio, where the buttons change it instead of the title.
        var channel: String?

        func position(at date: Date) -> Double? {
            position.map { min($0 + (isPlaying ? max(date.timeIntervalSince(measured), 0) : 0), duration ?? .infinity) }
        }
    }

    private(set) var player: Player?
    private(set) var state = State()
    private(set) var cover: NSImage?
    /// The user has refused the control of the player.
    private(set) var isRefused = false
    /// macOS has not asked the user yet; until then there is only the title.
    private(set) var needsPermission = false

    /// A widget is in use. The players do not report changes of volume or position, so they are asked regularly.
    @ObservationIgnored var isNeeded = false {
        didSet {
            guard isNeeded != oldValue else { return }
            poll?.cancel()
            poll = !isNeeded ? nil : Task { [weak self] in
                while !Task.isCancelled {
                    await self?.refresh()
                    try? await Task.sleep(for: .seconds(5))
                }
            }
        }
    }

    @ObservationIgnored private var poll: Task<Void, Never>?
    /// Counts every change, so that an answer that was overtaken by one is dropped.
    @ObservationIgnored private var changes = 0
    /// Title the cover belongs to, and how often it was asked for in vain.
    @ObservationIgnored private var coverKey = ""
    @ObservationIgnored private var coverMisses = 0
    /// Song of the radio, and what its menu showed when it was loaded.
    @ObservationIgnored private var song: RadioParadise.Song?
    @ObservationIgnored private var songFor = (channel: "", label: "")
    @ObservationIgnored private var songTries = 0
    @ObservationIgnored private var lastAccess = Int(noErr)
    @ObservationIgnored private var isSimulated = false
    @ObservationIgnored private let log = Logger(subsystem: "de.feltedred.glasdeck", category: "media")

    init() {
        for player in Player.allCases {
            guard let message = player.message else { continue }
            DistributedNotificationCenter.default().addObserver(forName: message, object: nil, queue: .main) { [weak self] note in
                let info = note.userInfo ?? [:], length = (info["Total Time"] ?? info["Duration"]) as? Double
                let title = info["Name"] as? String ?? "", artist = info["Artist"] as? String ?? "", album = info["Album"] as? String ?? "", state = info["Player State"] as? String
                MainActor.assumeIsolated { self?.received(player, title: title, artist: artist, album: album, duration: length.map { $0 / 1000 }, state: state) }
            }
        }
    }

    private func received(_ player: Player, title: String, artist: String, album: String, duration: Double?, state name: String?) {
        // A paused player does not push away the one that is playing.
        if isSimulated || state.isPlaying && self.player != player && name != "Playing" { return }
        changes += 1
        if name == "Stopped" {
            clear()
        } else {
            let now = Date.now, isSame = self.player == player && state.title == title && state.artist == artist && state.album == album
            if self.player != player { state = State() }
            self.player = player
            state.position = isSame ? state.position(at: now) : state.position.map { _ in 0 }
            state.measured = now
            state.isPlaying = name == "Playing"
            if !isSame {
                (state.title, state.artist, state.album, state.isFavorite) = (title, artist, album, nil)
                state.duration = duration.flatMap { $0 > 0 ? $0 : nil }
            }
        }
        if isNeeded { Task { await refresh() } }
    }

    private func clear() {
        (player, state, cover, coverKey) = (nil, State(), nil, "")
    }

    /// The one that played last, else a running one.
    private var target: Player? {
        if let player, player.isRunning { return player }
        return Player.allCases.first(where: \.isRunning)
    }

    var icon: NSImage? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: (target ?? .music).rawValue).map { NSWorkspace.shared.icon(forFile: $0.path) }
    }

    // MARK: - Reading

    func refresh() async {
        guard !isSimulated else { return }
        changes += 1
        let change = changes
        if let player, !player.isRunning { clear() }
        // Radio Paradise does not report when it starts, so a silent player is not the only one asked.
        let others = state.isPlaying ? [] : Player.allCases.filter { $0 != player && $0.isRunning }
        var found: (player: Player, state: State)?, denied: Int?
        for candidate in [player].compactMap(\.self) + others {
            let access = await Self.access(candidate, asking: false)
            guard access == noErr else { denied = denied ?? access; continue }
            guard let state = candidate == .radioParadise ? await readRadio() : await Self.read(candidate) else { continue }
            if found == nil || state.isPlaying && found?.state.isPlaying == false { found = (candidate, state) }
        }
        guard change == changes else { return }
        let access = found == nil ? denied ?? Int(noErr) : Int(noErr)
        if access != lastAccess { log.notice("access: \(access)") }
        (lastAccess, needsPermission, isRefused) = (access, access == errAEEventWouldRequireUserConsent, access == errAEEventNotPermitted)
        guard let found else { return }
        var new = found.state
        // Music does not hand out every title of a stream; the last message has it then.
        if new.title.isEmpty, player == found.player {
            (new.title, new.artist, new.album, new.duration) = (state.title, state.artist, state.album, state.duration)
        }
        (player, state) = (found.player, new)
        await loadCover()
    }

    private func loadCover() async {
        guard let player else { return }
        let title = state.title, key = [player.rawValue, title, state.artist, state.album].joined(separator: "\n")
        if key != coverKey { (coverKey, coverMisses, cover) = (key, 0, nil) }
        guard cover == nil, coverMisses < 3 else { return }
        coverMisses += 1
        let image = await Self.cover(player, of: title, at: state.title == song?.title ? song?.cover : nil)
        if key == coverKey, let image { cover = NSImage(cgImage: image, size: .zero) }
    }

    /// The menu tells the channel and when the title changes, the server of the radio the rest. It is
    /// asked once per title, and a few times more while the menu still shows another one.
    private func readRadio() async -> State? {
        guard let reading = await Self.radio({ $0.read() }) else { return nil }
        var state = State(title: reading.channel, artist: "Radio Paradise", isPlaying: reading.isPlaying)
        state.channel = reading.channel
        // The app forgets the title after a pause of 15 s.
        guard !reading.label.isEmpty else { return state }
        if songFor.channel != reading.channel { song = nil }
        if songFor != (reading.channel, reading.label) { (songFor, songTries) = ((reading.channel, reading.label), 0) }
        if songTries < 5, let channel = RadioParadise.channels[reading.channel] {
            songTries += 1
            if let data = await Self.load(RadioParadise.url(channel: channel)), let new = try? RadioParadise.song(from: data), songFor == (reading.channel, reading.label) {
                song = new
                if reading.label.hasSuffix(new.title) { songTries = 5 }
            }
        }
        guard let song else { return state }
        (state.title, state.artist, state.album, state.duration) = (song.title, song.artist, song.album, song.duration)
        // A live stream goes on while it is silent, so there is no position to stop at.
        state.position = reading.isPlaying ? song.start.map { max(Date.now.timeIntervalSince($0), 0) } : nil
        return state
    }

    @concurrent nonisolated private static func radio<T: Sendable>(_ body: @Sendable (RadioParadiseApp) -> T?) async -> T? { RadioParadiseApp().flatMap(body) }

    @concurrent nonisolated private static func load(_ url: URL) async -> Data? {
        guard let (data, response) = try? await URLSession(configuration: .ephemeral).data(for: URLRequest(url: url, timeoutInterval: 15)), (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }

    /// Shows the question of macOS.
    func requestPermission() async {
        guard let target else { return }
        if target == .radioParadise { return ActionRunner.requestKeyPermission() }
        _ = await Self.access(target, asking: true)
        await refresh()
    }

    /// Waits for the answer of the user, therefore not on the main thread.
    @concurrent nonisolated private static func access(_ player: Player, asking: Bool) async -> Int {
        player == .radioParadise ? (AXIsProcessTrusted() ? 0 : errAEEventWouldRequireUserConsent) : AppleEvent(player).access(asking: asking)
    }

    /// nil if the permission is missing or nothing is loaded.
    @concurrent nonisolated private static func read(_ player: Player) async -> State? {
        let app = AppleEvent(player)
        guard app.access(asking: false) == noErr, let playing = app.get("pPlS")?.enumCodeValue, playing != AppleEvent.code("kPSS") else { return nil }
        let track = AppleEvent.property("pTrk"), length = app.get("pDur", of: track)?.doubleValue ?? 0
        var state = State(title: app.get("pnam", of: track)?.stringValue ?? "", artist: app.get("pArt", of: track)?.stringValue ?? "", album: app.get("pAlb", of: track)?.stringValue ?? "")
        state.isPlaying = playing == AppleEvent.code("kPSP")
        // Spotify counts in milliseconds, although its dictionary says seconds.
        state.duration = length > 0 ? (player == .spotify ? length / 1000 : length) : nil
        state.volume = app.get("pVol").map { Double($0.int32Value) / 100 }
        switch player {
        case .music:
            state.isShuffled = app.get("pShE")?.booleanValue
            state.repeats = app.get("pRpt").flatMap { value in [Repeats.off, .all, .one].first { AppleEvent.code($0.rawValue) == value.enumCodeValue } }
            state.isFavorite = app.get("pLov", of: track)?.booleanValue
        case .spotify, .radioParadise:
            state.isShuffled = app.get("pShu")?.booleanValue
            state.repeats = app.get("pRep").map { $0.booleanValue ? .all : .off }
        }
        state.position = app.get("pPos")?.doubleValue
        state.measured = .now
        return state
    }

    /// Music hands out the picture itself, the others only its address.
    @concurrent nonisolated private static func cover(_ player: Player, of title: String, at address: URL?) async -> CGImage? {
        let app = AppleEvent(player), track = AppleEvent.property("pTrk")
        var data: Data?
        switch player {
        case .music: data = app.get("pRaw", of: AppleEvent.first("cArt", of: track))?.data
        case .spotify:
            guard let url = app.get("aUrl", of: track)?.stringValue.flatMap(URL.init(string:)), url.scheme == "https" else { return nil }
            data = await load(url)
        case .radioParadise:
            guard let address else { return nil }
            data = await load(address)
        }
        // The title may have changed meanwhile.
        guard let data, player == .radioParadise || app.get("pnam", of: track)?.stringValue == title, let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 1024] as CFDictionary)
    }

    // MARK: - Commands

    /// Returns false if no player runs or the permission is missing.
    @discardableResult func send(_ command: Command) async -> Bool {
        if isSimulated { if command == .playPause { state.isPlaying.toggle() }; return true }
        guard let target else {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Player.music.rawValue) else { return false }
            return await withCheckedContinuation { done in NSWorkspace.shared.openApplication(at: url, configuration: .init()) { app, _ in done.resume(returning: app != nil) } }
        }
        if target == .radioParadise {
            let done = await Self.radio { app in command == .playPause ? app.playPause() : app.changeChannel(by: command == .next ? 1 : -1) } ?? false
            if !done { log.error("the menu of Radio Paradise did not react") }
            Task {
                // It needs a moment to show the new state, and changes the channel with a pause.
                try? await Task.sleep(for: .seconds(command == .playPause ? 0.5 : 1.5))
                await refresh()
            }
            return done
        }
        let code = switch command { case .playPause: "PlPs"; case .next: "Next"; case .previous: "Prev" }
        return finish(await Self.run { try AppleEvent(target).send(target.suite, code) })
    }

    func toggleShuffle() {
        guard let player, let isOn = state.isShuffled else { return }
        state.isShuffled = !isOn
        write { try AppleEvent(player).set(player == .music ? "pShE" : "pShu", to: NSAppleEventDescriptor(boolean: !isOn)) }
    }

    /// Off, all, one. Spotify cannot be told to repeat a single title.
    func nextRepeat() {
        guard let player, let repeats = state.repeats else { return }
        let new: Repeats = switch repeats { case .off: .all; case .all: player == .music ? .one : .off; case .one: .off }
        state.repeats = new
        write {
            let value = player == .music ? NSAppleEventDescriptor(enumCode: AppleEvent.code(new.rawValue)) : NSAppleEventDescriptor(boolean: new != .off)
            try AppleEvent(player).set(player == .music ? "pRpt" : "pRep", to: value)
        }
    }

    func toggleFavorite() {
        guard let player, let isOn = state.isFavorite else { return }
        state.isFavorite = !isOn
        write { try AppleEvent(player).set("pLov", of: AppleEvent.property("pTrk"), to: NSAppleEventDescriptor(boolean: !isOn)) }
    }

    /// The new value is shown at once; reading again shows what the player has made of it.
    private func write(_ body: @escaping @Sendable () throws -> Void) {
        changes += 1
        guard !isSimulated else { return }
        Task {
            finish(await Self.run(body))
            await refresh()
        }
    }

    @discardableResult private func finish(_ result: Int) -> Bool {
        isRefused = result == errAEEventNotPermitted
        if result != noErr { log.error("command failed: \(result)") }
        return result == noErr
    }

    /// Waits for the permission prompt, therefore not on the main thread.
    @concurrent nonisolated private static func run(_ body: @Sendable () throws -> Void) async -> Int {
        do { try body(); return 0 } catch { return (error as NSError).code }
    }

    #if DEBUG
    /// Shows invented values and sends nothing, so that a test leaves the music of the user alone.
    func simulate(_ state: State, cover: NSImage?, needsPermission: Bool = false) {
        changes += 1
        isSimulated = true
        (player, self.state, self.cover, self.needsPermission, isRefused) = (.music, state, cover, needsPermission, false)
    }
    #endif
}

/// The few Apple events that the players need, without a script.
private nonisolated struct AppleEvent {
    let target: NSAppleEventDescriptor

    init(_ player: MediaFeed.Player) { target = NSAppleEventDescriptor(bundleIdentifier: player.rawValue) }

    static func code(_ text: String) -> UInt32 { text.utf8.reduce(0) { $0 << 8 | UInt32($1) } }

    /// Without an owner it belongs to the app.
    static func property(_ name: String, of owner: NSAppleEventDescriptor = .null()) -> NSAppleEventDescriptor {
        object("prop", "prop", NSAppleEventDescriptor(typeCode: code(name)), owner)
    }

    static func first(_ type: String, of owner: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        object(type, "indx", NSAppleEventDescriptor(int32: 1), owner)
    }

    private static func object(_ type: String, _ form: String, _ key: NSAppleEventDescriptor, _ owner: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        let record = NSAppleEventDescriptor.record()
        record.setDescriptor(NSAppleEventDescriptor(typeCode: code(type)), forKeyword: code("want"))
        record.setDescriptor(NSAppleEventDescriptor(enumCode: code(form)), forKeyword: code("form"))
        record.setDescriptor(key, forKeyword: code("seld"))
        record.setDescriptor(owner, forKeyword: code("from"))
        return record.coerce(toDescriptorType: code("obj ")) ?? record
    }

    func access(asking: Bool) -> Int {
        guard let address = target.aeDesc else { return Int(paramErr) }
        return Int(AEDeterminePermissionToAutomateTarget(address, typeWildCard, typeWildCard, asking))
    }

    func get(_ name: String, of owner: NSAppleEventDescriptor = .null()) -> NSAppleEventDescriptor? {
        let value = try? send("core", "getd", ["----": Self.property(name, of: owner)], timeout: 5)
        // "missing value" is a type name.
        return value?.descriptorType == Self.code("type") || value?.descriptorType == Self.code("null") ? nil : value
    }

    func set(_ name: String, of owner: NSAppleEventDescriptor = .null(), to value: NSAppleEventDescriptor) throws {
        try send("core", "setd", ["----": Self.property(name, of: owner), "data": value])
    }

    @discardableResult func send(_ suite: String, _ name: String, _ parameters: [String: NSAppleEventDescriptor] = [:], timeout: Double = 60) throws -> NSAppleEventDescriptor? {
        let event = NSAppleEventDescriptor(eventClass: Self.code(suite), eventID: Self.code(name), targetDescriptor: target, returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        for (key, value) in parameters { event.setParam(value, forKeyword: Self.code(key)) }
        let reply = try event.sendEvent(options: [.waitForReply], timeout: timeout)
        if let error = reply.paramDescriptor(forKeyword: Self.code("errn"))?.int32Value, error != 0 { throw NSError(domain: NSOSStatusErrorDomain, code: Int(error)) }
        return reply.paramDescriptor(forKeyword: Self.code("----"))
    }
}
