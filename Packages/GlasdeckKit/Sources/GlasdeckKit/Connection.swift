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
    /// The value without unit and notation, for the widget builder.
    public var number: Double?
    public var unit = ""
    /// 0...1, for a bar.
    public var share: Double?
    /// State of something that can be switched; nil if it cannot.
    public var isOn: Bool?
    /// Web page with the details.
    public var link: URL?
    /// The server reported an error for this one only.
    public var isMissing = false
    /// Only in the contribution calendar.
    public var days: [Contribution] = []

    public init(id: String, label: String, value: String, share: Double? = nil, isOn: Bool? = nil, link: URL? = nil, number: Double? = nil, unit: String = "") {
        self.id = id
        self.label = label
        self.value = value
        self.share = share
        self.isOn = isOn
        self.link = link
        self.number = number
        self.unit = unit
    }
}

/// A line of the GitHub widget, in the order of the widget.
public enum GitHubEntry: String, Sendable, CaseIterable, Identifiable {
    case reviews, pulls, failing, changes, approved, others, issues, ownIssues
    public var id: Self { self }

    /// Shown when nothing is chosen.
    public static let standard: [Self] = [.reviews, .pulls, .issues]

    /// The entries for the names stored in a profile; unknown names are left out.
    public static func chosen(_ names: [String]) -> [Self] {
        let found = allCases.filter { names.contains($0.rawValue) }
        return found.isEmpty ? standard : found
    }

    var query: String {
        switch self {
        case .reviews: "is:open is:pr review-requested:@me"
        case .pulls: "is:open is:pr author:@me"
        case .failing: "is:open is:pr author:@me status:failure"
        case .changes: "is:open is:pr author:@me review:changes_requested"
        case .approved: "is:open is:pr author:@me review:approved"
        case .others: "is:open is:pr user:@me -author:@me"
        case .issues: "is:open is:issue assignee:@me"
        case .ownIssues: "is:open is:issue user:@me"
        }
    }

    /// Page on the website that runs the same search.
    var page: String { self == .issues || self == .ownIssues ? "issues" : "pulls" }
}

public enum ConnectionError: Error, Equatable {
    case badAddress
    case noSecret
    /// HTTP 401 or 403.
    case refused
    /// Too many requests.
    case busy
    case status(Int)
    /// The certificate is not trusted; this is its SHA-256.
    case certificate(String)
    case unexpectedAnswer
    /// A public name leads into the home network.
    case localAddress
    /// The user has not let Glasdeck read the token in the keychain.
    case keychainRefused
}

/// Fills in the last values of single readings during a short outage.
public struct Gaps: Sendable {
    /// Failures in a row by reading.
    private var failures: [String: Int] = [:]

    public init() {}

    public mutating func fill(_ new: [Reading], from old: [Reading]) -> [Reading] {
        new.map { reading in
            guard reading.isMissing else { failures[reading.id] = nil; return reading }
            failures[reading.id, default: 0] += 1
            guard let last = old.first(where: { $0.id == reading.id }) else { return reading }
            if failures[reading.id, default: 0] < Retry.visibleAfter { return last }
            var reading = reading
            reading.label = last.label
            return reading
        }
    }
}

/// What to do after a failed request.
public struct Retry: Equatable, Sendable {
    /// Failures in a row until the user sees them.
    static let visibleAfter = 3

    /// Seconds until the next attempt.
    public let pause: Double
    /// The last values stay visible during a short outage.
    public let keepsValues: Bool

    /// - Parameters:
    ///   - failures: failed attempts in a row, including this one.
    ///   - interval: usual seconds between two requests.
    public init(after error: any Error, failures: Int, interval: Double) {
        let isBusy = error as? ConnectionError == .busy
        let isOutage = if case let .status(code)? = error as? ConnectionError { code >= 500 } else { error is URLError }
        keepsValues = (isBusy || isOutage) && failures < Self.visibleAfter
        // A limit usually ends after a minute. Other errors slow down at once, so that a wrong token does not lead to a lockout.
        let seconds = isBusy || isOutage ? (isBusy ? 60 : min(interval, 10)) * pow(2, Double(min(failures - 1, 5))) : interval * pow(2, Double(min(failures, 5)))
        pause = min(seconds, max(interval, 1800))
    }
}

/// Keeps its network connection open between requests. After an error, use a new client.
public struct ConnectionClient: Sendable {
    let connection: Connection
    let secret: String
    private let http: HTTP

    private final class HTTP: Sendable {
        let guardian: SessionGuard
        let session: URLSession

        init(_ configuration: URLSessionConfiguration, certificate: String?) {
            guardian = SessionGuard(certificate: certificate)
            session = URLSession(configuration: configuration, delegate: guardian, delegateQueue: nil)
        }

        deinit { session.finishTasksAndInvalidate() }
    }

    public init(_ connection: Connection, secret: String, configuration: URLSessionConfiguration = .ephemeral) {
        self.connection = connection
        self.secret = secret
        http = HTTP(configuration, certificate: connection.certificate)
    }

    /// - Parameter entities: what to read from Home Assistant, or names of `GitHubEntry` and `Contribution.reading`.
    public func read(entities: [String] = [], now: Date = .now) async throws -> [Reading] {
        switch connection.kind {
        case .homeAssistant:
            if entities.isEmpty { _ = try await get("/api/"); return [] }
            // An error the server reports for one entity does not hide the others.
            let results = try await withThrowingTaskGroup(of: (Int, Reading, ConnectionError?).self) { group in
                for (i, entity) in entities.enumerated() where Self.isEntity(entity) {
                    group.addTask {
                        do { return (i, try Self.entity(try await get("/api/states/\(entity)")), nil) } catch ConnectionError.status(404) {
                            return (i, Reading(id: entity, label: entity, value: "?"), nil)
                        } catch let error as ConnectionError {
                            switch error {
                            case .status, .unexpectedAnswer:
                                var reading = Reading(id: entity, label: entity, value: "–")
                                reading.isMissing = true
                                return (i, reading, error)
                            default: throw error
                            }
                        }
                    }
                }
                return try await group.reduce(into: []) { $0.append($1) }.sorted { $0.0 < $1.0 }
            }
            if let error = results.first?.2, results.allSatisfy({ $0.2 != nil }) { throw error }
            return results.map(\.1)
        case .proxmox: return try Self.proxmox(try await get("/api2/json/cluster/resources"))
        case .github:
            let entries = entities == [Contribution.reading] ? [] : GitHubEntry.chosen(entities)
            var readings = try await withThrowingTaskGroup(of: (Int, Reading).self) { group in
                for (i, entry) in entries.enumerated() { group.addTask { (i, try await search(entry)) } }
                return try await group.reduce(into: []) { $0.append($1) }.sorted { $0.0 < $1.0 }.map(\.1)
            }
            if entities.contains(Contribution.reading) { readings.append(try await contributions(alone: entries.isEmpty)) }
            return readings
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

    /// Services that need no further data, the usual one first.
    public static func services(for entity: String) -> [String] {
        let domain = String(entity.prefix { $0 != "." })
        return switch domain {
        case "script": ["script.turn_on", "script.turn_off"]
        case "scene": ["scene.turn_on"]
        case "button", "input_button": ["\(domain).press"]
        case "automation": ["homeassistant.toggle", "homeassistant.turn_on", "homeassistant.turn_off", "automation.trigger"]
        case "cover": ["cover.toggle", "cover.open_cover", "cover.close_cover", "cover.stop_cover"]
        // Never unlocks unless the user chooses it.
        case "lock": ["lock.lock", "lock.unlock"]
        case "media_player": ["media_player.media_play_pause", "media_player.media_next_track", "media_player.media_previous_track", "media_player.volume_up", "media_player.volume_down", "homeassistant.turn_on", "homeassistant.turn_off"]
        case "vacuum": ["vacuum.start", "vacuum.pause", "vacuum.return_to_base"]
        default: ["homeassistant.toggle", "homeassistant.turn_on", "homeassistant.turn_off"]
        }
    }

    /// The service after another entity was chosen. One the user has typed stays.
    public static func service(_ current: String, from old: String, to new: String) -> String {
        guard !new.isEmpty else { return current }
        let fitting = services(for: new)
        return !fitting.contains(current) && (current.isEmpty || services(for: old).contains(current)) ? fitting[0] : current
    }

    /// Something that has no state to switch, but can be started.
    public static func isStartable(_ entity: String) -> Bool { ["script", "scene", "button", "input_button"].contains(entity.prefix { $0 != "." }) }

    /// Calls a service such as `light.toggle`.
    public func call(_ service: String, entity: String) async throws {
        guard Self.isEntity(service), entity.isEmpty || Self.isEntity(entity) else { throw ConnectionError.unexpectedAnswer }
        let body = try JSONSerialization.data(withJSONObject: entity.isEmpty ? [:] : ["entity_id": entity])
        _ = try await send("POST", "/api/services/" + service.replacing(".", with: "/"), body: body)
    }

    static func entity(_ data: Data) throws -> Reading {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], let reading = entity(object) else { throw ConnectionError.unexpectedAnswer }
        return reading
    }

    private static let switchable: Set = ["light", "switch", "input_boolean", "fan", "automation", "humidifier", "siren"]

    private static func entity(_ object: [String: Any]) -> Reading? {
        guard let id = object["entity_id"] as? String, let state = object["state"] as? String else { return nil }
        let attributes = object["attributes"] as? [String: Any] ?? [:], unit = attributes["unit_of_measurement"] as? String
        let canSwitch = switchable.contains(String(id.prefix { $0 != "." })) && ["on", "off"].contains(state)
        let share = unit == "%" ? Double(state).map { min(max($0 / 100, 0), 1) } : nil
        return Reading(id: id, label: attributes["friendly_name"] as? String ?? id, value: unit.map { measured(state, unit: $0) } ?? state, share: share, isOn: canSwitch ? state == "on" : nil, number: JSONValues.finite(state), unit: unit ?? "")
    }

    /// Number in the notation of the user, with the decimals Home Assistant sends. Words such as "unavailable" have no unit.
    static func measured(_ state: String, unit: String, locale: Locale = .current) -> String {
        guard let number = Double(state), number.isFinite else { return state }
        let decimals = state.wholeMatch(of: /-?\d+\.(\d+)/)?.1.count ?? 0
        guard decimals > 0 else { return "\(state) \(unit)" }
        return number.formatted(.number.precision(.fractionLength(decimals)).grouping(.never).locale(locale)) + " " + unit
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
            // The numbers come from outside, and Int stops the app when one does not fit.
            func percent(_ id: String, _ label: String, _ share: Double) {
                guard share.isFinite else { return }
                let share = min(max(share, 0), 1)
                readings.append(Reading(id: "\(id)-\(name)", label: "\(name) \(label)", value: "\(Int((share * 100).rounded())) %", share: share, number: share * 100, unit: "%"))
            }
            if let cpu = node.cpu { percent("cpu", "CPU", cpu) }
            if let used = node.mem, let all = node.maxmem, all > 0 { percent("ram", "RAM", used / all) }
        }
        for (type, label) in [("qemu", "VM"), ("lxc", "LXC")] {
            let guests = all.filter { $0.type == type && $0.template != 1 }
            let running = guests.count { $0.status == "running" }
            if !guests.isEmpty { readings.append(Reading(id: type, label: label, value: "\(running)/\(guests.count)", number: Double(running))) }
        }
        return readings
    }

    // MARK: - GitHub

    /// Number of hits; the link opens the same search on the website.
    private func search(_ entry: GitHubEntry) async throws -> Reading {
        struct Answer: Decodable { var total_count: Int }
        let count = try JSONDecoder().decode(Answer.self, from: try await get("/search/issues", query: [("q", entry.query), ("per_page", "1")])).total_count
        let link = URL(string: "https://github.com/\(entry.page)")?.appending(queryItems: [URLQueryItem(name: "q", value: entry.query)])
        return Reading(id: entry.rawValue, label: entry.rawValue, value: "\(count)", link: link, number: Double(count))
    }

    /// - Parameter alone: without other readings, an error is one of the whole connection.
    private func contributions(alone: Bool) async throws -> Reading {
        do {
            return try Contribution.parse(try await send("POST", "/graphql", body: JSONEncoder().encode(["query": Contribution.query])))
        } catch let error as ConnectionError where !alone {
            switch error {
            case .status, .unexpectedAnswer:
                var reading = Reading(id: Contribution.reading, label: Contribution.reading, value: "–")
                reading.isMissing = true
                return reading
            default: throw error
            }
        }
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
        func reading(_ id: String, _ value: Double) -> Reading { Reading(id: id, label: id, value: value.formatted(.currency(code: "USD")), number: value, unit: "$") }
        return [reading("today", days.filter { $0.day == today }.reduce(0) { $0 + $1.dollars }), reading("month", days.reduce(0) { $0 + $1.dollars })]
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
        var request = URLRequest(url: parts.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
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
        do {
            let (data, response) = try await http.session.data(for: request)
            guard let response = response as? HTTPURLResponse else { throw ConnectionError.unexpectedAnswer }
            switch response.statusCode {
            case 200..<300: return data
            case 429: throw ConnectionError.busy
            case 403 where connection.kind == .github && Self.isRateLimit(response, data): throw ConnectionError.busy
            case 401, 403: throw ConnectionError.refused
            case let status: throw ConnectionError.status(status)
            }
        } catch let error as URLError {
            if let found = http.guardian.rejected { throw ConnectionError.certificate(found) }
            throw error
        }
    }

    /// GitHub answers 403 for a wrong token as well as for too many requests.
    private static func isRateLimit(_ response: HTTPURLResponse, _ data: Data) -> Bool {
        response.value(forHTTPHeaderField: "x-ratelimit-remaining") == "0" || response.value(forHTTPHeaderField: "retry-after") != nil
            || String(decoding: data, as: UTF8.self).localizedCaseInsensitiveContains("rate limit")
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
