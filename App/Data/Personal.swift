import AppKit
import EventKit
import GlasdeckKit
import os

/// Events and reminders. Access is only asked for by a button in the settings.
@Observable @MainActor
final class CalendarFeed {
    struct Event: Identifiable, Equatable {
        let id: String, title: String, list: String, start: Date, end: Date, allDay: Bool
        let color: HexColor
    }

    struct Task: Identifiable, Equatable {
        let id: String, title: String, list: String, due: Date?
        let color: HexColor
    }

    private(set) var events: [Event] = []
    private(set) var tasks: [Task] = []
    private(set) var lists: [EKEntityType: [String]] = [:]
    private(set) var access: [EKEntityType: EKAuthorizationStatus] = [:]

    @ObservationIgnored private var store = EKEventStore()
    @ObservationIgnored private var loop: _Concurrency.Task<Void, Never>?
    @ObservationIgnored private var observer: (any NSObjectProtocol)?
    @ObservationIgnored private let log = Logger(subsystem: "de.feltedred.glasdeck", category: "calendar")

    init() { readAccess() }

    private func readAccess() {
        access = [.event: EKEventStore.authorizationStatus(for: .event), .reminder: EKEventStore.authorizationStatus(for: .reminder)]
    }

    func request(_ type: EKEntityType) async {
        do { _ = type == .event ? try await store.requestFullAccessToEvents() : try await store.requestFullAccessToReminders() } catch {
            log.error("access: \(error.localizedDescription, privacy: .public)")
        }
        store = EKEventStore() // the old one keeps its state from before the permission
        readAccess()
        await load()
    }

    var needed: Set<EKEntityType> = [] {
        didSet {
            guard needed != oldValue else { return }
            loop?.cancel()
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = nil
            guard !needed.isEmpty else { return }
            observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: nil, queue: .main) { [weak self] _ in
                _ = _Concurrency.Task { await self?.load() }
            }
            loop = _Concurrency.Task { [weak self] in
                while !_Concurrency.Task.isCancelled {
                    await self?.load()
                    try? await _Concurrency.Task.sleep(for: .seconds(300), tolerance: .seconds(10))
                }
            }
        }
    }

    private func load() async {
        readAccess()
        if needed.contains(.event), access[.event] == .fullAccess {
            lists[.event] = store.calendars(for: .event).map(\.title).sorted()
            let predicate = store.predicateForEvents(withStart: .now, end: .now + 14 * 86400, calendars: nil)
            events = store.events(matching: predicate).filter { $0.status != .canceled }.sorted { $0.startDate < $1.startDate }.prefix(60).map {
                Event(id: "\($0.eventIdentifier ?? "")\($0.startDate.timeIntervalSince1970)", title: $0.title ?? "", list: $0.calendar.title, start: $0.startDate, end: $0.endDate, allDay: $0.isAllDay, color: Self.color($0.calendar))
            }
        }
        if needed.contains(.reminder), access[.reminder] == .fullAccess {
            lists[.reminder] = store.calendars(for: .reminder).map(\.title).sorted()
            let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
            tasks = await withCheckedContinuation { done in
                store.fetchReminders(matching: predicate) { @Sendable found in
                    done.resume(returning: (found ?? []).map {
                        Task(id: $0.calendarItemIdentifier, title: $0.title ?? "", list: $0.calendar.title, due: $0.dueDateComponents?.date ?? $0.dueDateComponents.flatMap(Calendar.current.date(from:)), color: Self.color($0.calendar))
                    })
                }
            }.sorted { ($0.due ?? .distantFuture, $0.title) < ($1.due ?? .distantFuture, $1.title) }
        }
    }

    func complete(_ task: Task) {
        guard let reminder = store.calendarItem(withIdentifier: task.id) as? EKReminder else { return }
        reminder.isCompleted = true
        do {
            try store.save(reminder, commit: true)
            tasks.removeAll { $0.id == task.id }
        } catch { log.error("complete: \(error.localizedDescription, privacy: .public)") }
    }

    nonisolated private static func color(_ calendar: EKCalendar) -> HexColor {
        guard let rgb = calendar.color.usingColorSpace(.sRGB) else { return HexColor(0x7DBEFF) }
        func byte(_ value: CGFloat) -> UInt32 { UInt32((min(max(value, 0), 1) * 255).rounded()) }
        return HexColor(byte(rgb.redComponent) << 16 | byte(rgb.greenComponent) << 8 | byte(rgb.blueComponent))
    }
}

/// Current title of Music or Spotify, from the messages both send to all apps. Commands go
/// through Apple events; macOS asks for the permission at the first one.
@Observable @MainActor
final class MediaFeed {
    enum Player: String, CaseIterable {
        case music = "com.apple.Music", spotify = "com.spotify.client"
        nonisolated var suite: String { self == .music ? "hook" : "spfy" }
        nonisolated var message: Notification.Name { .init(self == .music ? "com.apple.Music.playerInfo" : "com.spotify.client.PlaybackStateChanged") }
    }

    enum Command { case playPause, next, previous }

    private(set) var player: Player?
    private(set) var title = ""
    private(set) var artist = ""
    private(set) var isPlaying = false
    /// The user has refused the control of the player.
    private(set) var isRefused = false

    @ObservationIgnored private let log = Logger(subsystem: "de.feltedred.glasdeck", category: "media")

    init() {
        for player in Player.allCases {
            DistributedNotificationCenter.default().addObserver(forName: player.message, object: nil, queue: .main) { [weak self] note in
                let info = note.userInfo ?? [:]
                let title = info["Name"] as? String ?? "", artist = info["Artist"] as? String ?? "", state = info["Player State"] as? String
                MainActor.assumeIsolated { self?.received(player, title: title, artist: artist, state: state) }
            }
        }
    }

    private func received(_ player: Player, title: String, artist: String, state: String?) {
        // A paused player does not push away the one that is playing.
        if isPlaying, self.player != player, state != "Playing" { return }
        self.player = state == "Stopped" ? nil : player
        self.title = state == "Stopped" ? "" : title
        self.artist = state == "Stopped" ? "" : artist
        isPlaying = state == "Playing"
    }

    /// The one that played last, else a running one.
    private var target: Player? {
        let running = Player.allCases.filter { !NSRunningApplication.runningApplications(withBundleIdentifier: $0.rawValue).isEmpty }
        return running.first { $0 == player } ?? running.first
    }

    var icon: NSImage? {
        (target ?? .music).rawValue.isEmpty ? nil : NSWorkspace.shared.urlForApplication(withBundleIdentifier: (target ?? .music).rawValue).map { NSWorkspace.shared.icon(forFile: $0.path) }
    }

    /// Returns false if no player runs or the permission is missing.
    @discardableResult func send(_ command: Command) async -> Bool {
        guard let target else {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Player.music.rawValue) else { return false }
            return await withCheckedContinuation { done in NSWorkspace.shared.openApplication(at: url, configuration: .init()) { app, _ in done.resume(returning: app != nil) } }
        }
        let code = switch command { case .playPause: "PlPs"; case .next: "Next"; case .previous: "Prev" }
        let result = await Self.post(target, code)
        isRefused = result == errAEEventNotPermitted
        if result != noErr { log.error("command failed: \(result)") }
        return result == noErr
    }

    /// Waits for the permission prompt, therefore not on the main thread.
    @concurrent nonisolated private static func post(_ player: Player, _ code: String) async -> Int {
        func four(_ text: String) -> UInt32 { text.utf8.reduce(0) { $0 << 8 | UInt32($1) } }
        let event = NSAppleEventDescriptor(eventClass: four(player.suite), eventID: four(code), targetDescriptor: NSAppleEventDescriptor(bundleIdentifier: player.rawValue), returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        do { _ = try event.sendEvent(options: [.waitForReply], timeout: 60); return 0 } catch { return (error as NSError).code }
    }
}
