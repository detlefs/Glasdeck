import Foundation

public struct Forecast: Equatable, Sendable {
    public struct Hour: Equatable, Sendable {
        public var time: Date
        public var temperature: Double
        /// 0...1
        public var rain: Double
    }

    public var temperature: Double
    /// km/h
    public var wind: Double
    /// WMO weather code.
    public var code: Int
    public var isDay: Bool
    /// From the current hour on.
    public var hours: [Hour]
}

/// Weather and places from https://open-meteo.com (data CC BY 4.0, free for non-commercial use, no key).
public struct OpenMeteo: Sendable {
    let session: URLSession

    public init(session: URLSession = .shared) { self.session = session }

    public func forecast(for city: City) async throws -> Forecast {
        // Two decimals are about one kilometre; the exact place is nobody's business.
        let place = [city.latitude, city.longitude].map { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), $0) }
        let data = try await get("https://api.open-meteo.com/v1/forecast", [
            "latitude": place[0], "longitude": place[1], "current": "temperature_2m,weather_code,wind_speed_10m,is_day",
            "hourly": "temperature_2m,precipitation_probability", "forecast_hours": "24", "timeformat": "unixtime",
        ])
        return try Self.parse(data)
    }

    public func search(_ name: String, language: String) async throws -> [City] {
        struct Answer: Decodable {
            struct Place: Decodable {
                var name: String, latitude: Double, longitude: Double, admin1: String?, country_code: String?
            }
            var results: [Place]?
        }
        let data = try await get("https://geocoding-api.open-meteo.com/v1/search", ["name": name, "count": "8", "language": language])
        return try (JSONDecoder().decode(Answer.self, from: data).results ?? []).map { place in
            City(name: [place.name, place.admin1, place.country_code].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: ", "), latitude: place.latitude, longitude: place.longitude)
        }
    }

    static func parse(_ data: Data) throws -> Forecast {
        struct Answer: Decodable {
            struct Current: Decodable { var temperature_2m: Double, weather_code: Int, wind_speed_10m: Double, is_day: Int }
            struct Hourly: Decodable { var time: [Double], temperature_2m: [Double?], precipitation_probability: [Double?] }
            var current: Current, hourly: Hourly
        }
        let answer = try JSONDecoder().decode(Answer.self, from: data)
        let hours = zip(answer.hourly.time, zip(answer.hourly.temperature_2m, answer.hourly.precipitation_probability)).compactMap { time, values in
            values.0.map { Forecast.Hour(time: Date(timeIntervalSince1970: time), temperature: $0, rain: (values.1 ?? 0) / 100) }
        }
        guard !hours.isEmpty else { throw URLError(.cannotParseResponse) }
        return Forecast(temperature: answer.current.temperature_2m, wind: answer.current.wind_speed_10m, code: answer.current.weather_code, isDay: answer.current.is_day == 1, hours: hours)
    }

    private func get(_ url: String, _ query: [String: String]) async throws -> Data {
        var components = URLComponents(string: url)!
        components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        let (data, response) = try await session.data(from: components.url!)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }
}
