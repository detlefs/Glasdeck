import Foundation

public struct Forecast: Equatable, Sendable {
    public struct Hour: Equatable, Sendable {
        public var time: Date
        public var temperature: Double
        /// 0...1
        public var rain: Double?
        /// WMO weather code.
        public var code: Int?
        public var isDay = true
    }

    public struct Day: Equatable, Sendable {
        public var start: Date
        public var low: Double
        public var high: Double
        public var uv: Double?
    }

    public var temperature: Double
    public var feelsLike: Double?
    /// 0...1
    public var humidity: Double?
    /// km/h
    public var wind: Double
    /// WMO weather code.
    public var code: Int
    public var isDay: Bool
    /// From the current hour on.
    public var hours: [Hour]
    public var days: [Day]
    /// Of the place, not of this Mac.
    public var timeZone: TimeZone
    /// European air quality index: 0 is clean, more than 100 extremely poor. Comes from a service of its own.
    public var airQuality: Double?

    /// The day at the place; none if the forecast is too old to know it.
    public func day(at now: Date) -> Day? {
        days.last { $0.start <= now }.flatMap { now < $0.start.addingTimeInterval(25 * 3600) ? $0 : nil }
    }

    /// 9, 11, 13 … 21 o'clock at the place, from now on and into the next day.
    public func timesOfDay(after now: Date) -> [Hour] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return hours.filter { hour in
            let clock = calendar.component(.hour, from: hour.time)
            return hour.time > now && clock % 2 == 1 && (9...21).contains(clock)
        }
    }
}

/// Weather and places from https://open-meteo.com (data CC BY 4.0, free for non-commercial use, no key).
public struct OpenMeteo: Sendable {
    let session: URLSession

    public init(session: URLSession = .shared) { self.session = session }

    public func forecast(for city: City) async throws -> Forecast {
        let data = try await get("https://api.open-meteo.com/v1/forecast", place(city).merging([
            "current": "temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,is_day",
            "hourly": "temperature_2m,precipitation_probability,weather_code,is_day", "forecast_hours": "48",
            "daily": "temperature_2m_min,temperature_2m_max,uv_index_max", "forecast_days": "2", "timezone": "auto", "timeformat": "unixtime",
        ]) { $1 })
        return try Self.parse(data)
    }

    /// European air quality index, nil where there is none.
    public func airQuality(for city: City) async throws -> Double? {
        try Self.parseAirQuality(await get("https://air-quality-api.open-meteo.com/v1/air-quality", place(city).merging(["current": "european_aqi"]) { $1 }))
    }

    /// Two decimals are about one kilometre; the exact place is nobody's business.
    private func place(_ city: City) -> [String: String] {
        ["latitude": city.latitude, "longitude": city.longitude].mapValues { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), $0) }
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
            struct Current: Decodable { var temperature_2m: Double, apparent_temperature: Double?, relative_humidity_2m: Double?, weather_code: Int, wind_speed_10m: Double, is_day: Int }
            struct Hourly: Decodable { var time: [Double], temperature_2m: [Double?], precipitation_probability: [Double?]?, weather_code: [Int?]?, is_day: [Int?]? }
            struct Daily: Decodable { var time: [Double], temperature_2m_min: [Double?], temperature_2m_max: [Double?], uv_index_max: [Double?]? }
            var current: Current, hourly: Hourly, daily: Daily?, timezone: String?
        }
        let answer = try JSONDecoder().decode(Answer.self, from: data)
        func value<T>(_ list: [T?]?, _ i: Int) -> T? { list.flatMap { $0.indices.contains(i) ? $0[i] : nil } }
        let hourly = answer.hourly, current = answer.current
        let hours = hourly.time.enumerated().compactMap { i, time in
            value(hourly.temperature_2m, i).map {
                Forecast.Hour(time: Date(timeIntervalSince1970: time), temperature: $0, rain: value(hourly.precipitation_probability, i).map { $0 / 100 }, code: value(hourly.weather_code, i), isDay: value(hourly.is_day, i) != 0)
            }
        }
        let days = answer.daily.map { daily in
            daily.time.enumerated().compactMap { i, time -> Forecast.Day? in
                guard let low = value(daily.temperature_2m_min, i), let high = value(daily.temperature_2m_max, i) else { return nil }
                return Forecast.Day(start: Date(timeIntervalSince1970: time), low: low, high: high, uv: value(daily.uv_index_max, i))
            }
        }
        guard !hours.isEmpty else { throw URLError(.cannotParseResponse) }
        return Forecast(temperature: current.temperature_2m, feelsLike: current.apparent_temperature, humidity: current.relative_humidity_2m.map { $0 / 100 }, wind: current.wind_speed_10m, code: current.weather_code, isDay: current.is_day == 1,
                        hours: hours, days: days ?? [], timeZone: answer.timezone.flatMap(TimeZone.init(identifier:)) ?? .current)
    }

    static func parseAirQuality(_ data: Data) throws -> Double? {
        struct Answer: Decodable {
            struct Current: Decodable { var european_aqi: Double? }
            var current: Current
        }
        return try JSONDecoder().decode(Answer.self, from: data).current.european_aqi
    }

    private func get(_ url: String, _ query: [String: String]) async throws -> Data {
        var components = URLComponents(string: url)!
        components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        let (data, response) = try await session.data(from: components.url!)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }
}
