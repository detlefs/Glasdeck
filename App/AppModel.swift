import AppKit
import GlasdeckKit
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
final class AppModel {
    private(set) var displays: [ConnectedDisplay] = []
    /// Display chosen by the user; nil until then, a known touch panel is used automatically.
    private(set) var chosenDisplay = UserDefaults.standard.string(forKey: "display")
    private(set) var cellMM = CellGrid.defaultCell
    /// Diagonal in inches entered by the user; nil uses the detected size.
    private(set) var diagonalCorrection: Double?
    var showsDashboard = true { didSet { refresh() } }
    var page = 0
    let pages = Page.demo
    let touch = TouchController()

    @ObservationIgnored private lazy var dashboard = DashboardWindow(model: self)
    @ObservationIgnored private var settingsWindow: NSWindow?

    /// The main display carries the settings, so it is never covered by the dashboard.
    var candidates: [ConnectedDisplay] { displays.filter { !$0.isMain } }

    var target: ConnectedDisplay? {
        if let chosenDisplay { return candidates.first { $0.id == chosenDisplay } }
        return candidates.first { $0.panel != nil }
    }

    func sizeMM(of display: ConnectedDisplay) -> CGSize {
        PhysicalSize.resolve(correction: diagonalCorrection, panel: display.panel, reported: display.reportedMM, pixels: display.frame.size)
    }

    func grid(of display: ConnectedDisplay) -> CellGrid {
        CellGrid(size: display.frame.size, sizeMM: sizeMM(of: display), cellMM: cellMM)
    }

    func start() {
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        refresh()
        if target == nil { openSettings() }
    }

    func choose(_ id: String?) {
        chosenDisplay = id
        UserDefaults.standard.set(id, forKey: "display")
        refresh()
    }

    func setCell(_ mm: Double) {
        guard let target else { return }
        cellMM = mm
        UserDefaults.standard.set(mm, forKey: "cellMM.\(target.id)")
    }

    func setDiagonal(_ inches: Double?) {
        guard let target else { return }
        diagonalCorrection = inches.flatMap { PhysicalSize.diagonalRange.contains($0) ? $0 : nil }
        UserDefaults.standard.set(diagonalCorrection, forKey: "diagonal.\(target.id)")
    }

    func go(to index: Int) {
        page = min(max(index, 0), pages.count - 1)
    }

    /// Moves the dashboard to its display; called on every change of the screen setup.
    private func refresh() {
        displays = ConnectedDisplay.all()
        if let target {
            let defaults = UserDefaults.standard
            cellMM = defaults.object(forKey: "cellMM.\(target.id)") as? Double ?? CellGrid.defaultCell
            diagonalCorrection = defaults.object(forKey: "diagonal.\(target.id)") as? Double
        }
        if let target, showsDashboard {
            dashboard.show(on: target)
            touch.attach(to: dashboard.panel, display: target)
        } else {
            dashboard.hide()
            touch.stop()
        }
    }

    func openSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: self)))
            window.title = "Glasdeck"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 560, height: 640))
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
    }

    /// Number of the settings window while it can be seen.
    var visibleSettingsWindow: Int? {
        settingsWindow.flatMap { $0.occlusionState.contains(.visible) && $0.isVisible ? $0.windowNumber : nil }
    }
}
