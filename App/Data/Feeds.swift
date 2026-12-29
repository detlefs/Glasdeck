import Foundation
import GlasdeckKit
import os

/// Current system values and the last minute.
struct SystemData: Equatable {
    var chip = ""
    var sample = SystemSample()
    var cpu: [Double] = []
    var cores: [[Double]] = []
    var gpu: [Double] = []
    var pressure: [SystemSample.Memory.Pressure] = []
    var received: [Double] = []
    var sent: [Double] = []
    /// Seconds since the start; widgets with a slower rate skip ticks.
    var tick = 0
}

/// Measures only what the widgets need.
@Observable @MainActor
final class SystemFeed {
    static let historyLength = 60

    private(set) var data: SystemData

    @ObservationIgnored private let sampler: SystemSampler
    #if DEBUG
    /// Batteries for the pictures of the self-test.
    @ObservationIgnored var simulatedBatteries: [SystemSample.Battery]?
    #endif

    init() {
        sampler = SystemSampler()
        data = SystemData(chip: sampler.chip)
    }

    @ObservationIgnored private var loop: Task<Void, Never>?

    var topics: SystemTopics = [] {
        didSet {
            guard topics != oldValue else { return }
            loop?.cancel()
            loop = topics.isEmpty ? nil : Task { [weak self] in
                while !Task.isCancelled {
                    await self?.measure()
                    try? await Task.sleep(for: .seconds(1), tolerance: .milliseconds(50))
                }
            }
        }
    }

    private func measure() async {
        let new = await sampler.sample(topics)
        guard !Task.isCancelled else { return }
        func push<T>(_ value: T?, to list: inout [T]) {
            if let value { list = (list + [value]).suffix(Self.historyLength) }
        }
        var next = data
        push(new.cpu, to: &next.cpu)
        push(new.gpu, to: &next.gpu)
        push(new.memory?.pressure, to: &next.pressure)
        push(new.traffic?.received, to: &next.received)
        push(new.traffic?.sent, to: &next.sent)
        if !new.cores.isEmpty {
            if next.cores.count != new.cores.count { next.cores = new.cores.map { _ in [] } }
            for i in new.cores.indices { push(new.cores[i], to: &next.cores[i]) }
        }
        next.sample = new
        #if DEBUG
        if let simulatedBatteries { next.sample.batteries = simulatedBatteries }
        #endif
        next.tick += 1
        data = next
    }
}

/// Weather per place, renewed every 15 minutes while a widget shows it.
@Observable @MainActor
final class WeatherFeed {
    enum State {
        case loading
        case ready(Forecast)
        case failed
    }

    private(set) var states: [City: State] = [:]
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private let log = Logger(subsystem: "de.feltedred.glasdeck", category: "weather")

    var cities: Set<City> = [] {
        didSet {
            guard cities != oldValue else { return }
            loop?.cancel()
            states = states.filter { cities.contains($0.key) }
            loop = cities.isEmpty ? nil : Task { [weak self] in
                while !Task.isCancelled {
                    let complete = await self?.load() ?? true
                    try? await Task.sleep(for: .seconds(complete ? 900 : 60), tolerance: .seconds(10))
                }
            }
        }
    }

    private func load() async -> Bool {
        var complete = true
        for city in cities {
            if states[city] == nil { states[city] = .loading }
            do {
                var forecast = try await OpenMeteo().forecast(for: city)
                if case let .ready(old) = states[city] { forecast.airQuality = old.airQuality }
                states[city] = .ready(forecast)
                // Only an extra: without it the forecast stays complete.
                do { forecast.airQuality = try await OpenMeteo().airQuality(for: city) } catch {
                    guard !Task.isCancelled else { return false }
                    forecast.airQuality = nil
                    log.error("air quality failed: \(error.localizedDescription, privacy: .public)")
                }
                if states[city] != nil { states[city] = .ready(forecast) }
            } catch {
                guard !Task.isCancelled else { return false }
                complete = false
                log.error("forecast failed: \(error.localizedDescription, privacy: .public)")
                // An old forecast is better than none.
                if case .ready = states[city] {} else { states[city] = .failed }
            }
        }
        return complete
    }
}
