import CryptoKit
import Foundation

/// Access to a third-party system. Stored per computer, never in a profile; the secret is in the Keychain.
public struct Connection: Codable, Equatable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable, CaseIterable { case homeAssistant, proxmox, github, claude }

    public var id = UUID()
    public var kind: Kind
    public var name: String
    /// Base address; empty for services with a fixed one.
    public var address = ""
    public var isOn = true
    /// SHA-256 of a self-signed certificate the user has accepted.
    public var certificate: String?

    public init(kind: Kind, name: String) {
        self.kind = kind
        self.name = name
    }

    public var baseURL: URL? {
        switch kind {
        case .github: return URL(string: "https://api.github.com")
        case .claude: return URL(string: "https://api.anthropic.com")
        case .homeAssistant, .proxmox:
            let text = address.trimmingCharacters(in: .whitespaces)
            guard let url = URL(string: text.hasSuffix("/") ? String(text.dropLast()) : text), let host = url.host(), !host.isEmpty, ["http", "https"].contains(url.scheme?.lowercased()), url.user() == nil else { return nil }
            return url
        }
    }
}

/// One line of a widget that shows a third-party system.
public struct Reading: Equatable, Sendable, Identifiable {
    public var id: String
    public var label: String
    public var value: String
    /// 0...1, for a bar.
    public var share: Double?
    /// State of something that can be switched; nil if it cannot.
    public var isOn: Bool?
    /// Web page with the details.
    public var link: URL?

    public init(id: String, label: String, value: String, share: Double? = nil, isOn: Bool? = nil, link: URL? = nil) {
        self.id = id
        self.label = label
        self.value = value
        self.share = share
        self.isOn = isOn
        self.link = link
    }
}

public enum ConnectionError: Error, Equatable {
    case badAddress
    case noSecret
    /// HTTP 401 or 403.
    case refused
    case status(Int)
    /// The certificate is not trusted; this is its SHA-256.
    case certificate(String)
    case unexpectedAnswer
}

public struct ConnectionClient: Sendable {
    let connection: Connection
    let secret: String
    let configuration: URLSessionConfiguration

    public init(_ connection: Connection, secret: String, configuration: URLSessionConfiguration = .ephemeral) {
        self.connection = connection
        self.secret = secret
        self.configuration = configuration
    }

    /// - Parameter entities: what to read; only used by Home Assistant.
    public func read(entities: [String] = [], now: Date = .now) async throws -> [Reading] {
        switch connection.kind {
        case .homeAssistant:
            if entities.isEmpty { _ = try await get("/api/"); return [] }
            return try await withThrowingTaskGroup(of: (Int, Reading).self) { group in
                for (i, entity) in entities.enumerated() where Self.isEntity(entity) {
                    group.addTask {
                        do { return (i, try Self.entity(try await get("/api/states/\(entity)"))) } catch ConnectionError.status(404) {
                            return (i, Reading(id: entity, label: entity, value: "?"))
                        }
                    }
                }
                return try await group.reduce(into: []) { $0.append($1) }.sorted { $0.0 < $1.0 }.map(\.1)
            }
        case .proxmox: return try Self.proxmox(try await get("/api2/json/cluster/resources"))
        case .github:
            async let reviews = search("reviews", "is:open is:pr review-requested:@me", page: "pulls")
            async let own = search("pulls", "is:open is:pr author:@me", page: "pulls")
            async let issues = search("issues", "is:open is:issue assignee:@me", page: "issues")
            return try await [reviews, own, issues]
        case .claude: return try await claude(now)
        }
    }

    // MARK: - Home Assistant

    /// `light.kitchen`; anything else must not get into a URL.
    public static func isEntity(_ text: String) -> Bool { text.wholeMatch(of: /[a-z0-9_]+\.[a-z0-9_]+/) != nil }

    /// Entities with their names, for the choice in the settings.
    public func entities() async throws -> [Reading] {
        guard let list = try JSONSerialization.jsonObject(with: try await get("/api/states")) as? [[String: Any]] else { throw ConnectionError.unexpectedAnswer }
        return list.compactMap(Self.entity).sorted { $0.id < $1.id }
    }

    /// Calls a service such as `light.toggle`.
    public func call(_ service: String, entity: String) async throws {
        guard Self.isEntity(service), entity.isEmpty || Self.isEntity(entity) else { throw ConnectionError.unexpectedAnswer }
        let body = try JSONSerialization.data(withJSONObject: entity.isEmpty ? [:] : ["entity_id": entity])
        _ = try await send("POST", "/api/services/" + service.replacing(".", with: "/"), body: body)
    }

    static func entity(_ data: Data) throws -> Reading {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any], let reading = entity(object) else { throw ConnectionError.unexpectedAnswer }
        return reading
    }

    private static let switchable: Set = ["light", "switch", "input_boolean", "fan", "automation", "humidifier", "siren"]

    private static func entity(_ object: [String: Any]) -> Reading? {
        guard let id = object["entity_id"] as? String, let state = object["state"] as? String else { return nil }
        let attributes = object["attributes"] as? [String: Any] ?? [:], unit = attributes["unit_of_measurement"] as? String
        let canSwitch = switchable.contains(String(id.prefix { $0 != "." })) && ["on", "off"].contains(state)
        let share = unit == "%" ? Double(state).map { min(max($0 / 100, 0), 1) } : nil
        return Reading(id: id, label: attributes["friendly_name"] as? String ?? id, value: unit.map { "\(state) \($0)" } ?? state, share: share, isOn: canSwitch ? state == "on" : nil)
    }

    // MARK: - Proxmox

    /// Nodes with CPU and memory, then the number of running guests.
    static func proxmox(_ data: Data) throws -> [Reading] {
        struct Answer: Decodable {
            struct Resource: Decodable {
                var type: String, node: String?, status: String?, cpu: Double?, mem: Double?, maxmem: Double?, template: Int?
            }
            var data: [Resource]
        }
        let all = try JSONDecoder().decode(Answer.self, from: data).data
        var readings: [Reading] = []
        for node in all.filter({ $0.type == "node" }).sorted(by: { ($0.node ?? "") < ($1.node ?? "") }) {
            let name = node.node ?? "?"
            guard node.status == "online" else {
                readings.append(Reading(id: "node-\(name)", label: name, value: node.status ?? "?"))
                continue
            }
            if let cpu = node.cpu { readings.append(Reading(id: "cpu-\(name)", label: "\(name) CPU", value: "\(Int((cpu * 100).rounded())) %", share: min(cpu, 1))) }
            if let mem = node.mem, let max = node.maxmem, max > 0 { readings.append(Reading(id: "ram-\(name)", label: "\(name) RAM", value: "\(Int((mem / max * 100).rounded())) %", share: min(mem / max, 1))) }
        }
        for (type, label) in [("qemu", "VM"), ("lxc", "LXC")] {
            let guests = all.filter { $0.type == type && $0.template != 1 }
            if !guests.isEmpty { readings.append(Reading(id: type, label: label, value: "\(guests.count { $0.status == "running" })/\(guests.count)")) }
        }
        return readings
    }

    // MARK: - GitHub

    /// Number of hits; the link opens the same search on the website.
    private func search(_ id: String, _ query: String, page: String) async throws -> Reading {
        struct Answer: Decodable { var total_count: Int }
        let count = try JSONDecoder().decode(Answer.self, from: try await get("/search/issues", query: [("q", query), ("per_page", "1")])).total_count
        let link = URL(string: "https://github.com/\(page)")?.appending(queryItems: [URLQueryItem(name: "q", value: query)])
        return Reading(id: id, label: id, value: "\(count)", link: link)
    }

    // MARK: - Claude

    /// Cost of today and of the month in US dollars, from the Usage and Cost Analytics API.
    /// It needs an Admin API key of an organization in the Claude Console.
    private func claude(_ now: Date) async throws -> [Reading] {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let start = utc.dateInterval(of: .month, for: now)!.start, end = utc.date(byAdding: .day, value: 1, to: utc.startOfDay(for: now))!
        let data = try await get("/v1/organizations/analytics/cost", query: [
            ("starting_at", start.formatted(.iso8601)), ("ending_at", end.formatted(.iso8601)), ("time_bucket_width", "1d"), ("order_by", "time"), ("limit", "40"),
        ])
        return try Self.claude(data, today: utc.startOfDay(for: now))
    }

    static func claude(_ data: Data, today: Date) throws -> [Reading] {
        struct Answer: Decodable {
            struct Row: Decodable {
                struct Cost: Decodable { var amount: String }
                var starting_at: String, cost: Cost
            }
            var data: [Row]
        }
        let days = try JSONDecoder().decode(Answer.self, from: data).data.map { row in
            guard let cents = Double(row.cost.amount), let day = try? Date(row.starting_at, strategy: .iso8601) else { throw ConnectionError.unexpectedAnswer }
            return (day: day, dollars: cents / 100)
        }
        func text(_ value: Double) -> String { value.formatted(.currency(code: "USD")) }
        return [
            Reading(id: "today", label: "today", value: text(days.filter { $0.day == today }.reduce(0) { $0 + $1.dollars })),
            Reading(id: "month", label: "month", value: text(days.reduce(0) { $0 + $1.dollars })),
        ]
    }

    // MARK: - HTTP

    private func get(_ path: String, query: [(String, String)] = []) async throws -> Data { try await send("GET", path, query: query) }

    /// Request with the credentials of the connection; `path` is always below its address.
    public func send(_ method: String, _ path: String, query: [(String, String)] = [], body: Data? = nil) async throws -> Data {
        guard let base = connection.baseURL, path.hasPrefix("/"), var parts = URLComponents(string: base.absoluteString + path), parts.host == base.host() else { throw ConnectionError.badAddress }
        if !query.isEmpty { parts.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) } }
        // URLComponents leaves "+" alone, but servers read it as a space.
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacing("+", with: "%2B")
        guard !secret.isEmpty else { throw ConnectionError.noSecret }
        var request = URLRequest(url: parts.url!, timeoutInterval: 15)
        request.httpMethod = method
        request.httpBody = body
        request.setValue("Glasdeck", forHTTPHeaderField: "User-Agent")
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        switch connection.kind {
        case .homeAssistant: request.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
        case .proxmox: request.setValue("PVEAPIToken=\(secret)", forHTTPHeaderField: "Authorization")
        case .github:
            request.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        case .claude:
            request.setValue(secret, forHTTPHeaderField: "x-api-key")
            request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
            request.setValue("analytics-usage-cost-2026-08-24", forHTTPHeaderField: "anthropic-beta")
        }
        let guardian = SessionGuard(certificate: connection.certificate)
        let session = URLSession(configuration: configuration, delegate: guardian, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        do {
            let (data, response) = try await session.data(for: request)
            guard let status = (response as? HTTPURLResponse)?.statusCode else { throw ConnectionError.unexpectedAnswer }
            switch status {
            case 200..<300: return data
            case 401, 403: throw ConnectionError.refused
            default: throw ConnectionError.status(status)
            }
        } catch let error as URLError {
            if let found = guardian.rejected { throw ConnectionError.certificate(found) }
            throw error
        }
    }
}

/// Keeps credentials at their server and accepts a self-signed certificate only if the user did.
private final class SessionGuard: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let accepted: String?
    private let lock = NSLock()
    private var found: String?
    var rejected: String? { lock.withLock { found } }

    init(certificate: String?) { accepted = certificate }

    /// No redirects: they would send the token elsewhere.
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? { nil }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        guard let trust = challenge.protectionSpace.serverTrust else { return (.performDefaultHandling, nil) }
        if SecTrustEvaluateWithError(trust, nil) { return (.performDefaultHandling, nil) }
        guard let certificate = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first else { return (.cancelAuthenticationChallenge, nil) }
        let hash = SHA256.hash(data: SecCertificateCopyData(certificate) as Data).map { String(format: "%02x", $0) }.joined()
        if hash == accepted { return (.useCredential, URLCredential(trust: trust)) }
        lock.withLock { found = hash }
        return (.cancelAuthenticationChallenge, nil)
    }
}
