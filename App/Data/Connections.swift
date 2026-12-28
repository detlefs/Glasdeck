import Foundation
import GlasdeckKit
import os
import Security

/// Passwords and tokens in the login keychain, one per connection.
enum Keychain {
    private static func query(_ id: UUID) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "de.feltedred.glasdeck", kSecAttrAccount: id.uuidString]
    }

    static func read(_ id: UUID) throws -> String? {
        var query = query(id), result: CFTypeRef?
        query[kSecReturnData] = true
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
        return String(decoding: data, as: UTF8.self)
    }

    static func write(_ secret: String, for id: UUID, name: String) throws {
        let values = [kSecValueData: Data(secret.utf8), kSecAttrLabel: "Glasdeck: \(name)"] as [CFString: Any]
        var status = SecItemUpdate(query(id) as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound { status = SecItemAdd(query(id).merging(values) { $1 } as CFDictionary, nil) }
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }

    static func delete(_ id: UUID) throws {
        let status = SecItemDelete(query(id) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
}

/// The connections of this computer and the values the widgets show from them.
@Observable @MainActor
final class ConnectionStore {
    enum State: Equatable {
        case loading
        case ready([Reading])
        case failed(ConnectionError?)
    }

    private(set) var list: [Connection] = []
    private(set) var states: [UUID: State] = [:]
    /// Values so far belong to another server or account.
    @ObservationIgnored var onReset: (UUID) -> Void = { _ in }
    /// Message when the file could not be read or written.
    private(set) var failure: String?

    @ObservationIgnored private let file: URL
    @ObservationIgnored private var loops: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var secrets: [UUID: String] = [:]
    @ObservationIgnored private let log = Logger(subsystem: "de.feltedred.glasdeck", category: "connections")

    private struct File: Codable {
        var version = 1
        var connections: [Connection]
    }

    init(folder: URL) {
        file = folder.appending(path: "connections.json")
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do { list = try JSONDecoder().decode(File.self, from: Data(contentsOf: file)).connections } catch {
            log.error("load failed: \(error.localizedDescription, privacy: .public)")
            failure = error.localizedDescription
        }
    }

    subscript(id: UUID?) -> Connection? { list.first { $0.id == id } }

    /// Adds or changes a connection. The secret is only touched if there is a new one.
    func save(_ connection: Connection, secret: String?) throws {
        // Values of another server or account must not stay visible.
        if secret?.isEmpty == false || self[connection.id]?.address != connection.address { states[connection.id] = nil; onReset(connection.id) }
        if let secret, !secret.isEmpty {
            try Keychain.write(secret, for: connection.id, name: connection.name)
            secrets[connection.id] = secret
        }
        if let i = list.firstIndex(where: { $0.id == connection.id }) { list[i] = connection } else { list.append(connection) }
        try write()
        restart(connection.id)
    }

    func delete(_ id: UUID) throws {
        try Keychain.delete(id)
        secrets[id] = nil
        list.removeAll { $0.id == id }
        onReset(id)
        try write()
        restart(id)
    }

    private func write() throws {
        // A file that could not be read is not replaced.
        guard failure == nil else { throw CocoaError(.fileReadCorruptFile) }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(File(connections: list)).write(to: file, options: .atomic)
    }

    func client(_ connection: Connection, secret: String? = nil) throws -> ConnectionClient {
        if let secret, !secret.isEmpty { return ConnectionClient(connection, secret: secret) }
        if secrets[connection.id] == nil { secrets[connection.id] = try Keychain.read(connection.id) }
        return ConnectionClient(connection, secret: secrets[connection.id] ?? "")
    }

    // MARK: - Values

    /// Connections the widgets need, with the entities to read.
    var needed: [UUID: Set<String>] = [:] {
        didSet {
            for id in Set(needed.keys).union(oldValue.keys) where needed[id] != oldValue[id] { restart(id) }
        }
    }

    func refresh(_ id: UUID) { restart(id) }

    #if DEBUG
    /// Values for the self-test in place of an answer from the server.
    func simulate(_ readings: [Reading], for connection: Connection) {
        list.append(connection)
        states[connection.id] = .ready(readings)
    }
    #endif

    private func restart(_ id: UUID) {
        loops.removeValue(forKey: id)?.cancel()
        guard let connection = self[id], connection.isOn, let entities = needed[id] else { states[id] = nil; return }
        // Home Assistant without a chosen entity has nothing to load.
        if connection.kind == .homeAssistant, entities.isEmpty { states[id] = .ready([]); return }
        if states[id] == nil { states[id] = .loading }
        loops[id] = Task { [weak self] in
            // GitHub allows 30 searches a minute; several clicks in the settings become one request.
            if connection.kind == .github { try? await Task.sleep(for: .seconds(2)) }
            var failures = 0, gaps = Gaps(), client: ConnectionClient?
            while !Task.isCancelled {
                var pause = connection.kind.interval
                do {
                    if client == nil { client = try self?.client(connection) }
                    guard let current = client else { return }
                    var readings = try await current.read(entities: entities.sorted())
                    if Task.isCancelled { return }
                    if case let .ready(old) = self?.states[id] { readings = gaps.fill(readings, from: old) }
                    if self?.states[id] != .ready(readings) { self?.states[id] = .ready(readings) }
                    failures = 0
                } catch {
                    if Task.isCancelled { return }
                    failures += 1
                    client = nil
                    let retry = Retry(after: error, failures: failures, interval: pause)
                    pause = retry.pause
                    self?.log.error("\(connection.kind.rawValue, privacy: .public) failed: \(String(describing: error), privacy: .private)")
                    if case .ready = self?.states[id], retry.keepsValues {} else { self?.states[id] = .failed(error as? ConnectionError) }
                }
                try? await Task.sleep(for: .seconds(pause), tolerance: .seconds(1))
            }
        }
    }
}

extension Connection.Kind {
    var name: String {
        switch self {
        case .homeAssistant: "Home Assistant"
        case .proxmox: "Proxmox"
        case .github: "GitHub"
        case .claude: "Claude"
        }
    }

    /// Seconds between two requests.
    var interval: Double {
        switch self {
        case .homeAssistant: 5
        case .proxmox: 10
        case .github: 180
        case .claude: 1800
        }
    }

    var needsAddress: Bool { self == .homeAssistant || self == .proxmox }
}

extension Widget.Kind {
    var connection: Connection.Kind? {
        switch self {
        case .homeAssistant: .homeAssistant
        case .proxmox: .proxmox
        case .github, .githubCalendar: .github
        case .claude: .claude
        default: nil
        }
    }
}

/// Text for the user.
func describe(_ error: any Error) -> String {
    switch error as? ConnectionError {
    case .badAddress: String(localized: "The address is not valid. It starts with https:// or http://.")
    case .noSecret: String(localized: "The token is missing.")
    case .refused: String(localized: "The server refuses the token.")
    case .busy: String(localized: "Too many requests. The server asks for a pause.")
    case let .status(code): String(localized: "The server answers with error \(code).")
    case .certificate: String(localized: "The certificate of the server is not trusted.")
    case .unexpectedAnswer: String(localized: "The answer of the server was not understood.")
    case nil: error.localizedDescription
    }
}
