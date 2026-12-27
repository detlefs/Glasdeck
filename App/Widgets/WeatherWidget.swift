import GlasdeckKit
import SwiftUI

struct WeatherWidget: View {
    let widget: Widget, title: String, feed: WeatherFeed
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        if let city = widget.options.city {
            switch feed.states[city] ?? .loading {
            case .loading: Unavailable(title: title, symbol: "cloud.sun", message: "Loading …")
            case .failed: Unavailable(title: title, symbol: "cloud.sun", message: "No connection. Trying again.")
            case let .ready(forecast): weather(forecast, city: String(city.name.prefix { $0 != "," }))
            }
        } else {
            Unavailable(title: title, symbol: "cloud.sun", message: "Choose a place in the settings.")
        }
    }

    private func weather(_ forecast: Forecast, city: String) -> some View {
        // Hours that have passed since the last update do not count.
        let hours = forecast.hours.filter { $0.time > .now - 3600 }
        let temperatures = hours.map(\.temperature), rain = hours.map(\.rain)
        let low = temperatures.min() ?? forecast.temperature, high = temperatures.max() ?? forecast.temperature
        let now = forecast.temperature.text(), range = "\(low.text())° / \(high.text())°"
        let sky = WeatherCode(forecast.code, isDay: forecast.isDay), rainPeak = "\((rain.max() ?? 0).percent) %"
        // Bars from 1 up, so that frost shows as well.
        let bars = temperatures.map { $0 - low + max((high - low) * 0.25, 1) }, top = bars.max() ?? 1
        let axis = [String(localized: "now")] + [hours.count / 2, hours.count - 1].filter { $0 > 0 }.map { hours[$0].time.formatted(.dateTime.hour()) }
        return LookView(widget: widget, title: title, symbol: sky.symbol, strip: (city, now, "°", (forecast.temperature - low) / max(high - low, 1))) {
            Hero(label: city, value: now + "°", notes: [sky.name, range])
            if m.mid {
                HourBars(values: bars, maximum: top)
                Foot(labels: axis)
            }
        } chart: {
            Orb { c in
                c.ray(0, from: 92, to: 99, width: 2, color: style.ink)
                for (i, value) in bars.enumerated() {
                    c.ray(Double(i) / 24, from: 68, to: 68 + 22 * value / top, width: 7, color: i == 0 ? style.accent : style.soft)
                    if rain[i] > 0 { c.ray(Double(i) / 24, from: 60, to: 60 - 14 * rain[i], width: 4, color: style.ink) }
                }
                c.center(now, unit: "°", size: 32, style: style)
            }
        } side: {
            Stats(items: [(range, city), (rainPeak, String(localized: "Rain (inside)"))])
        } console: {
            ConsoleFigure(value: now, unit: "°C " + city.lowercased())
            if m.mid {
                Blocks(values: bars, rows: m.tall ? 8 : 6, columns: 24, maximum: top)
                Foot(labels: axis)
            } else {
                Text(verbatim: "\(sky.name.lowercased()) · \(range)").foregroundStyle(style.muted)
            }
            if m.tall {
                KeyValues(items: [(String(localized: "Rain").lowercased(), rainPeak), (String(localized: "Wind").lowercased(), forecast.wind.text() + " km/h")])
            }
        }
    }
}

private struct HourBars: View {
    let values: [Double]
    let maximum: Double
    @Environment(\.style) private var style

    var body: some View {
        Canvas { context, size in
            let step = size.width / Double(max(values.count, 1))
            for (i, value) in values.enumerated() {
                let h = value / maximum * size.height
                context.fill(Path(CGRect(x: Double(i) * step, y: size.height - h, width: step * 0.8, height: h)), with: .color(i == 0 ? style.accent : style.soft))
            }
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
