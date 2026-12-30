import AppKit
import GlasdeckKit
import os
import SwiftUI

struct ConnectedDisplay: Identifiable, Equatable {
    let key: DisplayKey
    let name: String
    let frame: CGRect
    let reportedMM: CGSize
    let rotation: Int
    let isMain: Bool
    var id: String { key.description }
    var panel: KnownPanel? { KnownPanel.find(key) }

    @MainActor static func all() -> [ConnectedDisplay] {
        NSScreen.screens.compactMap { screen in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { return nil }
            return ConnectedDisplay(key: DisplayKey(id), name: screen.localizedName, frame: screen.frame, reportedMM: CGDisplayScreenSize(id), rotation: Int(CGDisplayRotation(id)), isMain: CGDisplayIsMain(id) != 0)
        }
    }
}

/// State shared by the dashboard and the settings window.
@Observable @MainActor
final class AppModel: NSObject, NSWindowDelegate {
    enum Notice: Equatable {
        case newerProfile(Int)
        case damagedProfile(URL)
        case notSaved(String)
    }

    private(set) var displays: [ConnectedDisplay] = []
    /// Display chosen by the user; nil until then, a known touch panel is used automatically.
    private(set) var chosenDisplay = UserDefaults.standard.string(forKey: "display")
    /// Diagonal in inches entered by the user; nil uses the detected size.
    private(set) var diagonalCorrection: Double?
    var showsDashboard = true { didSet { refresh() } }
    var showsTouchTest = false
    /// Shows the dimming while its strength is being set, also during the day.
    var showsNight = false
    private(set) var page = 0
    private(set) var history = History(Profile.initial)
    var settingsSection = SettingsView.Section.widgets
    private(set) var update: Release?
    /// Problem with the stored profile that the user has to know about.
    private(set) var notice: Notice?

    let touch = TouchController()
    let system = SystemFeed()
    let weather = WeatherFeed()
    let calendar = CalendarFeed()
    let media = MediaFeed()
    let connections: ConnectionStore
    let claude: ClaudeFeed
    let values: ValueFeed
    let web: WebWidgetStore
    @ObservationIgnored private(set) lazy var actions = ActionRunner(model: self)
    let storage: ProfileStorage

    @ObservationIgnored private lazy var dashboard = DashboardWindow(model: self)
    @ObservationIgnored private var settingsWindow: NSWindow?
    /// Display whose profile is loaded. It stays loaded while the display is unplugged.
    @ObservationIgnored private var profileKey: String?
    @ObservationIgnored private var pendingSave: Task<Void, Never>?
    @ObservationIgnored private var rotation: Task<Void, Never>?
    @ObservationIgnored private var appPages = AppPages()
    /// Bundle identifier of the app in front.
    @ObservationIgnored private var frontApp = ""
    /// Page the settings showed when another app came to the front.
    @ObservationIgnored private var editedPage: UUID?
    @ObservationIgnored private let log = Logger(subsystem: "de.feltedred.glasdeck", category: "profile")

    init(storage: ProfileStorage = .standard) {
        self.storage = storage
        connections = ConnectionStore(folder: storage.folder)
        claude = ClaudeFeed(folder: storage.folder)
        values = ValueFeed(system: system, connections: connections)
        web = WebWidgetStore(folder: storage.folder.appending(path: "widgets", directoryHint: .isDirectory))
    }

    // MARK: - Display

    /// The main display carries the settings, so it is never covered by the dashboard.
    var candidates: [ConnectedDisplay] { displays.filter { !$0.isMain } }

    var target: ConnectedDisplay? {
        if let chosenDisplay { return candidates.first { $0.id == chosenDisplay } }
        return candidates.first { $0.panel != nil }
    }

    func sizeMM(of display: ConnectedDisplay) -> CGSize {
        PhysicalSize.resolve(correction: diagonalCorrection, panel: display.panel, reported: display.reportedMM, pixels: display.frame.size)
    }

    /// Size in points and millimetres of the dashboard; while no display is connected, those of the last one.
    private(set) var canvas = (size: CGSize(width: 2560, height: 720), mm: PhysicalSize.fromDiagonal(KnownPanel.xeneonEdge.diagonalInches, pixels: CGSize(width: 2560, height: 720)))

    var grid: CellGrid {
        profile.grid(size: canvas.size, sizeMM: canvas.mm)
    }

    /// For settings that change the grid: the pages keep their look.
    func gridBinding<Value>(_ path: WritableKeyPath<Profile, Value>) -> Binding<Value> {
        Binding { self.profile[keyPath: path] } set: { value in
            self.edit { $0.changeGrid(size: self.canvas.size, sizeMM: self.canvas.mm) { $0[keyPath: path] = value } }
        }
    }

    /// Replaces the profile by one from a file.
    func use(_ profile: Profile) {
        var profile = profile
        profile.migrateGrid(size: canvas.size, sizeMM: canvas.mm)
        edit { $0 = profile }
    }

    func start() {
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier ?? ""
            MainActor.assumeIsolated { self?.appCameToFront(app) }
        }
        frontApp = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
        touch.onNeedsPermission = { [weak self] in
            self?.settingsSection = .display
            self?.openSettings()
        }
        web.onChange = { [weak self] in self?.updateFeeds() }
        refresh()
        checkForUpdate()
        if target == nil || notice != nil { openSettings() }
    }

    /// Once a day, unless the user has turned it off.
    private func checkForUpdate() {
        Task { [weak self] in
            while !Task.isCancelled {
                if UserDefaults.standard.object(forKey: "checksForUpdates") as? Bool ?? true {
                    let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
                    do { self?.update = try await Release.newest(than: current, repository: "detlefs/Glasdeck") } catch {
                        self?.log.notice("update check failed: \(error.localizedDescription, privacy: .public)")
                    }
                }
                try? await Task.sleep(for: .seconds(86400), tolerance: .seconds(600))
            }
        }
    }

    func choose(_ id: String?) {
        chosenDisplay = id
        UserDefaults.standard.set(id, forKey: "display")
        refresh()
    }

    func setDiagonal(_ inches: Double?) {
        guard let target else { return }
        diagonalCorrection = inches.flatMap { PhysicalSize.diagonalRange.contains($0) ? $0 : nil }
        UserDefaults.standard.set(diagonalCorrection, forKey: "diagonal.\(target.id)")
        canvas.mm = sizeMM(of: target)
    }

    /// Moves the dashboard to its display; called on every change of the screen setup.
    private func refresh() {
        displays = ConnectedDisplay.all()
        if let target {
            diagonalCorrection = UserDefaults.standard.object(forKey: "diagonal.\(target.id)") as? Double
            canvas = (target.frame.size, sizeMM(of: target))
            UserDefaults.standard.set(target.id, forKey: "lastDisplay")
        }
        // Without a display, the profile of the last one can still be edited.
        if let key = target?.id ?? profileKey ?? UserDefaults.standard.string(forKey: "lastDisplay"), key != profileKey { load(key) }
        if let target, showsDashboard {
            dashboard.show(on: target)
            touch.attach(to: dashboard.panel, display: target)
        } else {
            dashboard.hide()
            touch.stop()
        }
        updateFeeds()
    }

    // MARK: - Profile

    var profile: Profile { history.value }

    /// All changes go through here, so that every one can be undone and is saved. Changes with
    /// the same key in quick succession count as one.
    func edit(_ key: String? = nil, _ change: (inout Profile) -> Void) {
        var next = profile
        change(&next)
        guard next != profile else { return }
        history.change(next, key: key)
        profileChanged()
    }

    func undo() { history.undo(); profileChanged() }
    func redo() { history.redo(); profileChanged() }

    /// Binding for a control of the settings.
    func binding<Value>(_ path: WritableKeyPath<Profile, Value>) -> Binding<Value> {
        Binding { self.profile[keyPath: path] } set: { value in self.edit("\(path)") { $0[keyPath: path] = value } }
    }

    private func profileChanged() {
        page = min(page, profile.pages.count - 1)
        updateFeeds()
        guard !isReadOnly else { return }
        pendingSave?.cancel()
        pendingSave = Task {
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
            save()
        }
    }

    /// A profile of a newer version is never overwritten.
    var isReadOnly: Bool { if case .newerProfile = notice { true } else { false } }

    private func save() {
        pendingSave = nil
        guard let profileKey, !isReadOnly else { return }
        do {
            try storage.save(profile, key: profileKey)
            if case .notSaved = notice { notice = nil }
        } catch {
            log.error("save failed: \(error.localizedDescription, privacy: .public)")
            notice = .notSaved(error.localizedDescription)
        }
    }

    /// Writes changes that are still waiting.
    func flush() {
        guard let pendingSave else { return }
        pendingSave.cancel()
        save()
    }

    private func load(_ key: String) {
        flush()
        profileKey = key
        notice = nil
        page = 0
        var profile = Profile.initial
        do {
            switch try storage.load(key) {
            case let .profile(stored): profile = stored
            case .missing: break
            case let .newer(version): notice = .newerProfile(version)
            case let .damaged(url): notice = .damagedProfile(url)
            }
        } catch {
            log.error("load failed: \(error.localizedDescription, privacy: .public)")
            // The file may be fine, so it must not be replaced by the default.
            profileKey = nil
            notice = .notSaved(error.localizedDescription)
        }
        profile.migrateGrid(size: canvas.size, sizeMM: canvas.mm)
        history = History(profile)
        appPages = AppPages()
        editedPage = nil
        appCameToFront(frontApp)
    }

    var backups: [URL] {
        guard let profileKey else { return [] }
        do { return try storage.backups(profileKey) } catch {
            log.error("backups: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    // MARK: - Pages

    func go(to index: Int) {
        page = min(max(index, 0), profile.pages.count - 1)
        scheduleRotation()
    }

    /// Shows the page of the app, or goes back when the app has none.
    func appCameToFront(_ app: String) {
        let own = Bundle.main.bundleIdentifier
        if frontApp == own, app != own, settingsAreOpen { editedPage = profile.pages[page].id }
        frontApp = app
        // Glasdeck itself changes nothing, except that the settings return to the page being edited.
        let next = app == own ? editedPage : appPages.page(for: app, in: profile.pages, current: profile.pages[page].id)
        if let index = profile.pages.firstIndex(where: { $0.id == next }), index != page {
            withAnimation(.snappy(duration: 0.35)) { go(to: index) }
        } else {
            scheduleRotation()
        }
    }

    /// Next page after a pause without a page change. Stands still while the settings are open
    /// or the page belongs to the app in front, and leaves out the pages of other apps.
    private func scheduleRotation() {
        rotation?.cancel()
        let seconds = profile.navigation.rotation
        guard seconds > 0, target != nil, showsDashboard, !settingsAreOpen, !profile.pages[page].apps.contains(frontApp),
              let next = (1..<max(profile.pages.count, 1)).map({ (page + $0) % profile.pages.count }).first(where: { profile.pages[$0].apps.isEmpty }) else { return }
        rotation = Task {
            do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            while !touch.contacts.isEmpty {
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
            }
            withAnimation(.snappy(duration: 0.35)) { go(to: next) }
        }
    }

    /// Measures and loads only what the pages show, and nothing while nobody can see it.
    private func updateFeeds() {
        scheduleRotation()
        let visible = (target != nil && showsDashboard) || settingsAreOpen
        let widgets = visible ? profile.pages.flatMap(\.widgets) : []
        let parts = widgets.filter { $0.kind == .builder }.flatMap(\.options.parts), sources = parts.map(\.source)
        web.watches = settingsAreOpen
        system.topics = widgets.reduce(into: SystemTopics(visible ? profile.navigation.items.map(\.gauge.topics) : [])) { topics, widget in
            topics.formUnion(widget.kind.topics)
            if widget.kind == .web { topics.formUnion(SystemTopics(web[widget.options.webWidget]?.manifest.values.map(\.topics) ?? [])) }
        }.union(SystemTopics(sources.filter { $0.kind == .system }.map(\.system.topics)))
        calendar.needed = Set(widgets.compactMap { $0.kind == .calendar ? .event : $0.kind == .reminders ? .reminder : nil })
        connections.needed = widgets.reduce(into: [:]) { needed, widget in
            guard widget.kind.connection != nil, let id = widget.options.connection else { return }
            let entities = switch widget.kind {
            case .homeAssistant: widget.options.entities
            case .github: GitHubEntry.chosen(widget.options.entities).map(\.rawValue)
            case .githubCalendar: [Contribution.reading]
            default: [String]()
            }
            needed[id, default: []].formUnion(entities)
        }.merging(sources.filter { $0.kind == .connection && !$0.reading.isEmpty }.compactMap { source in source.connection.map { ($0, [source.reading]) } }) { $0.union($1) }
        values.need(Set(sources), charted: Set(parts.filter { $0.style == .chart }.map(\.source)))
        claude.needed = widgets.reduce(into: []) { $0.formUnion($1.kind == .claudeSessions ? .sessions : $1.kind == .claudeLimits ? .limits : []) }
        media.isNeeded = widgets.contains { $0.kind == .media }
        weather.cities = Set(widgets.compactMap { $0.kind == .weather ? $0.options.city : nil })
    }

    // MARK: - Settings window

    private var settingsAreOpen: Bool { settingsWindow?.isVisible == true }

    func openSettings() {
        if settingsWindow == nil {
            let window = SettingsWindow(contentViewController: NSHostingController(rootView: SettingsView(model: self)))
            // SwiftUI sets the title only when it changes.
            window.title = profile.pages[page].name
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.setContentSize(NSSize(width: 1240, height: 820))
            window.contentMinSize = NSSize(width: 980, height: 620)
            settingsWindow = window
        }
        guard let settingsWindow else { return }
        // The settings belong on the main display, also when they are opened from the dashboard.
        if !settingsWindow.isVisible, let main = NSScreen.screens.first?.visibleFrame {
            let size = settingsWindow.frame.size
            settingsWindow.setFrameOrigin(NSPoint(x: main.midX - size.width / 2, y: main.midY - size.height / 2))
        }
        NSApp.activate()
        settingsWindow.makeKeyAndOrderFront(nil)
        // macOS may refuse to activate the app after a touch; the window has to appear anyway.
        settingsWindow.orderFrontRegardless()
        updateFeeds()
    }

    func windowWillClose(_ notification: Notification) {
        flush()
        editedPage = nil
        // The window still counts as visible at this point.
        Task { updateFeeds() }
    }

    /// Number of the settings window while it can be seen.
    var visibleSettingsWindow: Int? {
        settingsWindow.flatMap { $0.occlusionState.contains(.visible) && $0.isVisible ? $0.windowNumber : nil }
    }
}
