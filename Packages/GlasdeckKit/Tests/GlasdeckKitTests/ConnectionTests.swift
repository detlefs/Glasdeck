import Foundation
import Testing
@testable import GlasdeckKit

/// Answers requests without a network and records them.
private final class MockServer: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var answers: [String: (Int, String)] = [:]
    nonisolated(unsafe) static var requests: [URLRequest] = []
    private static let lock = NSLock()

    static var configuration: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockServer.self]
        return configuration
    }

    static func reset(_ new: [String: (Int, String)]) { lock.withLock { answers = new; requests = [] } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let url = request.url!
        let (status, body) = Self.lock.withLock {
            Self.requests.append(request)
            return Self.answers[url.path()] ?? (404, "")
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

@Suite(.serialized) struct ConnectionTests {
    private func client(_ kind: Connection.Kind, _ address: String = "", secret: String = "s3cret") -> ConnectionClient {
        var connection = Connection(kind: kind, name: "Test")
        connection.address = address
        return ConnectionClient(connection, secret: secret, configuration: MockServer.configuration)
    }

    @Test func homeAssistant() async throws {
        MockServer.reset([
            "/api/states/light.desk": (200, #"{"entity_id":"light.desk","state":"on","attributes":{"friendly_name":"Desk"}}"#),
            "/api/states/sensor.soc": (200, #"{"entity_id":"sensor.soc","state":"42","attributes":{"unit_of_measurement":"%"}}"#),
            "/api/services/light/toggle": (200, "[]"),
        ])
        let ha = client(.homeAssistant, "http://ha.local:8123/")
        let readings = try await ha.read(entities: ["sensor.soc", "light.desk", "sensor.gone", "../../evil"])
        #expect(readings == [
            Reading(id: "sensor.soc", label: "sensor.soc", value: "42 %", share: 0.42, number: 42, unit: "%"),
            Reading(id: "light.desk", label: "Desk", value: "on", isOn: true),
            Reading(id: "sensor.gone", label: "sensor.gone", value: "?"),
        ])
        #expect(MockServer.requests.allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == "Bearer s3cret" && $0.url?.host() == "ha.local" })
        try await ha.call("light.toggle", entity: "light.desk")
        #expect(MockServer.requests.last?.httpMethod == "POST")
        await #expect(throws: ConnectionError.unexpectedAnswer) { try await ha.call("light/../../x", entity: "light.desk") }
    }

    @Test func homeAssistantServices() {
        #expect(ConnectionClient.service("", from: "", to: "light.desk") == "homeassistant.toggle")
        #expect(ConnectionClient.service("homeassistant.toggle", from: "light.desk", to: "script.night") == "script.turn_on")
        #expect(ConnectionClient.service("homeassistant.turn_off", from: "light.desk", to: "switch.fan") == "homeassistant.turn_off")
        // Typed by the user, or the entity was only removed.
        #expect(ConnectionClient.service("light.turn_on", from: "light.desk", to: "light.floor") == "light.turn_on")
        #expect(ConnectionClient.service("script.turn_on", from: "script.night", to: "") == "script.turn_on")
        #expect(ConnectionClient.services(for: "lock.door").first == "lock.lock")
        #expect(ConnectionClient.isStartable("scene.movie") && !ConnectionClient.isStartable("light.desk"))
        for entity in ["light.a", "script.a", "scene.a", "button.a", "cover.a", "lock.a", "media_player.a", "vacuum.a", "automation.a"] {
            #expect(ConnectionClient.services(for: entity).allSatisfy(ConnectionClient.isEntity))
        }
    }

    @Test func homeAssistantPartialFailure() async throws {
        MockServer.reset(["/api/states/light.desk": (200, #"{"entity_id":"light.desk","state":"on"}"#), "/api/states/sensor.bad": (500, "")])
        let ha = client(.homeAssistant, "http://ha.local:8123")
        #expect(try await ha.read(entities: ["light.desk", "sensor.bad"]).map(\.value) == ["on", "–"])
        await #expect(throws: ConnectionError.status(500)) { try await ha.read(entities: ["sensor.bad"]) }
        MockServer.reset(["/api/states/light.desk": (401, "")])
        await #expect(throws: ConnectionError.refused) { try await ha.read(entities: ["light.desk", "sensor.gone"]) }
    }

    @Test func gaps() async throws {
        MockServer.reset(["/api/states/light.desk": (200, "<html>"), "/api/states/sensor.soc": (200, #"{"entity_id":"sensor.soc","state":"42"}"#)])
        let new = try await client(.homeAssistant, "http://ha.local").read(entities: ["light.desk", "sensor.soc"])
        #expect(new.map(\.isMissing) == [true, false])
        let old = [Reading(id: "light.desk", label: "Desk", value: "on", isOn: true)]
        var gaps = Gaps()
        #expect((1...3).map { _ in gaps.fill(new, from: old)[0].value } == ["on", "on", "–"])
        #expect(gaps.fill(new, from: old)[0].label == "Desk")
        _ = gaps.fill(old, from: old)
        #expect(gaps.fill(new, from: old)[0].value == "on")
    }

    @Test func measuredValues() {
        let german = Locale(identifier: "de_DE")
        func text(_ state: String, _ unit: String) -> String { ConnectionClient.measured(state, unit: unit, locale: german) }
        #expect(text("21.5", "°C") == "21,5 °C")
        #expect(text("-22.0", "°C") == "-22,0 °C")
        #expect(text("12345.67", "kWh") == "12345,67 kWh")
        #expect(text("42", "%") == "42 %")
        #expect(text("unavailable", "°C") == "unavailable")
    }

    @Test func rateLimit() async {
        MockServer.reset(["/search/issues": (403, #"{"message":"You have exceeded a secondary rate limit."}"#)])
        await #expect(throws: ConnectionError.busy) { try await client(.github).read() }
        MockServer.reset(["/search/issues": (403, #"{"message":"Resource not accessible by personal access token"}"#)])
        await #expect(throws: ConnectionError.refused) { try await client(.github).read() }
    }

    @Test func retry() {
        func retry(_ error: any Error, _ failures: Int) -> Retry { Retry(after: error, failures: failures, interval: 180) }
        let timeout = URLError(.timedOut)
        #expect([1, 2, 3].map { retry(timeout, $0).keepsValues } == [true, true, false])
        #expect([1, 2, 3, 9].map { retry(timeout, $0).pause } == [10, 20, 40, 320])
        #expect(retry(ConnectionError.status(502), 1).keepsValues && !retry(ConnectionError.status(400), 1).keepsValues)
        #expect(!retry(ConnectionError.refused, 1).keepsValues && retry(ConnectionError.refused, 1).pause == 360)
        #expect(Retry(after: ConnectionError.status(404), failures: 9, interval: 86400).pause == 86400)
        #expect(retry(ConnectionError.busy, 1).keepsValues && [1, 2, 9].map { retry(ConnectionError.busy, $0).pause } == [60, 120, 1800])
    }

    @Test func proxmox() async throws {
        MockServer.reset(["/api2/json/cluster/resources": (200, """
        {"data":[{"type":"node","node":"pve2","status":"offline"},{"type":"node","node":"pve1","status":"online","cpu":0.123,"mem":50,"maxmem":100},
        {"type":"qemu","status":"running"},{"type":"qemu","status":"stopped"},{"type":"qemu","status":"stopped","template":1},{"type":"lxc","status":"running"},{"type":"storage","status":"available"}]}
        """)])
        let readings = try await client(.proxmox, "https://pve.lan:8006", secret: "root@pam!deck=uuid").read()
        #expect(readings.map(\.value) == ["12 %", "50 %", "offline", "1/2", "1/1"])
        // A late request of the test before may come first.
        #expect(MockServer.requests.first { $0.url?.host() == "pve.lan" }?.value(forHTTPHeaderField: "Authorization") == "PVEAPIToken=root@pam!deck=uuid")
    }

    @Test func github() async throws {
        MockServer.reset(["/search/issues": (200, #"{"total_count":7,"items":[]}"#)])
        let readings = try await client(.github).read()
        #expect(readings.map(\.value) == ["7", "7", "7"])
        #expect(readings.map { $0.link?.path() } == ["/pulls", "/pulls", "/issues"])
        #expect(readings[0].link?.query(percentEncoded: false) == "q=is:open is:pr review-requested:@me")
        #expect(MockServer.requests.count == 3 && MockServer.requests.allSatisfy { $0.url?.host() == "api.github.com" })
    }

    @Test func githubChoice() async throws {
        #expect(GitHubEntry.chosen([]) == GitHubEntry.standard && GitHubEntry.chosen(["future"]) == GitHubEntry.standard)
        MockServer.reset(["/search/issues": (200, #"{"total_count":2,"items":[]}"#)])
        let readings = try await client(.github).read(entities: ["ownIssues", "others", "failing"])
        #expect(readings.map(\.id) == ["failing", "others", "ownIssues"])
        #expect(readings.map { $0.link?.path() } == ["/pulls", "/pulls", "/issues"])
        #expect(readings[1].link?.query(percentEncoded: false) == "q=is:open is:pr user:@me -author:@me")
        #expect(MockServer.requests.count == 3)
    }

    @Test func contributions() async throws {
        let answer = """
        {"data":{"viewer":{"login":"me","contributionsCollection":{"contributionCalendar":{"totalContributions":5,"weeks":[
        {"contributionDays":[{"date":"2026-12-26","contributionCount":0,"contributionLevel":"NONE"}]},
        {"contributionDays":[{"date":"2026-12-27","contributionCount":1,"contributionLevel":"FIRST_QUARTILE"},{"date":"2026-12-28","contributionCount":4,"contributionLevel":"FOURTH_QUARTILE"}]}]}}}}}
        """
        MockServer.reset(["/graphql": (200, answer), "/search/issues": (200, #"{"total_count":2}"#)])
        let alone = try await client(.github).read(entities: [Contribution.reading])
        #expect(MockServer.requests.map(\.httpMethod) == ["POST"])
        #expect(alone[0].value == "5" && alone[0].link?.absoluteString == "https://github.com/me" && alone[0].days.map(\.level) == [0, 1, 4])
        #expect(try await client(.github).read(entities: ["pulls", Contribution.reading]).map(\.id) == ["pulls", Contribution.reading])
        // 26 December 2026 is a Saturday.
        #expect(Contribution.weeks(alone[0].days, firstWeekday: 1).map { $0.map { $0?.count } } == [[nil, nil, nil, nil, nil, nil, 0], [1, 4, nil, nil, nil, nil, nil]])
        #expect(Contribution.weeks(alone[0].days, firstWeekday: 2).map { $0.map { $0?.count } } == [[nil, nil, nil, nil, nil, 0, 1], [4, nil, nil, nil, nil, nil, nil]])
        // GraphQL reports errors with status 200; they must not hide the other entries.
        MockServer.reset(["/graphql": (200, #"{"data":null,"errors":[{"type":"FORBIDDEN"}]}"#), "/search/issues": (200, #"{"total_count":2}"#)])
        #expect(try await client(.github).read(entities: ["pulls", Contribution.reading]).map(\.isMissing) == [false, true])
        await #expect(throws: ConnectionError.unexpectedAnswer) { try await client(.github).read(entities: [Contribution.reading]) }
        MockServer.reset(["/graphql": (200, #"{"errors":[{"type":"RATE_LIMITED"}]}"#)])
        await #expect(throws: ConnectionError.busy) { try await client(.github).read(entities: [Contribution.reading]) }
    }

    @Test func claude() async throws {
        MockServer.reset(["/v1/organizations/analytics/cost": (200, """
        {"data":[{"starting_at":"2026-09-02T00:00:00Z","cost":{"amount":"150.000000"}},{"starting_at":"2026-09-01T00:00:00Z","cost":{"amount":"1000.000000"}}],"has_more":false}
        """)])
        let readings = try await client(.claude).read(now: Date("2026-09-02T10:00:00Z", strategy: .iso8601))
        #expect(readings.map(\.value) == [1.5, 11.5].map { $0.formatted(.currency(code: "USD")) })
        let url = try #require(MockServer.requests[0].url?.absoluteString)
        #expect(url.contains("starting_at=2026-09-01T00:00:00Z") && url.contains("ending_at=2026-09-03T00:00:00Z"))
        #expect(MockServer.requests[0].value(forHTTPHeaderField: "x-api-key") == "s3cret")
    }

    @Test func errors() async {
        MockServer.reset(["/api2/json/cluster/resources": (401, "")])
        await #expect(throws: ConnectionError.refused) { try await client(.proxmox, "https://pve.lan").read() }
        await #expect(throws: ConnectionError.noSecret) { try await client(.proxmox, "https://pve.lan", secret: "").read() }
        for address in ["", "pve.lan", "ftp://pve.lan", "https://user:pw@pve.lan", "file:///etc/passwd"] {
            await #expect(throws: ConnectionError.badAddress) { try await client(.proxmox, address).read() }
        }
        await #expect(throws: ConnectionError.badAddress) { try await client(.homeAssistant, "https://ha.lan").send("GET", "@evil.example/") }
    }

    @Test func weather() async throws {
        let forecast = try OpenMeteo.parse(Data(#"{"current":{"time":1,"temperature_2m":3.4,"weather_code":61,"wind_speed_10m":12,"is_day":0},"hourly":{"time":[0,3600],"temperature_2m":[3.4,null],"precipitation_probability":[50,null]}}"#.utf8))
        #expect(forecast.hours == [.init(time: Date(timeIntervalSince1970: 0), temperature: 3.4, rain: 0.5)] && !forecast.isDay)
        // Everything beyond the current values and the hours may be missing.
        #expect(forecast.days.isEmpty && forecast.day(at: .now) == nil && forecast.feelsLike == nil && forecast.humidity == nil)
        #expect(try OpenMeteo.parseAirQuality(Data(#"{"current":{"european_aqi":24}}"#.utf8)) == 24)
        #expect(try OpenMeteo.parseAirQuality(Data(#"{"current":{"european_aqi":null}}"#.utf8)) == nil)
    }

    @Test func timesOfDay() throws {
        // Two days from midnight in Tokyo on, 1970-01-02 there.
        let midnight = 54000.0, times = (0..<48).map { midnight + Double($0) * 3600 }
        let forecast = try OpenMeteo.parse(JSONSerialization.data(withJSONObject: [
            "timezone": "Asia/Tokyo", "current": ["temperature_2m": 5, "weather_code": 0, "wind_speed_10m": 1, "is_day": 1],
            "hourly": ["time": times, "temperature_2m": times.map { _ in 5 }],
            "daily": ["time": [midnight, midnight + 86400], "temperature_2m_min": [1, 2], "temperature_2m_max": [8, 9], "uv_index_max": [NSNull(), 3]],
        ] as [String: Any]))
        func at(_ hour: Double) -> Date { Date(timeIntervalSince1970: midnight + hour * 3600) }
        #expect(forecast.timesOfDay(after: at(16.5)).map { ($0.time.timeIntervalSince1970 - midnight) / 3600 } == [17, 19, 21, 33, 35, 37, 39, 41, 43, 45])
        #expect(forecast.hours[0].rain == nil && forecast.day(at: at(23))?.high == 8 && forecast.day(at: at(25))?.uv == 3 && forecast.day(at: at(50)) == nil)
    }
}
