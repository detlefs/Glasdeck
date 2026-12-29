// Opening every interface on its own, seizing the silent one too, and the error handling follow
// EdgeCompanion (https://github.com/Seol-JY/xeneon-edge-companion), MIT, © 2026 Seol-JY.
// Setting the input mode follows EdgeDeck (https://github.com/arxcruz/edgedeck), MIT, © 2026 Arx Cruz.
// See THIRD_PARTY_NOTICES.md.
import AppKit
import IOKit.hid
import os

/// Reads the fingers from a touch panel over USB HID.
///
/// Every interface of the panel is seized, so macOS no longer moves the mouse pointer. All
/// callbacks arrive on the main run loop; a panel sends about 125 small reports per second.
@MainActor
public final class TouchDevice {
    public enum State: Equatable, Sendable {
        case stopped
        /// No panel is connected.
        case waiting
        case needsPermission
        /// Permission is granted, but macOS applies it only after a restart of the app.
        case needsRelaunch
        /// Another program has seized the panel.
        case busy
        case running
        case failed(IOReturn)
    }

    public private(set) var state = State.stopped {
        didSet { if state != oldValue { log.info("state \(String(describing: self.state), privacy: .public)"); onState?(state) } }
    }
    public var onState: ((State) -> Void)?
    /// Fingers and the USB location of their panel.
    public var onContacts: (([Contact], Int?) -> Void)?
    /// USB locations of the touch panels that fit, also of those that are not read.
    public private(set) var locations: Set<Int> = [] { didSet { if locations != oldValue { onLocations?(locations) } } }
    public var onLocations: ((Set<Int>) -> Void)?
    /// Reads only the panel at this USB location, as long as it is connected. Two panels can have the same controller.
    public var location: Int? { didSet { if location != oldValue { reopenSoon() } } }
    /// The panel went away. Fingers on it were not lifted, so they must not count as a tap.
    public var onLost: (() -> Void)?

    private final class Interface {
        let device: IOHIDDevice
        let layout: HIDReportLayout
        let isDigitizer: Bool
        let location: Int?
        let buffer: UnsafeMutablePointer<UInt8>
        static let bufferSize = 256

        init(device: IOHIDDevice, layout: HIDReportLayout, isDigitizer: Bool, location: Int?) {
            self.device = device
            self.layout = layout
            self.isDigitizer = isDigitizer
            self.location = location
            buffer = .allocate(capacity: Self.bufferSize)
        }

        deinit { buffer.deallocate() }
    }

    private let log = Logger(subsystem: "de.feltedred.glasdeck", category: "touch")
    private let panel: KnownPanel?
    private let runLoopMode = CFRunLoopMode.commonModes.rawValue
    private var manager: IOHIDManager?
    private var interfaces: [Interface] = []
    private var openError: IOReturn?
    private var refusalsWithPermission = 0
    private var retryTimer: Timer?
    private var wakeObserver: (any NSObjectProtocol)?
    /// Locations whose digitizer talks; from then on, the mouse interface only repeats its first finger.
    private var talkingDigitizers: Set<Int?> = []
    /// Kinds of reports already written to the log.
    private var seenReports: Set<UInt8> = []

    /// - Parameter panel: reads only this panel; nil reads every touch screen that is connected.
    public init(panel: KnownPanel?) {
        self.panel = panel
    }

    public func start() {
        guard state == .stopped else { return }
        if IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeUnknown {
            IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
        }
        open()
        retryTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.retry() }
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reopen() }
        }
    }

    public func stop() {
        guard state != .stopped else { return }
        retryTimer?.invalidate()
        retryTimer = nil
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        wakeObserver = nil
        close()
        state = .stopped
    }

    private func retry() {
        switch state {
        case .needsPermission:
            if IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted { reopen() }
        case .busy, .failed: reopen()
        case .stopped, .waiting, .running, .needsRelaunch: break
        }
    }

    private func reopen() {
        close()
        open()
    }

    /// Not at once, because the wish often comes from a callback of a panel that would be closed.
    private func reopenSoon() {
        Task { if self.state != .stopped { self.reopen() } }
    }

    private func open() {
        openError = nil
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        // Mice are matched as well: many panels send their finger through a mouse interface.
        // `attach` leaves out every mouse that does not belong to a touch screen.
        var matches: [[String: Any]] = [
            [kIOHIDDeviceUsagePageKey: kHIDPage_Digitizer, kIOHIDDeviceUsageKey: kHIDUsage_Dig_TouchScreen],
            [kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop, kIOHIDDeviceUsageKey: kHIDUsage_GD_Mouse],
        ]
        if let panel {
            for i in matches.indices {
                matches[i][kIOHIDVendorIDKey] = panel.touchVendorID
                matches[i][kIOHIDProductIDKey] = panel.touchProductID
            }
        }
        IOHIDManagerSetDeviceMatchingMultiple(manager, matches as CFArray)
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, device in
            let owner = Unmanaged<TouchDevice>.fromOpaque(context!).takeUnretainedValue()
            nonisolated(unsafe) let device = device
            MainActor.assumeIsolated { owner.attach(device) }
        }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, device in
            let owner = Unmanaged<TouchDevice>.fromOpaque(context!).takeUnretainedValue()
            nonisolated(unsafe) let device = device
            MainActor.assumeIsolated { owner.detach(device) }
        }, context)
        // The manager is not opened itself: each interface is seized separately, so that one busy
        // interface does not block the other.
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), runLoopMode)
        self.manager = manager
        updateState()
    }

    private func close() {
        for interface in interfaces {
            setInputMode(interface, multitouch: false)
            IOHIDDeviceUnscheduleFromRunLoop(interface.device, CFRunLoopGetMain(), runLoopMode)
            IOHIDDeviceClose(interface.device, IOOptionBits(kIOHIDOptionsTypeSeizeDevice))
        }
        if !interfaces.isEmpty { onLost?() }
        interfaces = []
        talkingDigitizers = []
        locations = []
        if let manager {
            IOHIDManagerRegisterDeviceMatchingCallback(manager, nil, nil)
            IOHIDManagerRegisterDeviceRemovalCallback(manager, nil, nil)
            IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), runLoopMode)
        }
        manager = nil
    }

    private func attach(_ device: IOHIDDevice) {
        guard !interfaces.contains(where: { $0.device === device }) else { return }
        let isTouchScreen = Self.isTouchScreen(device)
        // The mouse of the user must never be seized.
        guard panel != nil || isTouchScreen || siblings(of: device).contains(where: Self.isTouchScreen) else { return }
        // The mouse interface may have been reported before its touch screen.
        defer { if panel == nil, isTouchScreen { siblings(of: device).filter { !Self.isTouchScreen($0) }.forEach(attach) } }
        let place = Self.location(device)
        if let place { locations.insert(place) }
        guard Self.reads(place, chosen: location, connected: locations) else { return }
        // The others were only read until the chosen one was found.
        if let place, place == location { interfaces.filter { $0.location != place }.forEach(release) }
        let result = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeSeizeDevice))
        guard result == kIOReturnSuccess else {
            log.error("cannot seize interface: 0x\(String(UInt32(bitPattern: result), radix: 16), privacy: .public)")
            if result == kIOReturnNotPermitted, IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted {
                refusalsWithPermission += 1
            }
            openError = result
            updateState()
            return
        }
        refusalsWithPermission = 0
        let descriptor = IOHIDDeviceGetProperty(device, kIOHIDReportDescriptorKey as CFString) as? Data ?? Data()
        let page = IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsagePageKey as CFString) as? Int
        let interface = Interface(device: device, layout: HIDReportLayout(descriptor: [UInt8](descriptor)), isDigitizer: page == kHIDPage_Digitizer, location: place)
        interfaces.append(interface)
        log.info("seized interface, usage page \(page ?? -1), up to \(interface.layout.maxContacts) fingers")
        setInputMode(interface, multitouch: true)

        IOHIDDeviceRegisterInputReportCallback(device, interface.buffer, Interface.bufferSize, { context, result, sender, _, reportID, report, length in
            guard result == kIOReturnSuccess, let context, let sender else { return }
            let owner = Unmanaged<TouchDevice>.fromOpaque(context).takeUnretainedValue()
            let bytes = Array(UnsafeBufferPointer(start: report, count: length))
            nonisolated(unsafe) let device = sender
            MainActor.assumeIsolated { owner.receive(from: device, reportID: UInt8(truncatingIfNeeded: reportID), bytes: bytes) }
        }, Unmanaged.passUnretained(self).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetMain(), runLoopMode)
        updateState()
    }

    private static func isTouchScreen(_ device: IOHIDDevice) -> Bool {
        IOHIDDeviceConformsTo(device, UInt32(kHIDPage_Digitizer), UInt32(kHIDUsage_Dig_TouchScreen))
    }

    /// Without a choice, or while the chosen panel is not connected, every panel is read.
    static func reads(_ location: Int?, chosen: Int?, connected: Set<Int>) -> Bool {
        guard let chosen, connected.contains(chosen) else { return true }
        return location == chosen
    }

    private static func location(_ device: IOHIDDevice) -> Int? {
        (IOHIDDeviceGetProperty(device, kIOHIDLocationIDKey as CFString) as? Int).flatMap { $0 == 0 ? nil : $0 }
    }

    /// Gives the interface back to macOS.
    private func release(_ interface: Interface) {
        setInputMode(interface, multitouch: false)
        IOHIDDeviceUnscheduleFromRunLoop(interface.device, CFRunLoopGetMain(), runLoopMode)
        IOHIDDeviceClose(interface.device, IOOptionBits(kIOHIDOptionsTypeSeizeDevice))
        interfaces.removeAll { $0 === interface }
        onLost?()
    }

    /// Other matched interfaces of the same USB device.
    private func siblings(of device: IOHIDDevice) -> [IOHIDDevice] {
        func identity(_ device: IOHIDDevice) -> [Int]? {
            let values = [kIOHIDLocationIDKey, kIOHIDVendorIDKey, kIOHIDProductIDKey].compactMap { IOHIDDeviceGetProperty(device, $0 as CFString) as? Int }
            return values.count == 3 && values[0] != 0 ? values : nil
        }
        guard let manager, let own = identity(device), let all = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> else { return [] }
        return all.filter { $0 !== device && identity($0) == own }
    }

    private func detach(_ device: IOHIDDevice) {
        // The others are read again while the chosen panel is away.
        let place = Self.location(device)
        if let place, locations.remove(place) != nil, place == location { reopenSoon() }
        guard let index = interfaces.firstIndex(where: { $0.device === device }) else { return }
        IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetMain(), runLoopMode)
        interfaces.remove(at: index)
        talkingDigitizers.remove(place)
        onLost?()
        updateState()
    }

    private func updateState() {
        // One interface without the other may stay silent, so any error counts.
        if !interfaces.isEmpty, openError == nil {
            state = .running
        } else if IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) != kIOHIDAccessTypeGranted {
            state = .needsPermission
        } else {
            switch openError {
            case nil: state = .waiting
            case kIOReturnExclusiveAccess: state = .busy
            case kIOReturnNotPermitted: state = refusalsWithPermission >= 2 ? .needsRelaunch : .needsPermission
            case let error?: state = .failed(error)
            }
        }
    }

    /// The panel starts as a mouse with one finger. The Xeneon Edge accepts the command, but
    /// offers no way to read back whether it took effect.
    private func setInputMode(_ interface: Interface, multitouch: Bool) {
        guard let mode = interface.layout.inputMode, mode.byteCount >= 1 else { return }
        var report = [mode.reportID] + [UInt8](repeating: 0, count: mode.byteCount)
        report[1] = multitouch ? 2 : 0
        let result = IOHIDDeviceSetReport(interface.device, kIOHIDReportTypeFeature, CFIndex(mode.reportID), report, report.count)
        if result != kIOReturnSuccess { log.error("cannot set input mode: 0x\(String(UInt32(bitPattern: result), radix: 16), privacy: .public)") }
    }

    private func receive(from sender: UnsafeMutableRawPointer, reportID: UInt8, bytes: [UInt8]) {
        guard let interface = interfaces.first(where: { Unmanaged.passUnretained($0.device).toOpaque() == sender }) else { return }
        if seenReports.insert(reportID).inserted {
            log.notice("first report \(reportID): \(bytes.map { String(format: "%02x", $0) }.joined(separator: " "), privacy: .public)")
        }
        guard let contacts = interface.layout.contacts(reportID: reportID, bytes: bytes) else { return }
        if interface.isDigitizer {
            if !contacts.isEmpty { talkingDigitizers.insert(interface.location) }
        } else if talkingDigitizers.contains(interface.location) {
            return
        }
        onContacts?(contacts, interface.location)
    }
}
