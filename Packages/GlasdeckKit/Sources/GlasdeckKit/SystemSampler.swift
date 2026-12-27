import Foundation
import IOKit
import IOKit.ps
import os

/// One measurement of the computer. Values that could not be read are nil or empty.
public struct SystemSample: Equatable, Sendable {
    public struct Memory: Equatable, Sendable {
        /// How hard the system works to free memory.
        public struct Pressure: Equatable, Sendable {
            public enum Level: Int, Sendable { case normal = 1, warning = 2, critical = 4 }
            /// 0...1, the part of the memory the system cannot hand out at once.
            public var share: Double
            public var level: Level

            public init(share: Double, level: Level) {
                self.share = share
                self.level = level
            }
        }

        public var pressure: Pressure?
        public var total = 0.0, wired = 0.0, apps = 0.0, compressed = 0.0, swap = 0.0
        public init() {}
        public var used: Double { wired + apps + compressed }
    }

    public struct Volume: Equatable, Sendable, Identifiable {
        public var name: String
        public var total: Double
        public var free: Double
        public var id: String { name }
        public var used: Double { total > 0 ? min(max(1 - free / total, 0), 1) : 0 }
    }

    public struct Consumer: Equatable, Sendable, Identifiable {
        public var name: String
        /// Share of one core, 1 = 100 %.
        public var cpu: Double
        public var id: String { name }
    }

    public struct Battery: Equatable, Sendable, Identifiable {
        public enum Kind: Sendable { case mac, ups, keyboard, mouse, trackpad, headphones, gamepad, other }

        /// One of several batteries of a device: "Left", "Right" or "Case".
        public struct Part: Equatable, Sendable {
            public var name: String
            public var level: Double

            public init(name: String, level: Double) {
                self.name = name
                self.level = level
            }
        }

        public var id: Int
        public var name: String
        public var kind: Kind
        /// 0...1
        public var level: Double
        public var isCharging = false
        public var isLow = false
        public var parts: [Part] = []

        public init(id: Int, name: String, kind: Kind, level: Double, isCharging: Bool = false, isLow: Bool = false, parts: [Part] = []) {
            self.id = id
            self.name = name
            self.kind = kind
            self.level = level
            self.isCharging = isCharging
            self.isLow = isLow
            self.parts = parts
        }
    }

    /// Bytes per second.
    public struct Traffic: Equatable, Sendable {
        public var received = 0.0, sent = 0.0
    }

    public enum Sensor: String, Sendable, CaseIterable { case cpu, gpu, ssd, battery }

    /// Load per core, 0...1.
    public var cores: [Double] = []
    public var gpu: Double?
    public var memory: Memory?
    public var traffic: Traffic?
    public var volumes: [Volume] = []
    public var temperatures: [Sensor: Double] = [:]
    public var consumers: [Consumer] = []
    public var processCount = 0
    public var batteries: [Battery] = []

    public init() {}

    public var cpu: Double? { cores.isEmpty ? nil : cores.reduce(0, +) / Double(cores.count) }
}

/// What a sample has to contain. Only what a widget shows is measured.
public struct SystemTopics: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let cpu = Self(rawValue: 1), gpu = Self(rawValue: 2), memory = Self(rawValue: 4), network = Self(rawValue: 8)
    public static let disk = Self(rawValue: 16), temperature = Self(rawValue: 32), processes = Self(rawValue: 64), batteries = Self(rawValue: 128)
}

public actor SystemSampler {
    private let log = Logger(subsystem: "de.feltedred.glasdeck", category: "system")
    private var lastTicks: [(busy: UInt32, total: UInt32)] = []
    private var lastTraffic: (time: TimeInterval, received: UInt64, sent: UInt64)?
    private var volumes: (time: TimeInterval, list: [SystemSample.Volume]) = (-1000, [])
    private var processes: (time: TimeInterval, list: [SystemSample.Consumer], count: Int) = (-1000, [], 0)
    private let sensors = TemperatureSensors()

    /// For example "Apple M4 Pro".
    public nonisolated let chip: String = sysctlString("machdep.cpu.brand_string") ?? ""

    public init() {}

    public func sample(_ topics: SystemTopics) -> SystemSample {
        var sample = SystemSample()
        let now = ProcessInfo.processInfo.systemUptime
        if topics.contains(.cpu) { sample.cores = readCores() }
        if topics.contains(.gpu) { sample.gpu = readGPU() }
        if topics.contains(.memory) { sample.memory = readMemory() }
        if topics.contains(.network) { sample.traffic = readTraffic(now) }
        if topics.contains(.temperature) { sample.temperatures = sensors?.read() ?? [:] }
        if topics.contains(.disk) {
            if now - volumes.time > 30 { volumes = (now, readVolumes()) }
            sample.volumes = volumes.list
        }
        if topics.contains(.processes) {
            if now - processes.time > 3 {
                let (list, count) = readProcesses()
                processes = (now, list, count)
            }
            sample.consumers = processes.list
            sample.processCount = processes.count
        }
        if topics.contains(.batteries) { sample.batteries = readBatteries() }
        return sample
    }

    private func readCores() -> [Double] {
        var count: natural_t = 0, info: processor_info_array_t?, size: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &count, &info, &size) == KERN_SUCCESS, let info else { return [] }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(size) * vm_size_t(MemoryLayout<integer_t>.stride)) }
        let ticks: [(busy: UInt32, total: UInt32)] = (0..<Int(count)).map { core in
            let state = (0..<Int(CPU_STATE_MAX)).map { UInt32(bitPattern: info[core * Int(CPU_STATE_MAX) + $0]) }
            let total = state.reduce(0, &+)
            return (total &- state[Int(CPU_STATE_IDLE)], total)
        }
        defer { lastTicks = ticks }
        guard lastTicks.count == ticks.count else { return ticks.map { _ in 0 } }
        return zip(ticks, lastTicks).map { new, old in
            let total = new.total &- old.total
            return total == 0 ? 0 : min(Double(new.busy &- old.busy) / Double(total), 1)
        }
    }

    private func readGPU() -> Double? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            // Undocumented keys, therefore optional all the way.
            let statistics = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any]
            if let load = statistics?["Device Utilization %"] as? Double { return min(max(load / 100, 0), 1) }
        }
        return nil
    }

    private static func number(_ name: String) -> Int32? {
        var value: Int32 = 0, size = MemoryLayout<Int32>.size
        return sysctlbyname(name, &value, &size, nil, 0) == 0 ? value : nil
    }

    private func readMemory() -> SystemSample.Memory? {
        var info = vm_statistics64(), size = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &size) }
        }
        guard result == KERN_SUCCESS else { return nil }
        let page = Double(getpagesize())
        var memory = SystemSample.Memory()
        memory.total = Double(ProcessInfo.processInfo.physicalMemory)
        memory.wired = Double(info.wire_count) * page
        memory.apps = max(Double(info.internal_page_count) - Double(info.purgeable_count), 0) * page
        memory.compressed = Double(info.compressor_page_count) * page
        var swap = xsw_usage(), swapSize = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0) == 0 { memory.swap = Double(swap.xsu_used) }
        // The values behind the `memory_pressure` tool.
        if let free = Self.number("kern.memorystatus_level"), let level = Self.number("kern.memorystatus_vm_pressure_level").flatMap({ SystemSample.Memory.Pressure.Level(rawValue: Int($0)) }) {
            memory.pressure = .init(share: 1 - Double(min(max(free, 0), 100)) / 100, level: level)
        }
        return memory
    }

    /// Sum of the Ethernet and Wi-Fi interfaces. VPN tunnels run through them and would count twice.
    private func readTraffic(_ now: TimeInterval) -> SystemSample.Traffic? {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0], length = 0
        guard sysctl(&mib, 6, nil, &length, nil, 0) == 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: length)
        guard sysctl(&mib, 6, &buffer, &length, nil, 0) == 0 else { return nil }
        var received: UInt64 = 0, sent: UInt64 = 0
        buffer.withUnsafeBytes { raw in
            var offset = 0
            while offset + MemoryLayout<if_msghdr>.size <= length {
                let header = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr.self)
                guard header.ifm_msglen > 0 else { break }
                if Int32(header.ifm_type) == RTM_IFINFO2, offset + MemoryLayout<if_msghdr2>.size <= length {
                    let message = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                    var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                    if if_indextoname(UInt32(message.ifm_index), &name) != nil, name[0] == 101, name[1] == 110 { // "en"
                        received += message.ifm_data.ifi_ibytes
                        sent += message.ifm_data.ifi_obytes
                    }
                }
                offset += Int(header.ifm_msglen)
            }
        }
        defer { lastTraffic = (now, received, sent) }
        // Counters fall when an interface disappears.
        guard let last = lastTraffic, now > last.time, received >= last.received, sent >= last.sent else { return .init() }
        return .init(received: Double(received - last.received) / (now - last.time), sent: Double(sent - last.sent) / (now - last.time))
    }

    /// Local volumes, the startup disk first.
    private func readVolumes() -> [SystemSample.Volume] {
        let keys: Set<URLResourceKey> = [.volumeNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey, .volumeAvailableCapacityForImportantUsageKey, .volumeIsLocalKey, .volumeIsReadOnlyKey, .volumeIsRootFileSystemKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: Array(keys), options: .skipHiddenVolumes) ?? []
        return urls.compactMap { url -> (root: Bool, volume: SystemSample.Volume)? in
            guard let values = try? url.resourceValues(forKeys: keys), values.volumeIsLocal == true, let name = values.volumeName, let total = values.volumeTotalCapacity, total > 0 else { return nil }
            let root = values.volumeIsRootFileSystem == true
            if values.volumeIsReadOnly == true, !root { return nil } // disk images
            let important = values.volumeAvailableCapacityForImportantUsage ?? 0
            let free = important > 0 ? Double(important) : Double(values.volumeAvailableCapacity ?? 0)
            return (root, .init(name: name, total: Double(total), free: free))
        }
        .sorted { $0.root && !$1.root }.map(\.volume)
    }

    private typealias CopySources = @convention(c) (Int32) -> Unmanaged<CFTypeRef>?
    /// The public function knows the battery of the Mac and a UPS only. Bluetooth devices come from
    /// its private sibling, which `pmset -g accps` uses; without it, only they are missing.
    private let copySources = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW)
        .flatMap { dlsym($0, "IOPSCopyPowerSourcesByType") }.map { unsafeBitCast($0, to: CopySources.self) }
    private static let accessories: Int32 = 4

    private func readBatteries() -> [SystemSample.Battery] {
        let sources = [IOPSCopyPowerSourcesInfo(), copySources?(Self.accessories)].compactMap { $0?.takeRetainedValue() }
        return Self.batteries(sources.flatMap { info in
            (IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as [CFTypeRef]? ?? []).compactMap { IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any] }
        })
    }

    /// The Mac first, then the lowest levels, so that a short list shows what matters.
    static func batteries(_ sources: [[String: Any]]) -> [SystemSample.Battery] {
        func share(_ source: [String: Any]) -> Double? {
            guard source[kIOPSIsPresentKey] as? Bool != false, let now = (source[kIOPSCurrentCapacityKey] as? NSNumber)?.doubleValue, let full = (source[kIOPSMaxCapacityKey] as? NSNumber)?.doubleValue, full > 0 else { return nil }
            return min(max(now / full, 0), 1)
        }
        var found: [SystemSample.Battery] = []
        for (index, source) in sources.enumerated() {
            guard let level = share(source) else { continue }
            let category = source["Accessory Category"] as? String ?? ""
            let kind: SystemSample.Battery.Kind = switch (source[kIOPSTypeKey] as? String, category) {
            case (kIOPSInternalBatteryType, _): .mac
            case (kIOPSUPSType, _): .ups
            case (_, "Keyboard"): .keyboard
            case (_, "Mouse"): .mouse
            case (_, "Trackpad"): .trackpad
            case (_, "Headset"), (_, "Headphone"), (_, "Headphones"): .headphones
            case (_, "Game Controller"), (_, "Gamepad"): .gamepad
            default: .other
            }
            let parts = (source["Combined Parts"] as? [[String: Any]] ?? []).compactMap { part in
                share(part).map { SystemSample.Battery.Part(name: part["Part Identifier"] as? String ?? "", level: $0) }
            }
            let id = source[kIOPSPowerSourceIDKey] as? Int ?? -index, name = source[kIOPSNameKey] as? String ?? category
            let isCharging = source[kIOPSIsChargingKey] as? Bool ?? false, limit = (source["Low Warn Level"] as? NSNumber)?.doubleValue ?? 20
            found.append(.init(id: id, name: name, kind: kind, level: level, isCharging: isCharging, isLow: level * 100 <= limit, parts: parts))
        }
        return found.sorted { a, b in
            if (a.kind == .mac) != (b.kind == .mac) { return a.kind == .mac }
            return (a.level, a.name) < (b.level, b.name)
        }
    }

    /// `ps` may see the processes of all users; `libproc` would only show those of the own user.
    private func readProcesses() -> ([SystemSample.Consumer], Int) {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(filePath: "/bin/ps")
        process.arguments = ["-Aceo", "pcpu=,comm="]
        process.environment = ["LC_ALL": "C"] // decimal point
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch {
            log.error("ps failed: \(error.localizedDescription, privacy: .public)")
            return ([], 0)
        }
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        return Self.parseProcesses(output)
    }

    static func parseProcesses(_ output: String) -> ([SystemSample.Consumer], Int) {
        var load: [String: Double] = [:], count = 0
        for line in output.split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            guard parts.count == 2, let cpu = Double(parts[0]) else { continue }
            count += 1
            load[parts[1].trimmingCharacters(in: .whitespaces), default: 0] += cpu / 100
        }
        let top = load.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(10)
        return (top.map { .init(name: $0.key, cpu: $0.value) }, count)
    }
}

private func sysctlString(_ name: String) -> String? {
    var size = 0
    guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
    var buffer = [UInt8](repeating: 0, count: size)
    guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
    return String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
}

/// Temperatures through a private part of IOKit, because macOS has no public one. Everything is
/// looked up at run time; if Apple removes it, the widget shows "not available".
private struct TemperatureSensors {
    private typealias Create = @convention(c) (CFAllocator?) -> Unmanaged<AnyObject>?
    private typealias SetMatching = @convention(c) (AnyObject, CFDictionary) -> Int32
    private typealias CopyServices = @convention(c) (AnyObject) -> Unmanaged<CFArray>?
    private typealias CopyProperty = @convention(c) (AnyObject, CFString) -> Unmanaged<CFTypeRef>?
    private typealias CopyEvent = @convention(c) (AnyObject, Int64, Int32, Int64) -> Unmanaged<AnyObject>?
    private typealias FloatValue = @convention(c) (AnyObject, Int32) -> Double

    private let client: AnyObject
    private let copyServices: CopyServices
    private let copyProperty: CopyProperty
    private let copyEvent: CopyEvent
    private let floatValue: FloatValue
    private static let temperatureEvent: Int64 = 15

    init?() {
        guard let library = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW) else { return nil }
        func symbol<T>(_ name: String, _ type: T.Type) -> T? { dlsym(library, name).map { unsafeBitCast($0, to: type) } }
        guard let create = symbol("IOHIDEventSystemClientCreate", Create.self),
              let setMatching = symbol("IOHIDEventSystemClientSetMatching", SetMatching.self),
              let copyServices = symbol("IOHIDEventSystemClientCopyServices", CopyServices.self),
              let copyProperty = symbol("IOHIDServiceClientCopyProperty", CopyProperty.self),
              let copyEvent = symbol("IOHIDServiceClientCopyEvent", CopyEvent.self),
              let floatValue = symbol("IOHIDEventGetFloatValue", FloatValue.self),
              let client = create(nil)?.takeRetainedValue() else { return nil }
        _ = setMatching(client, ["PrimaryUsagePage": 0xFF00, "PrimaryUsage": 5] as CFDictionary)
        self.client = client
        self.copyServices = copyServices
        self.copyProperty = copyProperty
        self.copyEvent = copyEvent
        self.floatValue = floatValue
    }

    func read() -> [SystemSample.Sensor: Double] {
        guard let services = copyServices(client)?.takeRetainedValue() as? [AnyObject] else { return [:] }
        var values: [SystemSample.Sensor: [Double]] = [:]
        for service in services {
            guard let name = copyProperty(service, "Product" as CFString)?.takeRetainedValue() as? String,
                  let sensor = temperatureSensor(named: name),
                  let event = copyEvent(service, Self.temperatureEvent, 0, 0)?.takeRetainedValue() else { continue }
            let value = floatValue(event, Int32(Self.temperatureEvent << 16))
            if (1...130).contains(value) { values[sensor, default: []].append(value) } // unused sensors report nonsense
        }
        // The hottest spot decides about throttling, so it is the one to show.
        return values.compactMapValues { $0.max() }
    }
}

/// Names differ between chips: "PMU tdie…" on M4, "pACC …", "eACC …" and "GPU …" on older ones.
func temperatureSensor(named name: String) -> SystemSample.Sensor? {
    if name.hasPrefix("GPU") { return .gpu }
    if name.hasPrefix("PMU tdie") || name.hasPrefix("pACC") || name.hasPrefix("eACC") { return .cpu }
    if name.hasPrefix("NAND") { return .ssd }
    if name.localizedCaseInsensitiveContains("battery") { return .battery }
    return nil
}
