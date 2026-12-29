import AppKit
import GlasdeckKit
import os

/// Turns fingers on the panel into mouse events of the dashboard window. SwiftUI recognizes taps,
/// swipes and long presses itself, so a finger and the mouse behave the same. The system pointer
/// does not move. Delivering events straight into the own window follows EdgeCompanion, see
/// THIRD_PARTY_NOTICES.md.
@Observable @MainActor
final class TouchController {
    private(set) var state = TouchDevice.State.stopped
    /// All fingers on the panel in points of the dashboard, origin at the top left.
    private(set) var contacts: [(id: Int, point: CGPoint)] = []
    private(set) var mostContacts = 0
    private(set) var calibration = Calibration()
    /// USB locations of the panels that could belong to the display.
    private(set) var panels: Set<Int> = []
    /// Panel the user has assigned to the display.
    private(set) var panel: Int?
    /// The next finger decides which panel belongs to the display.
    private(set) var isAssigning = false
    @ObservationIgnored var onNeedsPermission: () -> Void = {}

    @ObservationIgnored private var device: TouchDevice?
    @ObservationIgnored private var devicePanel: KnownPanel?
    @ObservationIgnored private weak var window: NSWindow?
    @ObservationIgnored private var mapper = TouchMapper(size: .zero)
    @ObservationIgnored private var calibrationKey = ""
    @ObservationIgnored private var panelKey = ""
    /// Last report of the finger that has assigned the panel; it is not a tap.
    @ObservationIgnored private var assignedAt: TimeInterval?
    @ObservationIgnored private var primary = PrimaryTouch()
    @ObservationIgnored private var timeoutTimer: Timer?
    @ObservationIgnored private let log = Logger(subsystem: "de.feltedred.glasdeck", category: "touch")

    func attach(to window: NSWindow, display: ConnectedDisplay) {
        self.window = window
        mapper = TouchMapper(size: display.frame.size, rotation: display.rotation)
        calibrationKey = "calibration.\(display.id)"
        calibration = UserDefaults.standard.data(forKey: calibrationKey).flatMap { try? JSONDecoder().decode(Calibration.self, from: $0) } ?? Calibration()
        mapper.calibration = calibration
        // A stored 0 does not occur, because the controller never reports such a location.
        panelKey = "touchPanel.\(display.id)"
        panel = UserDefaults.standard.object(forKey: panelKey) as? Int
        isAssigning = false
        device?.location = panel
        guard device == nil || devicePanel != display.panel else { return }
        stop()
        let device = TouchDevice(panel: display.panel)
        device.onState = { [weak self] in
            self?.state = $0
            if $0 == .needsPermission { self?.onNeedsPermission() }
        }
        device.location = panel
        device.onLocations = { [weak self] in self?.panels = $0 }
        device.onContacts = { [weak self] in self?.receive($0, from: $1) }
        device.onLost = { [weak self] in self?.lose() }
        self.device = device
        devicePanel = display.panel
        device.start()
    }

    /// nil removes the calibration.
    func calibrate(_ new: Calibration?) {
        calibration = new ?? Calibration()
        mapper.calibration = calibration
        UserDefaults.standard.set(new.flatMap { try? JSONEncoder().encode($0) }, forKey: calibrationKey)
    }

    /// Waits for a finger, or gives up and keeps the panel so far.
    func assign(_ on: Bool) {
        isAssigning = on
        device?.location = on ? nil : panel
    }

    /// nil reads every panel.
    func assign(to location: Int?) {
        panel = location
        UserDefaults.standard.set(location, forKey: panelKey)
        assign(false)
    }

    func stop() {
        device?.stop()
        device = nil
        panels = []
        isAssigning = false
        state = .stopped
    }

    /// - Parameter location: USB location of the panel.
    func receive(_ raw: [Contact], from location: Int? = nil) {
        if isAssigning, let location, !raw.isEmpty {
            assign(to: location)
            assignedAt = ProcessInfo.processInfo.systemUptime
        }
        if let last = assignedAt {
            // The panel is opened again meanwhile, so the end of the touch may get lost.
            let now = ProcessInfo.processInfo.systemUptime, isSameFinger = now - last < 1
            assignedAt = raw.isEmpty || !isSameFinger ? nil : now
            if isSameFinger { return }
        }
        let new = raw.map { (id: $0.id, point: mapper.point($0)) }
        if !(new.isEmpty && contacts.isEmpty) { contacts = new }
        if new.count > mostContacts {
            mostContacts = new.count
            log.notice("fingers at once: \(new.count)")
        }
        deliver(primary.update(new, at: ProcessInfo.processInfo.systemUptime))
        guard primary.isTouching, timeoutTimer == nil else { return }
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkTimeout() }
        }
        // A pressed button runs the event tracking mode, where default timers stand still.
        RunLoop.main.add(timer, forMode: .common)
        timeoutTimer = timer
    }

    private func lose() {
        contacts = []
        deliver(primary.cancel())
    }

    private func checkTimeout() {
        if let event = primary.checkTimeout(at: ProcessInfo.processInfo.systemUptime) {
            contacts = []
            deliver(event)
        }
        if !primary.isTouching {
            timeoutTimer?.invalidate()
            timeoutTimer = nil
        }
    }

    private func deliver(_ event: PrimaryTouch.Event?) {
        switch event {
        case nil: break
        case let .down(point): post(.leftMouseDown, at: point)
        case let .move(point): post(.leftMouseDragged, at: point)
        case let .up(point): post(.leftMouseUp, at: point)
        // Releasing outside the window triggers no button; the page swipe ignores it as well.
        case .cancel: post(.leftMouseUp, at: CGPoint(x: -10_000, y: -10_000))
        }
    }

    private func post(_ type: NSEvent.EventType, at point: CGPoint) {
        guard let window else { return }
        guard let event = NSEvent.mouseEvent(
            with: type,
            location: NSPoint(x: point.x, y: window.frame.height - point.y),
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: type == .leftMouseUp ? 0 : 1
        ) else { return }
        NSApp.postEvent(event, atStart: false)
    }
}
