import GlasdeckKit
import SwiftUI

struct WeatherWidget: View {
    let widget: Widget, title: String, feed: WeatherFeed
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        if let city = widget.options.city {
            let own = widget.options.cityName.trimmingCharacters(in: .whitespaces)
            switch feed.states[city] ?? .loading {
            case .loading: Unavailable(title: title, symbol: "cloud.sun", message: "Loading …")
            case .failed: Unavailable(title: title, symbol: "cloud.sun", message: "No connection. Trying again.")
            case let .ready(forecast): weather(forecast, city: own.isEmpty ? city.shortName : own)
            }
        } else {
            Unavailable(title: title, symbol: "cloud.sun", message: "Choose a place in the settings.")
        }
    }

    private func weather(_ forecast: Forecast, city: String) -> some View {
        // Hours that have passed since the last update do not count.
        let hours = Array(forecast.hours.filter { $0.time > .now - 3600 }.prefix(24)), times = forecast.timesOfDay(after: .now)
        let temperatures = hours.map(\.temperature), rain = hours.compactMap(\.rain).max()
        let low = temperatures.min() ?? forecast.temperature, high = temperatures.max() ?? forecast.temperature
        let day = forecast.day(at: .now), range = day.map { "↓\($0.low.degrees) ↑\($0.high.degrees)" }
        let now = (forecast.temperature.rounded() + 0).text(), sky = WeatherCode(forecast.code, isDay: forecast.isDay)
        let feels = forecast.feelsLike.map { String(localized: "Feels like \($0.degrees)") }
        let air = forecast.airQuality.map { AirQuality($0) }
        // Bars from 1 up, so that frost shows as well.
        let bars = temperatures.map { $0 - low + max((high - low) * 0.25, 1) }, top = bars.max() ?? 1

        var facts: [Facts.Item] = []
        if let rain { facts.append(.init(label: String(localized: widget.look == .orbit ? "Rain (inside)" : "Rain, 24 h"), value: rain.percent + " %", share: rain)) }
        if let air { facts.append(.init(label: String(localized: "Air quality"), value: "\(air.name) \(air.index.text())", short: air.index.text(), share: air.index / 100, color: style.color(air.level))) }
        facts.append(.init(label: String(localized: "Wind"), value: forecast.wind.text() + " km/h", share: forecast.wind / 75))
        if let humidity = forecast.humidity { facts.append(.init(label: String(localized: "Humidity"), value: humidity.percent + " %", share: humidity)) }
        if let uv = day?.uv { facts.append(.init(label: String(localized: "UV index"), value: uv.text(), share: uv / 11)) }
        var orbitFacts = [Facts.Item(label: city, value: range ?? sky.name)] + facts
        if let feels = forecast.feelsLike { orbitFacts.append(.init(label: String(localized: "Feels like"), value: feels.degrees)) }
        let table = DayTimes(hours: times, timeZone: forecast.timeZone)
        let line = Text(verbatim: facts.prefix(2).map { "\($0.label) \($0.value)" }.joined(separator: " · ")).foregroundStyle(style.muted).minimumScaleFactor(0.6)

        let strip = m.w > 3 ? [city, range].compactMap(\.self).joined(separator: "  ") : city
        return LookView(widget: widget, title: title, symbol: sky.symbol, strip: (strip, now + "°", "", (forecast.temperature - low) / max(high - low, 1))) {
            if m.mid {
                let hero = Hero(label: city, value: now + "°", notes: [sky.name, range, feels].compactMap(\.self))
                let lines = m.tall && m.w < 5 ? 2 : 1
                ViewThatFits(in: .vertical) {
                    VStack(spacing: m.gap * 1.3) { hero; table.bars(); Facts(items: facts, lines: lines) }
                    VStack(spacing: m.gap) { hero; table; Facts(items: facts) }
                    VStack(spacing: m.gap) { hero; table; line }
                    VStack(spacing: m.gap) { hero; table }
                    VStack(spacing: m.gap) { hero; Facts(items: facts) }
                    hero
                }
                .frame(maxHeight: .infinity, alignment: .top)
            } else {
                let hero = Hero(label: city, value: now + "°", notes: [sky.name, range, rain.map { String(localized: "Rain, 24 h") + ": \($0.percent) %" }].compactMap(\.self))
                if m.w > 4 {
                    HStack(spacing: m.unit * 0.15) { hero.frame(width: m.unit * 2.4); table }
                } else { hero }
            }
        } chart: {
            Orb { c in
                c.ray(0, from: 92, to: 99, width: 2, color: style.ink)
                for (i, value) in bars.enumerated() {
                    c.ray(Double(i) / 24, from: 68, to: 68 + 22 * value / top, width: 7, color: i == 0 ? style.accent : style.soft)
                    if let rain = hours[i].rain, rain > 0 { c.ray(Double(i) / 24, from: 60, to: 60 - 14 * rain, width: 4, color: style.ink) }
                }
                c.center(now + "°", size: 32, style: style)
            }
        } side: {
            if Double(m.w) >= Double(m.h) * 1.3 {
                GeometryReader { area in
                    Group {
                        if area.size.width < m.text * 14 {
                            // Too narrow for columns: one line per time.
                            ViewThatFits(in: .vertical) {
                                ForEach([5, 4, 3, 2], id: \.self) { count in
                                    VStack(alignment: .leading, spacing: m.text * 0.6) {
                                        Facts(items: orbitFacts, lines: 2)
                                        DayRows(hours: Array(times.prefix(count)), timeZone: forecast.timeZone)
                                    }
                                }
                                Facts(items: orbitFacts, lines: 2)
                                Facts(items: orbitFacts)
                            }
                        } else {
                            ViewThatFits(in: .vertical) {
                                VStack(spacing: m.gap * 1.5) { Facts(items: orbitFacts, lines: m.tall ? 3 : 2); table.bars() }
                                VStack(spacing: m.gap) { Facts(items: orbitFacts); table }
                                VStack(spacing: 0) { Text(verbatim: ([range].compactMap(\.self) + facts.prefix(2).map { "\($0.label) \($0.value)" }).joined(separator: " · ")).foregroundStyle(style.muted).minimumScaleFactor(0.6); table }
                                table
                                Facts(items: orbitFacts)
                            }
                        }
                    }
                    .frame(width: area.size.width, height: area.size.height, alignment: .leading)
                }
            } else {
                VStack(spacing: m.gap) {
                    Facts(items: orbitFacts)
                    if m.tall { table }
                }
            }
        } console: {
            let head = HStack {
                ConsoleFigure(value: now, unit: "°C " + city)
                Spacer(minLength: 0)
                if m.w > 2 {
                    VStack(alignment: .trailing, spacing: 0) { ForEach([sky.name, range, feels].compactMap(\.self), id: \.self) { Text(verbatim: $0) } }
                        .font(.system(size: m.text * 0.88)).foregroundStyle(style.muted).fixedSize()
                }
            }
            if m.mid {
                head
                let gauges = Gauges(items: facts)
                ViewThatFits(in: .vertical) {
                    VStack(spacing: m.gap * 1.3) {
                        gauges
                        HStack(spacing: m.unit * 0.2) {
                            chart(String(localized: "Temperature"), "↓\(low.degrees) ↑\(high.degrees)", values: bars, maximum: top)
                            if let rain { chart(String(localized: "Rain"), rain.percent + " %", values: hours.map { $0.rain ?? 0 }, maximum: 1, least: 0) }
                        }
                        table
                    }
                    VStack(spacing: m.gap) { gauges; table }
                    ForEach([4, 3, 2], id: \.self) { count in
                        VStack(spacing: m.gap) { Gauges(items: Array(facts.prefix(count))); table }
                    }
                    gauges
                    Gauges(items: Array(facts.prefix(2)))
                }
                .frame(maxHeight: .infinity, alignment: .top)
            } else if m.w > 4 {
                HStack(spacing: m.unit * 0.2) {
                    VStack(alignment: .leading, spacing: 0) { head; line }.frame(width: m.unit * 2.5)
                    table
                }
            } else {
                head
                if m.w > 2 { line } else { Text(verbatim: range ?? sky.name).foregroundStyle(style.muted) }
            }
        }
    }

    /// Small chart of the next 24 hours for the Console look.
    private func chart(_ label: String, _ value: String, values: [Double], maximum: Double, least: Int = 1) -> some View {
        VStack(spacing: m.text * 0.3) {
            Caption(left: label, right: value)
            Blocks(values: values, rows: 5, columns: 24, maximum: maximum, least: least).frame(minHeight: m.text * 2.5, maxHeight: .infinity)
            Foot(labels: [String(localized: "now"), "+24 h"])
        }
    }
}

private extension Double {
    /// Without the "-0" of a temperature just below zero.
    var degrees: String { (rounded() + 0).text() + "°" }
}

private extension Forecast.Hour {
    func clock(_ zone: TimeZone) -> String {
        var style = Date.FormatStyle.dateTime.hour()
        style.timeZone = zone
        guard Locale.autoupdatingCurrent.hourCycle == .zeroToTwentyThree else { return time.formatted(style) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return String(format: "%02d", calendar.component(.hour, from: time))
    }

    var symbol: String { code.map { WeatherCode($0, isDay: isDay).symbol } ?? "" }
    var rainText: String { rain.map { $0.percent + " %" } ?? "" }
}

/// One column per time of day, as many as fit side by side.
private struct DayTimes: View {
    let hours: [Forecast.Hour], timeZone: TimeZone
    var showsBars = false
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    func bars() -> Self { var copy = self; copy.showsBars = true; return copy }

    var body: some View {
        let hasRain = hours.contains { $0.rain != nil }, height = m.text * (hasRain ? 5.3 : 4.1)
        if !hours.isEmpty {
            GeometryReader { area in
                let shown = hours.prefix(max(Int(area.size.width / (m.text * 3.3)), 1))
                // Rounded like the text, so that equal numbers have equal bars. One degree must not look like a lot.
                let values = shown.map { $0.temperature.rounded() }, high = values.max() ?? 0, span = max(high - (values.min() ?? 0), 5)
                HStack(spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.offset) { i, hour in
                        VStack(spacing: 0) {
                            Text(verbatim: hour.clock(timeZone)).font(.system(size: m.text * 0.88)).foregroundStyle(style.muted).frame(height: m.text * 1.2)
                            Image(systemName: hour.symbol.isEmpty ? "minus" : hour.symbol).opacity(hour.symbol.isEmpty ? 0 : 1).frame(height: m.text * 1.6)
                            let temperature = Text(verbatim: hour.temperature.degrees).fontWeight(.bold).frame(height: m.text * 1.3)
                            // With bars the rain stays away from them, so that nobody takes it for their value.
                            let rain = Text(verbatim: hour.rainText).font(.system(size: m.text * 0.88)).foregroundStyle(showsBars ? style.muted : style.accent).frame(height: m.text * 1.2)
                            if showsBars {
                                if hasRain { rain }
                                GeometryReader { area in
                                    VStack(spacing: m.text * 0.1) {
                                        temperature
                                        RoundedRectangle(cornerRadius: m.text * 0.25).fill(i == 0 ? style.accent : style.soft)
                                            .frame(height: max(area.size.height - m.text * 1.4, 0) * (1 - 0.75 * (high - hour.temperature.rounded()) / span))
                                            .padding(.horizontal, m.text * 0.5)
                                    }
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                                }
                                .padding(.top, m.text * 0.3)
                            } else {
                                temperature
                                if hasRain { rain }
                            }
                        }
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                        // The night between two days is left out.
                        .overlay(alignment: .leading) { if i > 0, hour.time.timeIntervalSince(hours[i - 1].time) > 7200 { style.line.frame(width: 2) } }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .frame(minHeight: height + (showsBars ? m.text * 2 : 0), maxHeight: showsBars ? .infinity : height)
        }
    }
}

/// The same as lines, for a narrow space.
private struct DayRows: View {
    let hours: [Forecast.Hour], timeZone: TimeZone
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        VStack(spacing: m.text * 0.15) {
            ForEach(hours, id: \.time) { hour in
                HStack(spacing: 0) {
                    Text(verbatim: hour.clock(timeZone)).foregroundStyle(style.muted).frame(maxWidth: .infinity, alignment: .leading)
                    if !hour.symbol.isEmpty { Image(systemName: hour.symbol).frame(maxWidth: .infinity) }
                    Text(verbatim: hour.temperature.degrees).fontWeight(.bold).frame(maxWidth: .infinity, alignment: .trailing)
                    if hour.rain != nil { Text(verbatim: hour.rainText).foregroundStyle(style.accent).frame(maxWidth: .infinity, alignment: .trailing) }
                }
                .font(.system(size: m.text * 0.95)).minimumScaleFactor(0.7).frame(height: m.text * 1.3)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Values with their labels in columns, the most important first, as many as fit.
private struct Facts: View {
    struct Item { var label: String, value: String, short: String? = nil, share = 0.0, color: Color? = nil }

    let items: [Item]
    var lines = 1
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        GeometryReader { area in
            let columns = min(max(Int(area.size.width / (m.text * 6.2)), 1), items.count)
            VStack(spacing: m.text * 0.4) {
                ForEach(0..<lines, id: \.self) { line in
                    HStack(spacing: m.text * 0.8) {
                        ForEach(0..<columns, id: \.self) { column in
                            VStack(alignment: .leading, spacing: 0) {
                                if line * columns + column < items.count {
                                    let item = items[line * columns + column]
                                    HStack(spacing: m.text * 0.35) {
                                        if let color = item.color { Circle().fill(color).frame(width: m.text * 0.6) }
                                        Text(verbatim: item.value).font(.system(size: m.text * 1.15, weight: .bold))
                                    }
                                    .frame(height: m.text * 1.4)
                                    Text(verbatim: item.label).font(.system(size: m.text * 0.88)).foregroundStyle(style.muted).frame(height: m.text * 1.1)
                                }
                            }
                            .minimumScaleFactor(0.6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .frame(height: m.text * 2.5)
                }
            }
        }
        .frame(height: m.text * (2.5 * Double(lines) + 0.4 * Double(lines - 1)))
    }
}

/// The same with bars, for the Console look.
private struct Gauges: View {
    let items: [Facts.Item]
    @Environment(\.metrics) private var m

    var body: some View {
        if m.w < 3 {
            KeyValues(items: items.map { ($0.label, $0.short ?? $0.value) })
        } else {
            let half = m.w > 5 ? (items.count + 1) / 2 : items.count
            HStack(alignment: .top, spacing: m.unit * 0.25) {
                meters(items.prefix(half))
                if half < items.count { meters(items.dropFirst(half)) }
            }
        }
    }

    private func meters(_ items: ArraySlice<Facts.Item>) -> some View {
        Meters(items: items.map { ($0.label, $0.share, $0.short ?? $0.value, $0.color) }, labelWidth: 7.6, valueWidth: 4.4).fixedSize(horizontal: false, vertical: true)
    }
}

/// Bands of the European air quality index.
private struct AirQuality {
    let index: Double
    let name: String
    let level: SystemSample.Memory.Pressure.Level

    init(_ index: Double) {
        self.index = index
        (name, level) = switch index {
        case ...20: (String(localized: "Good"), .normal)
        case ...40: (String(localized: "Fair"), .normal)
        case ...60: (String(localized: "Moderate"), .warning)
        case ...80: (String(localized: "Poor"), .critical)
        case ...100: (String(localized: "Very poor"), .critical)
        default: (String(localized: "Extremely poor"), .critical)
        }
    }
}

/// WMO codes as used by Open-Meteo.
private struct WeatherCode {
    let name: String
    let symbol: String

    init(_ code: Int, isDay: Bool) {
        (name, symbol) = switch code {
        case 0: (String(localized: "Clear"), isDay ? "sun.max" : "moon.stars")
        case 1, 2: (String(localized: "Partly cloudy"), isDay ? "cloud.sun" : "cloud.moon")
        case 3: (String(localized: "Cloudy"), "cloud")
        case 45, 48: (String(localized: "Fog"), "cloud.fog")
        case 51...57: (String(localized: "Drizzle"), "cloud.drizzle")
        case 61...67, 80...82: (String(localized: "Rain"), "cloud.rain")
        case 71...77, 85, 86: (String(localized: "Snow"), "cloud.snow")
        case 95...99: (String(localized: "Thunderstorm"), "cloud.bolt.rain")
        default: ("", "cloud")
        }
    }
}
