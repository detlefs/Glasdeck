import Foundation

/// A value a widget of the user can show. The names are also the topics of the web widgets.
public enum SystemValue: String, Codable, Sendable, CaseIterable, Identifiable {
    case cpu = "cpu.usage", gpu = "gpu.usage"
    case memory = "memory.used", pressure = "memory.pressure", swap = "memory.swap"
    case diskUsed = "disk.used", diskFree = "disk.free"
    case received = "network.received", sent = "network.sent"
    case cpuTemperature = "temperature.cpu", gpuTemperature = "temperature.gpu", ssdTemperature = "temperature.ssd"
    case processes = "processes.count", battery = "battery.level"
    public var id: Self { self }

    public var topics: SystemTopics {
        switch self {
        case .cpu: .cpu
        case .gpu: .gpu
        case .memory, .pressure, .swap: .memory
        case .diskUsed, .diskFree: .disk
        case .received, .sent: .network
        case .cpuTemperature, .gpuTemperature, .ssdTemperature: .temperature
        case .processes: .processes
        case .battery: .batteries
        }
    }

    /// "%", "°C", "B", "B/s" or empty.
    public var unit: String {
        switch self {
        case .cpu, .gpu, .memory, .pressure, .diskUsed, .battery: "%"
        case .swap, .diskFree: "B"
        case .received, .sent: "B/s"
        case .cpuTemperature, .gpuTemperature, .ssdTemperature: "°C"
        case .processes: ""
        }
    }

    /// nil if this Mac does not report it. Shares are 0...100.
    public func read(_ sample: SystemSample) -> Double? {
        switch self {
        case .cpu: sample.cpu.map { $0 * 100 }
        case .gpu: sample.gpu.map { $0 * 100 }
        case .memory: sample.memory.map { $0.used / max($0.total, 1) * 100 }
        case .pressure: sample.memory?.pressure.map { $0.share * 100 }
        case .swap: sample.memory?.swap
        case .diskUsed: sample.volumes.first.map { $0.used * 100 }
        case .diskFree: sample.volumes.first?.free
        case .received: sample.traffic?.received
        case .sent: sample.traffic?.sent
        case .cpuTemperature: sample.temperatures[.cpu]
        case .gpuTemperature: sample.temperatures[.gpu]
        case .ssdTemperature: sample.temperatures[.ssd]
        case .processes: sample.processCount > 0 ? Double(sample.processCount) : nil
        case .battery: sample.batteries.first { $0.kind == .mac }.map { $0.level * 100 }
        }
    }
}

/// Where a value of a builder widget comes from. `kind` decides which fields count.
public struct ValueSource: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable, CaseIterable { case system, connection, web }

    public var kind = Kind.system
    public var system = SystemValue.cpu
    public var connection: UUID?
    /// `Reading.id` within the connection, for example an entity of Home Assistant.
    public var reading = ""
    public var address = ""
    /// Place of the value in a JSON answer, see `JSONValues`; empty for the whole answer.
    public var path = ""
    /// Seconds between two requests to the address.
    public var every = 60

    public init() {}
}

/// A line, bar, ring or chart of a builder widget.
public struct BuilderPart: Codable, Equatable, Sendable, Identifiable {
    public enum Style: String, Codable, Sendable, CaseIterable { case number, bar, ring, chart }

    public var id = UUID()
    public var label = ""
    public var source = ValueSource()
    public var style = Style.number
    /// Empty: the unit of the source.
    public var unit = ""
    public var decimals = 0
    /// Ends of the bar, ring or chart; nil chooses them by the value.
    public var minimum: Double?
    public var maximum: Double?
    /// The value is shown in red above this limit, or below it.
    public var warning: Double?
    public var warnsBelow = false

    public init(_ style: Style = .number, _ source: ValueSource = ValueSource()) {
        self.style = style
        self.source = source
    }

    /// Without limits such as "∞", which a number field accepts but a file and a scale do not.
    public var checked: BuilderPart {
        var part = self
        for path in [\BuilderPart.minimum, \.maximum, \.warning] where part[keyPath: path]?.isFinite == false { part[keyPath: path] = nil }
        return part
    }

    public func warns(_ number: Double) -> Bool { warning.map { warnsBelow ? number <= $0 : number >= $0 } ?? false }

    /// Ends of the scale for the values shown.
    public func scale(_ numbers: [Double], unit: String) -> ClosedRange<Double> {
        // Percent and everything without a better clue is 0...100; larger or negative values stretch the scale.
        let highest = numbers.max() ?? 0, isAmount = unit.hasPrefix("B")
        let low = minimum ?? min(0, numbers.min() ?? 0)
        let high = maximum ?? (isAmount || style == .chart && unit != "%" ? highest : max(100, highest))
        return low...(high > low ? high : max(low + 1, low.nextUp))
    }
}

/// A single value from a source.
public struct Value: Equatable, Sendable {
    /// nil for words.
    public var number: Double?
    /// As the source writes it.
    public var text: String
    public var unit: String

    public init(number: Double?, text: String, unit: String = "") {
        self.number = number
        self.text = text
        self.unit = unit
    }

    public init(_ reading: Reading) {
        self.init(number: reading.number, text: reading.value, unit: reading.unit)
    }
}

/// Values in a JSON answer. A path names the keys and the places in lists, joined with dots: `rooms.0.temperature`.
public enum JSONValues {
    /// All values with their paths, for the choice in the settings.
    public static func all(in data: Data, limit: Int = 300) -> [(path: String, value: Value)] {
        guard let root = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) else {
            return text(data).map { [("", $0)] } ?? []
        }
        var found: [(String, Value)] = []
        func walk(_ object: Any, _ path: String) {
            guard found.count < limit else { return }
            func below(_ key: String) -> String { path.isEmpty ? key : path + "." + key }
            if let object = object as? [String: Any] {
                for key in object.keys.sorted() { walk(object[key]!, below(key)) }
            } else if let list = object as? [Any] {
                for (i, item) in list.enumerated().prefix(limit) { walk(item, below(String(i))) }
            } else if let value = value(object) { found.append((path, value)) }
        }
        walk(root, "")
        return found
    }

    /// nil if there is no single value at the path.
    public static func value(in data: Data, at path: String) -> Value? { values(in: data, at: [path])[path] }

    /// Paths without a single value are missing.
    public static func values(in data: Data, at paths: Set<String>) -> [String: Value] {
        let root = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)
        return paths.reduce(into: [:]) { found, path in
            guard let root else { found[path] = path.isEmpty ? text(data) : nil; return }
            found[path] = find(root, path.isEmpty ? [] : path.split(separator: ".", omittingEmptySubsequences: false)[...]).flatMap(value)
        }
    }

    private static func find(_ object: Any, _ path: ArraySlice<Substring>) -> Any? {
        guard let first = path.first else { return object }
        if let list = object as? [Any] {
            guard let i = Int(first), list.indices.contains(i) else { return nil }
            return find(list[i], path.dropFirst())
        }
        guard let object = object as? [String: Any] else { return nil }
        // A key can contain dots itself.
        for end in path.indices {
            if let next = object[path[...end].joined(separator: ".")], let found = find(next, path[(end + 1)...]) { return found }
        }
        return nil
    }

    private static func value(_ object: Any) -> Value? {
        switch object {
        // Truth values arrive as numbers.
        case let number as NSNumber where CFGetTypeID(number) == CFBooleanGetTypeID(): Value(number: number.doubleValue, text: number.boolValue ? "true" : "false")
        case let number as NSNumber: Value(number: number.doubleValue.isFinite ? number.doubleValue : nil, text: number.stringValue)
        case let text as String: Value(number: finite(text), text: String(text.prefix(200)))
        default: nil
        }
    }

    /// An answer that is no JSON, such as a plain "21.5".
    private static func text(_ data: Data) -> Value? {
        guard let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return Value(number: finite(text), text: String(text.prefix(200)))
    }

    static func finite(_ text: String) -> Double? { Double(text).flatMap { $0.isFinite ? $0 : nil } }
}

/// Loads small answers from the web, without cookies, cache or credentials.
public struct WebFetcher: Sendable {
    public static let limit = 2_000_000

    private let session: URLSession

    public init(configuration: URLSessionConfiguration = .ephemeral) {
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 30
        session = URLSession(configuration: configuration)
    }

    /// Only http and https, and no password in the address.
    public static func url(_ text: String) -> URL? {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)), ["http", "https"].contains(url.scheme?.lowercased()),
              url.host()?.isEmpty == false, url.user() == nil, url.password() == nil else { return nil }
        return url
    }

    /// Only to the same host, and never from https to http.
    public static func mayRedirect(from old: URL?, to new: URL?) -> Bool {
        guard let old, let new, url(new.absoluteString) != nil else { return false }
        return old.host()?.lowercased() == new.host()?.lowercased() && !(old.scheme?.lowercased() == "https" && new.scheme?.lowercased() == "http")
    }

    /// - Parameter allowsLocal: false keeps a public name from leading to this Mac or into the home network.
    public func load(_ url: URL, allowsLocal: Bool) async throws -> (status: Int, data: Data) {
        try await load(url, allowsLocal: allowsLocal, lookup: LocalNetwork.resolvesToLocal)
    }

    /// - Parameter lookup: whether a name leads to a local address; replaced by the tests.
    func load(_ url: URL, allowsLocal: Bool, lookup: (String) async -> Bool) async throws -> (status: Int, data: Data) {
        guard Self.url(url.absoluteString) != nil, let host = url.host() else { throw ConnectionError.badAddress }
        // Keeps the request from being sent. The name could lead elsewhere a moment later, so the answer is checked as well.
        if !allowsLocal, await lookup(host) { throw ConnectionError.localAddress }
        var request = URLRequest(url: url)
        request.setValue("Glasdeck", forHTTPHeaderField: "User-Agent")
        let transfer = Transfer()
        let (bytes, response) = try await session.bytes(for: request, delegate: transfer)
        guard let response = response as? HTTPURLResponse, response.expectedContentLength <= Self.limit else { bytes.task.cancel(); throw ConnectionError.unexpectedAnswer }
        var data = Data()
        for try await byte in bytes {
            data.append(byte)
            if data.count > Self.limit { bytes.task.cancel(); throw ConnectionError.unexpectedAnswer }
        }
        if !allowsLocal, await transfer.wasLocal() { throw ConnectionError.localAddress }
        return (response.statusCode, data)
    }

    /// The answer, or an error for every status but success. For addresses the user has allowed in full, wherever they lead.
    public func data(_ url: URL) async throws -> Data {
        let (status, data) = try await load(url, allowsLocal: true)
        switch status {
        case 200..<300: return data
        case 429: throw ConnectionError.busy
        default: throw ConnectionError.status(status)
        }
    }

    private final class Transfer: NSObject, URLSessionTaskDelegate {
        private let (metrics, report) = AsyncStream.makeStream(of: URLSessionTaskMetrics.self)

        /// Whether one of the connections led to a local address. A proxy is often one and looks up the name itself.
        func wasLocal() async -> Bool {
            for await metrics in metrics {
                return metrics.transactionMetrics.contains { !$0.isProxyConnection && ($0.remoteAddress.map(LocalNetwork.isLocal(address:)) ?? true) }
            }
            return true
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
            report.yield(metrics)
            report.finish()
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) { report.finish() }

        /// The user has allowed one server, so a redirect must not lead to another one.
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? {
            WebFetcher.mayRedirect(from: task.originalRequest?.url, to: request.url) ? request : nil
        }
    }
}

// MARK: - Reading files with missing fields

extension ValueSource {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        try c.read(.kind, into: &kind)
        try c.read(.system, into: &system)
        try c.read(.connection, into: &connection)
        try c.read(.reading, into: &reading)
        try c.read(.address, into: &address)
        try c.read(.path, into: &path)
        try c.read(.every, into: &every)
    }
}

extension BuilderPart {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        try c.read(.id, into: &id)
        try c.read(.label, into: &label)
        try c.read(.source, into: &source)
        try c.read(.style, into: &style)
        try c.read(.unit, into: &unit)
        try c.read(.decimals, into: &decimals)
        try c.read(.minimum, into: &minimum)
        try c.read(.maximum, into: &maximum)
        try c.read(.warning, into: &warning)
        try c.read(.warnsBelow, into: &warnsBelow)
    }
}
