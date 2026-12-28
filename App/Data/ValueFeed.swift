import Foundation
import GlasdeckKit
import os

/// Current values and histories for the widgets made with the builder.
@Observable @MainActor
final class ValueFeed {
    enum State: Equatable {
        case loading
        case ready(Value)
        case failed(String)
        case notSetUp
        /// The address waits for the permission of the user.
        case notAllowed
    }

    static let historyLength = 60

    private(set) var histories: [ValueSource: [Double]] = [:]
    /// Values of web addresses; the others are read where they are measured.
    private var loaded: [ValueSource: State] = [:]
    private let system: SystemFeed
    private let connections: ConnectionStore
    @ObservationIgnored private let fetcher = WebFetcher()
    @ObservationIgnored private let approved = ApprovedList(key: "approvedAddresses")
    @ObservationIgnored private var sources: Set<ValueSource> = []
    @ObservationIgnored private var charted: Set<ValueSource> = []
    /// Why an address has no values.
    private var failures: [String: String] = [:]
    /// Last answer of each address, so that another path needs no request.
    @ObservationIgnored private var answers: [String: Data] = [:]
    /// One loop per address and one per chart of another source.
    @ObservationIgnored private var loops: [String: (every: Int, task: Task<Void, Never>)] = [:]
    @ObservationIgnored private var samplers: [ValueSource: Task<Void, Never>] = [:]
    @ObservationIgnored private let log = Logger(subsystem: "de.feltedred.glasdeck", category: "values")

    init(system: SystemFeed, connections: ConnectionStore) {
        self.system = system
        self.connections = connections
        connections.onReset = { [weak self] id in self?.histories = self?.histories.filter { $0.key.connection != id } ?? [:] }
    }

    func state(_ source: ValueSource) -> State {
        switch source.kind {
        case .system:
            guard let number = source.system.read(system.data.sample) else { return system.data.tick < 3 ? .loading : .failed(String(localized: "Not available")) }
            return .ready(Value(number: number, text: "", unit: source.system.unit))
        case .connection:
            guard let connection = connections[source.connection], !source.reading.isEmpty else { return .notSetUp }
            guard connection.isOn else { return .failed(String(localized: "The connection is switched off.")) }
            switch connections.states[connection.id] ?? .loading {
            case .loading: return .loading
            case let .failed(error): return .failed(error.map { describe($0) } ?? String(localized: "No connection. Trying again."))
            case let .ready(readings): return readings.first { $0.id == source.reading }.map { .ready(Value($0)) } ?? .failed(String(localized: "Not available"))
            }
        case .web:
            guard WebFetcher.url(source.address) != nil else { return .notSetUp }
            return loaded[source] ?? failures[source.address].map { .failed($0) } ?? (approved.contains(source.address) ? .loading : .notAllowed)
        }
    }

    // MARK: - Addresses

    /// A profile can come from other people, so an address is only loaded after the user has agreed on this Mac.
    /// That also keeps half-typed addresses from being requested.
    func allow(_ address: String) {
        approved.insert(address)
        need(sources, charted: charted)
    }

    func isAllowed(_ address: String) -> Bool { approved.contains(address) }

    #if DEBUG
    func forbid(_ address: String) { approved.remove(address) }
    #endif

    /// For the choice in the settings.
    func values(at address: String) async throws -> [(path: String, value: Value)] {
        guard let url = WebFetcher.url(address) else { throw ConnectionError.badAddress }
        return JSONValues.all(in: try await fetcher.data(url))
    }

    // MARK: - Loops

    /// - Parameter charted: sources that need a history.
    func need(_ sources: Set<ValueSource>, charted: Set<ValueSource>) {
        self.sources = sources
        self.charted = charted
        histories = histories.filter { charted.contains($0.key) }
        let web = Dictionary(grouping: sources.filter { $0.kind == .web && WebFetcher.url($0.address) != nil && approved.contains($0.address) }, by: \.address)
        loaded = loaded.filter { sources.contains($0.key) && web[$0.key.address] != nil }
        for (address, loop) in loops where web[address]?.map(\.every).min() != loop.every {
            loop.task.cancel()
            loops[address] = nil
        }
        answers = answers.filter { web[$0.key] != nil }
        failures = failures.filter { web[$0.key] != nil }
        for (address, sources) in web {
            if loops[address] == nil {
                let every = sources.map(\.every).min() ?? 60
                loops[address] = (every, load(address, every: every))
            } else if sources.contains(where: { loaded[$0] == nil || charted.contains($0) && histories[$0] == nil }) {
                Task { await read(address, isNew: false) }
            }
        }

        let sampled = charted.filter { $0.kind != .web }
        for (source, task) in samplers where !sampled.contains(source) {
            task.cancel()
            samplers[source] = nil
        }
        for source in sampled where samplers[source] == nil {
            let pause = source.kind == .system ? 1 : connections[source.connection]?.kind.interval ?? 60
            samplers[source] = Task { [weak self] in
                while !Task.isCancelled {
                    if case let .ready(value) = self?.state(source) { self?.record(value, for: source) }
                    // A connection that is still loading is asked again soon.
                    try? await Task.sleep(for: .seconds(self?.histories[source] == nil ? 1 : pause), tolerance: .milliseconds(50))
                }
            }
        }
    }

    private func record(_ value: Value, for source: ValueSource) {
        guard let number = value.number, charted.contains(source) else { return }
        histories[source] = ((histories[source] ?? []) + [number]).suffix(Self.historyLength)
    }

    private func load(_ address: String, every: Int) -> Task<Void, Never> {
        Task { [weak self, fetcher] in
            var count = 0
            while !Task.isCancelled, let url = WebFetcher.url(address) {
                var pause = Double(every)
                do {
                    let data = try await fetcher.data(url)
                    if Task.isCancelled { return }
                    count = 0
                    self?.answers[address] = data
                    self?.failures[address] = nil
                    await self?.read(address, isNew: true)
                } catch {
                    if Task.isCancelled { return }
                    count += 1
                    let retry = Retry(after: error, failures: count, interval: pause)
                    pause = retry.pause
                    self?.log.error("address failed: \(String(describing: error), privacy: .private)")
                    if !(retry.keepsValues && self?.answers[address] != nil) { self?.fail(address, describe(error)) }
                }
                try? await Task.sleep(for: .seconds(pause), tolerance: .seconds(1))
            }
        }
    }

    private func fail(_ address: String, _ message: String) {
        answers[address] = nil
        loaded = loaded.filter { $0.key.address != address }
        failures[address] = message
    }

    /// Takes the values out of the last answer.
    /// - Parameter isNew: the answer has just arrived, so it is another point in the charts.
    private func read(_ address: String, isNew: Bool) async {
        func current() -> [ValueSource] { sources.filter { $0.kind == .web && $0.address == address } }
        guard let data = answers[address] else { return }
        let paths = Set(current().map(\.path)), values = await Self.values(in: data, at: paths)
        // Changed in the meantime: the next answer or change reads it again.
        guard answers[address] == data else { return }
        for source in current() where paths.contains(source.path) {
            guard let value = values[source.path] else { loaded[source] = .failed(String(localized: "The answer has no value at this place.")); continue }
            loaded[source] = .ready(value)
            if isNew || histories[source] == nil { record(value, for: source) }
        }
    }

    @concurrent nonisolated private static func values(in data: Data, at paths: Set<String>) async -> [String: Value] { JSONValues.values(in: data, at: paths) }
}
