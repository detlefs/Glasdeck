import GlasdeckKit
import SwiftUI

struct CPUWidget: View {
    let widget: Widget, title: String, feed: SystemData
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        let load = feed.cpu.last ?? 0, peak = feed.cpu.max() ?? 0, cores = feed.cores
        let busiest = cores.enumerated().max { ($0.element.last ?? 0) < ($1.element.last ?? 0) }
        LookView(widget: widget, title: title, symbol: "cpu", strip: (title, load.percent, "%", load)) {
            Hero(label: String(localized: "Processor"), value: load.percent, unit: "%", notes: [String(localized: "\(cores.count) cores"), String(localized: "Peak \(peak.percent) %")])
            Cells(value: load)
            if m.mid {
                Caption(left: String(localized: "Cores"), right: String(localized: "last \(SystemFeed.historyLength) s"))
                HeatMap(rows: m.tall ? cores : Array(cores.prefix(6)))
                if m.tall { Foot(labels: Foot.time(SystemFeed.historyLength)) }
            }
        } chart: {
            Orb { c in
                c.ray(0, from: 89, to: 99, width: 2, color: style.ink)
                c.rays(feed.cpu, count: 60, maximum: 1, from: 73, length: 22, color: style.accent)
                let share = 1 / Double(max(cores.count, 1))
                for (i, core) in cores.enumerated() {
                    let start = Double(i) * share + share * 0.1
                    c.arc(radius: 62, width: 9, from: start, length: share * 0.8, color: style.track)
                    c.arc(radius: 62, width: 9, from: start, length: share * 0.8 * (core.last ?? 0), color: style.ink)
                }
                c.center(load.percent, unit: "%", note: String(localized: "\(cores.count) cores"), style: style)
            }
        } side: {
            Stats(items: [("\(peak.percent) %", String(localized: "Peak"))] + (busiest.map { [("#\($0.offset + 1) · \(($0.element.last ?? 0).percent) %", String(localized: "Busiest core"))] } ?? []))
        } console: {
            ConsoleFigure(value: load.percent, unit: String(localized: "% load"))
            Text(verbatim: String(localized: "Peak \(peak.percent) %") + " · " + String(localized: "\(cores.count) cores")).foregroundStyle(style.muted).minimumScaleFactor(0.7)
            let history = Blocks(values: feed.cpu, rows: 7, columns: 32)
            if m.tall {
                let items = cores.enumerated().map { (label: ($0.offset + 1).formatted(.number.precision(.integerLength(2))), share: $0.element.last ?? 0, value: ($0.element.last ?? 0).percent, color: Color?.none) }
                let half = (items.count + 1) / 2
                // Many cores need the space of the history, or two columns.
                ViewThatFits(in: .vertical) {
                    ForEach([0.72, 0.36], id: \.self) { height in
                        VStack(spacing: m.unit * 0.075) { history.frame(height: m.unit * height); Meters(items: items, labelWidth: 1.6) }
                    }
                    VStack(spacing: m.unit * 0.075) {
                        history.frame(height: m.unit * 0.72)
                        HStack(spacing: m.text) { Meters(items: Array(items.prefix(half)), labelWidth: 1.6, valueWidth: 2); Meters(items: Array(items.dropFirst(half)), labelWidth: 1.6, valueWidth: 2) }
                    }
                }
            } else if m.mid {
                history.frame(height: m.unit * 0.72)
            } else {
                Cells(value: load)
            }
        }
    }
}

/// Load per core over time.
private struct HeatMap: View {
    let rows: [[Double]]
    @Environment(\.style) private var style

    var body: some View {
        Canvas { context, size in
            let columns = 30, w = size.width / Double(columns), h = size.height / Double(max(rows.count, 1))
            for (r, row) in rows.enumerated() {
                // Two seconds per column, so that it matches the axis below.
                for column in 0..<columns {
                    let age = (columns - 1 - column) * 2
                    let values = [age, age + 1].compactMap { row.count > $0 ? row[row.count - 1 - $0] : nil }
                    let value = values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count), level = min(Int(value * 7), 5)
                    let cell = CGRect(x: Double(column) * w, y: Double(r) * h, width: w * 0.84, height: h * 0.84)
                    context.fill(Path(cell), with: .color(level == 0 ? style.track.opacity(0.7) : style.accent.opacity(0.2 + Double(level) * 0.16)))
                }
            }
        }
    }
}

struct GPUWidget: View {
    let widget: Widget, title: String, feed: SystemData
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        let load = feed.gpu.last ?? 0, peak = feed.gpu.max() ?? 0, low = feed.gpu.min() ?? 0, chip = feed.chip
        LookView(widget: widget, title: title, symbol: "square.stack.3d.up", strip: (title, load.percent, "%", load)) {
            HStack(spacing: m.text) {
                Orb { c in
                    c.arc(radius: 84, width: 22, length: 1, color: style.track)
                    c.arc(radius: 84, width: 22, length: load, color: style.accent, round: true)
                    c.center(load.percent, unit: "%", size: 46, style: style)
                }
                .frame(width: m.unit * (m.mid ? 1.12 : 1.3), height: m.unit * (m.mid ? 1.12 : 1.3))
                VStack(alignment: .leading, spacing: 0) {
                    Text("Device").font(.system(size: m.text * 0.88)).foregroundStyle(style.muted)
                    Text(verbatim: chip).fontWeight(.semibold).padding(.bottom, m.text * 0.35)
                    Text("Peak").font(.system(size: m.text * 0.88)).foregroundStyle(style.muted)
                    Text(verbatim: "\(peak.percent) %").fontWeight(.semibold)
                }
                Spacer(minLength: 0)
            }
            if m.mid {
                Caption(left: String(localized: "History"), right: "0–100 %")
                Canvas { context, size in
                    for y in [0.0, 0.5, 1] {
                        context.stroke(Path { $0.move(to: CGPoint(x: 0, y: y * size.height)); $0.addLine(to: CGPoint(x: size.width, y: y * size.height)) }, with: .color(style.line))
                    }
                    let step = size.width / Double(SystemFeed.historyLength), offset = SystemFeed.historyLength - feed.gpu.count
                    for (i, value) in feed.gpu.enumerated() {
                        context.fill(Path(CGRect(x: Double(offset + i) * step, y: (1 - value) * (size.height - 5), width: step * 0.9, height: 5)), with: .color(style.accent))
                    }
                }
                if m.tall { Foot(labels: Foot.time(SystemFeed.historyLength)) }
            }
        } chart: {
            Orb { c in
                c.arc(radius: 88, width: 1.5, length: 1, color: style.line)
                c.arc(radius: 62, width: 1, length: 1, color: style.line)
                let count = SystemFeed.historyLength
                let points = (0..<count).map { i in
                    let k = i - (count - feed.gpu.count)
                    return GraphicsContext.point(Double(i + 1) / Double(count), 36 + (k >= 0 ? feed.gpu[k] : 0) * 52)
                }
                let shape = Path { $0.addLines(points); $0.closeSubpath() }
                c.fill(shape, with: .color(style.soft))
                c.stroke(shape, with: .color(style.accent), lineWidth: 2)
                c.fill(Path(ellipseIn: CGRect(x: -36, y: -36, width: 72, height: 72)), with: .color(style.surface.opacity(0.62)))
                if let last = points.last { c.fill(Path(ellipseIn: CGRect(x: last.x - 4.5, y: last.y - 4.5, width: 9, height: 9)), with: .color(style.ink)) }
                c.center(load.percent, unit: "%", size: 28, style: style)
            }
        } side: {
            Stats(items: [("\(peak.percent) %", String(localized: "Peak")), ("\(low.percent) %", String(localized: "Lowest"))])
        } console: {
            ConsoleFigure(value: load.percent, unit: String(localized: "% active"))
            Text(verbatim: chip).foregroundStyle(style.muted)
            if m.mid {
                Blocks(values: feed.gpu, rows: m.tall ? 12 : 7, columns: 32)
                Foot(labels: ["−32 s", String(localized: "now")])
            } else {
                Cells(value: load)
            }
            if m.tall { KeyValues(items: [(String(localized: "Peak"), "\(peak.percent) %"), (String(localized: "Lowest"), "\(low.percent) %")]) }
        }
    }
}

struct MemoryWidget: View {
    let widget: Widget, title: String, feed: SystemData
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        let memory = feed.sample.memory ?? .init(), total = max(memory.total, 1), free = max(memory.total - memory.used, 0)
        let parts: [(name: String, bytes: Double, color: Color)] = [
            (String(localized: "Wired"), memory.wired, style.accent),
            (String(localized: "Apps"), memory.apps, style.ink),
            (String(localized: "Compressed"), memory.compressed, style.soft),
        ]
        let pressure = memory.pressure, level = pressure?.level ?? .normal, pressureText = pressure.map { $0.share.percent + " %" } ?? "–"
        let of = String(localized: "of \((memory.total / 1_073_741_824).text()) GB")
        LookView(widget: widget, title: title, symbol: "memorychip", strip: (title, gibibytes(memory.used), "GB", memory.used / total), status: pressure.map { (level == .normal ? "ok" : name(level), style.color($0.level)) }) {
            Hero(label: String(localized: "In use"), value: gibibytes(memory.used), unit: "GB", notes: [of], status: m.mid ? nil : pressure.map { style.color($0.level, onHero: true) })
            GeometryReader { g in
                HStack(spacing: 3) {
                    ForEach(parts, id: \.name) { part in Rectangle().fill(part.color).frame(width: max(part.bytes / total * g.size.width - 3, 0)) }
                    Rectangle().fill(style.track)
                }
            }
            .frame(height: m.unit * 0.16).clipShape(.rect(cornerRadius: 6))
            if m.mid {
                let legend = parts.map { ($0.color, $0.name, gibibytes($0.bytes) + " GB") }
                ViewThatFits(in: .vertical) {
                    if m.tall {
                        VStack(spacing: m.gap) {
                            Legend(items: legend + [(style.track, String(localized: "Free"), gibibytes(free) + " GB")])
                            Caption(left: String(localized: "Memory pressure"), right: name(level) + " · " + pressureText)
                            PressureGraph(values: feed.pressure).frame(minHeight: m.unit * 0.35, idealHeight: m.unit * 0.35, maxHeight: .infinity)
                        }
                    }
                    // No room for the graph: the state takes the line of the free memory.
                    VStack(spacing: 0) {
                        Legend(items: legend + [(style.color(level), String(localized: "Memory pressure"), pressureText)])
                        Spacer(minLength: 0)
                    }
                }
            }
            if m.tall {
                Caption(left: "Swap", right: gibibytes(memory.swap) + " GB")
                Cells(value: memory.swap / total, color: style.ink)
            }
        } chart: {
            Orb { c in
                c.arc(radius: 93, width: 1.5, length: 1, color: style.line)
                c.arc(radius: 93, width: 4, length: memory.swap / total, color: style.ink, round: true)
                c.arc(radius: 56, width: 4, length: 1, color: style.track)
                c.arc(radius: 56, width: 4, length: pressure?.share ?? 0, color: style.color(level), round: true)
                var start = 0.0
                for (bytes, color) in parts.map({ ($0.bytes, $0.color) }) + [(free, style.track)] {
                    c.arc(radius: 74, width: 22, from: start + 0.007, length: bytes / total - 0.014, color: color)
                    start += bytes / total
                }
                c.center(gibibytes(memory.used), unit: "GB", note: of, style: style)
            }
        } side: {
            Legend(items: parts.map { ($0.color, $0.name, gibibytes($0.bytes)) } + [(style.muted, String(localized: "Swap (outside)"), gibibytes(memory.swap)), (style.color(level), String(localized: "Pressure (inside)"), pressureText)])
        } console: {
            ConsoleFigure(value: gibibytes(memory.used), unit: "GB " + String(localized: "In use").lowercased())
            if m.mid {
                let count = m.tall ? 112 : 56, cell = total / Double(count)
                HStack {
                    Text(verbatim: String(localized: "1 cell = \((cell / 1_048_576).text()) MB")).foregroundStyle(style.muted)
                    if !m.tall {
                        Spacer(minLength: 0)
                        Text(verbatim: String(localized: "Pressure") + " " + pressureText).foregroundStyle(style.color(level))
                    }
                }
                Canvas { context, size in
                    let columns = 14, rows = count / columns, w = size.width / Double(columns), h = size.height / Double(rows)
                    for i in 0..<count {
                        let bytes = (Double(i) + 0.5) * cell
                        let color = bytes < memory.wired ? style.accent : bytes < memory.wired + memory.apps ? style.ink : bytes < memory.used ? style.soft : style.track
                        context.fill(Path(CGRect(x: Double(i % columns) * w, y: Double(i / columns) * h, width: w * 0.86, height: h * 0.8)), with: .color(color))
                    }
                }
            } else {
                Cells(value: memory.used / total)
            }
            if m.tall { KeyValues(items: parts.map { ($0.name, gibibytes($0.bytes) + " GB") } + [("Swap", gibibytes(memory.swap) + " GB"), (String(localized: "Pressure"), pressureText)]) }
        }
    }

    private func name(_ level: SystemSample.Memory.Pressure.Level) -> String {
        switch level {
        case .normal: String(localized: "Normal")
        case .warning: String(localized: "Elevated")
        case .critical: String(localized: "Critical")
        }
    }
}

/// Memory pressure over time; every bar has the color of the level at that moment.
private struct PressureGraph: View {
    let values: [SystemSample.Memory.Pressure]
    @Environment(\.style) private var style

    var body: some View {
        Canvas { context, size in
            let count = SystemFeed.historyLength, step = size.width / Double(count), offset = count - values.count
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(style.track.opacity(0.5)))
            for (i, value) in values.enumerated() {
                let h = max(value.share * size.height, 2)
                context.fill(Path(CGRect(x: Double(offset + i) * step, y: size.height - h, width: step * 0.85, height: h)), with: .color(style.color(value.level)))
            }
        }
        .clipShape(.rect(cornerRadius: 6))
    }
}

struct DiskWidget: View {
    let widget: Widget, title: String, feed: SystemData
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        let volumes = feed.sample.volumes
        if let main = volumes.first(where: { $0.name == widget.options.volume }) ?? volumes.first {
            let shown = Array(([main] + volumes.filter { $0 != main }).prefix(4)), free = amount(main.free)
            let unit = free.unit + " " + String(localized: "free")
            let colors = [style.accent, style.accent.opacity(0.7), style.accent.opacity(0.5), style.accent.opacity(0.35)]
            LookView(widget: widget, title: title, symbol: "internaldrive", strip: (main.name, free.value, unit, main.used)) {
                Hero(label: main.name, value: free.value, unit: unit)
                Cells(value: main.used)
                Text(verbatim: String(localized: "\(main.used.percent) % used of \(amount(main.total).value + " " + amount(main.total).unit)")).foregroundStyle(style.muted).minimumScaleFactor(0.7)
                if m.mid {
                    HStack(spacing: m.text * 0.6) {
                        ForEach(Array(shown.enumerated()), id: \.offset) { i, volume in
                            VStack(spacing: m.text * 0.35) {
                                GeometryReader { g in
                                    ZStack(alignment: .bottom) {
                                        style.track
                                        Rectangle().fill(i == 0 ? style.accent : style.soft).frame(height: g.size.height * volume.used)
                                    }
                                }
                                .overlay(alignment: .top) { Text(verbatim: "\(volume.used.percent) %").fontWeight(.semibold).padding(.top, m.text * 0.5) }
                                .clipShape(.rect(cornerRadius: m.unit * style.radius * 0.4))
                                if m.tall { Text(verbatim: volume.name).font(.system(size: m.text * 0.8)) }
                            }
                        }
                    }
                }
            } chart: {
                Orb { c in
                    for (i, volume) in shown.enumerated() {
                        c.arc(radius: 88 - Double(i) * 17, width: 12, length: 1, color: style.track)
                        c.arc(radius: 88 - Double(i) * 17, width: 12, length: volume.used, color: colors[i], round: true)
                    }
                    if shown.count < 4 { c.center(free.value, unit: free.unit, note: String(localized: "free"), size: 22, style: style) }
                }
            } side: {
                Legend(items: shown.enumerated().map { (colors[$0.offset], $0.element.name, "\($0.element.used.percent) %") })
            } console: {
                ConsoleFigure(value: free.value, unit: unit)
                if m.mid {
                    ForEach(shown.prefix(m.tall ? 4 : 2)) { volume in
                        let size = amount(volume.free)
                        HStack {
                            Text(verbatim: volume.name)
                            Spacer(minLength: 0)
                            Text(verbatim: "\(size.value) \(size.unit)").fontWeight(.bold).fixedSize()
                        }
                        Cells(value: volume.used, count: 28)
                    }
                    Spacer(minLength: 0)
                } else {
                    Cells(value: main.used)
                }
            }
        } else {
            Unavailable(title: title, symbol: "internaldrive")
        }
    }
}

struct NetworkWidget: View {
    let widget: Widget, title: String, feed: SystemData
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        let down = amount(feed.received.last ?? 0, perSecond: true), up = amount(feed.sent.last ?? 0, perSecond: true)
        // A scale of at least 100 KB/s, so that background noise does not fill the chart.
        let peakDown = max(feed.received.max() ?? 0, 1), peakUp = max(feed.sent.max() ?? 0, 1)
        let scaleDown = max(peakDown, 1e5), scaleUp = max(peakUp, 1e5)
        let topDown = amount(peakDown, perSecond: true), topUp = amount(peakUp, perSecond: true)
        LookView(widget: widget, title: title, symbol: "arrow.up.arrow.down", strip: ("↓", down.value, down.unit, (feed.received.last ?? 0) / scaleDown)) {
            HStack {
                Figure(value: "↓ " + down.value, unit: down.unit, size: m.text * 1.75).foregroundStyle(style.accent)
                Spacer(minLength: 0)
                Figure(value: "↑ " + up.value, unit: up.unit, size: m.text * 1.75)
            }
            Bars(values: feed.received, maximum: scaleDown, color: style.accent)
            if m.mid {
                Bars(values: feed.sent, maximum: scaleUp, color: style.ink, hanging: true)
                Foot(labels: [String(localized: "Peak") + " ↓ \(topDown.value) \(topDown.unit)", "↑ \(topUp.value) \(topUp.unit)"]).minimumScaleFactor(0.6)
            }
        } chart: {
            Orb { c in
                c.ray(0, from: 89, to: 99, width: 2, color: style.ink)
                c.rays(feed.received, count: 60, maximum: scaleDown, from: 66, length: 28, color: style.accent)
                c.rays(feed.sent, count: 60, maximum: scaleUp, from: 61, length: -16, color: style.ink)
                c.center("↓ " + down.value, unit: down.unit, size: 17, y: -10, style: style, color: style.accent)
                c.center("↑ " + up.value, unit: up.unit, size: 17, y: 12, style: style)
            }
        } side: {
            Stats(items: [("\(topDown.value) \(topDown.unit)", String(localized: "Peak") + " ↓"), ("\(topUp.value) \(topUp.unit)", String(localized: "Peak") + " ↑")], firstColor: style.accent)
        } console: {
            if m.mid { Text(verbatim: "rx ↓").foregroundStyle(style.muted) }
            ConsoleFigure(value: down.value, unit: down.unit).foregroundStyle(style.accent)
            Blocks(values: feed.received, rows: m.tall ? 8 : 4, columns: 32, maximum: scaleDown)
            if m.tall {
                Text(verbatim: "tx ↑").foregroundStyle(style.muted)
                ConsoleFigure(value: up.value, unit: up.unit)
                Blocks(values: feed.sent, rows: 7, columns: 32, maximum: scaleUp, color: style.ink)
            } else if m.mid {
                KeyValues(items: [("tx ↑", "\(up.value) \(up.unit)")])
            }
        }
    }
}

private struct Bars: View {
    let values: [Double]
    let maximum: Double
    let color: Color
    var hanging = false

    var body: some View {
        Canvas { context, size in
            let step = size.width / Double(SystemFeed.historyLength), offset = SystemFeed.historyLength - values.count
            var path = Path()
            for (i, value) in values.enumerated() {
                let length = max(value / maximum * size.height, 2)
                path.addRect(CGRect(x: Double(offset + i) * step, y: hanging ? 0 : size.height - length, width: step * 0.8, height: length))
            }
            context.fill(path, with: .color(color))
        }
    }
}

struct TemperatureWidget: View {
    let widget: Widget, title: String, feed: SystemData
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        let names: [(SystemSample.Sensor, String)] = [(.cpu, "Chip"), (.gpu, "GPU"), (.ssd, "SSD"), (.battery, String(localized: "Battery"))]
        let found = names.compactMap { sensor, name in feed.sample.temperatures[sensor].map { (name: name, value: $0) } }
        let limit = widget.options.warning
        let share: (Double) -> Double = { min(max(($0 - 20) / 90, 0), 1) }
        let color: (Double) -> Color = { $0 >= limit ? style.warning : style.accent }
        if let main = found.first {
            LookView(widget: widget, title: title, symbol: "thermometer.medium", strip: (main.name, main.value.text(), "°C", share(main.value))) {
                Hero(label: main.value >= limit ? String(localized: "\(main.name) above the limit") : main.name, value: main.value.text(), unit: "°C", notes: [String(localized: "Warning at \(limit.text())°")])
                Cells(value: share(main.value), color: color(main.value))
                if m.mid, found.count > 1 {
                    Meters(items: found.dropFirst().map { ($0.name, share($0.value), $0.value.text() + "°", color($0.value)) })
                }
                Spacer(minLength: 0)
            } chart: {
                Orb { c in
                    c.arc(radius: 84, width: 14, from: -0.375, length: 0.75, color: style.track, round: true)
                    c.arc(radius: 84, width: 14, from: -0.375, length: 0.75 * max(share(main.value), 0.02), color: color(main.value), round: true)
                    c.ray(-0.375 + 0.75 * share(limit), from: 70, to: 98, width: 3, color: style.ink)
                    c.center(main.value.text() + "°", note: main.name, size: 44, style: style)
                }
            } side: {
                Stats(items: found.dropFirst().prefix(2).map { ($0.value.text() + "°", $0.name) } + (found.count < 3 ? [(limit.text() + "°", String(localized: "Warning"))] : []))
            } console: {
                if m.mid { ConsoleFigure(value: main.value.text(), unit: "°C " + main.name) }
                Meters(items: found.prefix(m.mid ? 4 : 2).map { ($0.name, share($0.value), $0.value.text() + "°", color($0.value)) })
                if m.tall { KeyValues(items: [(String(localized: "Warning"), limit.text() + " °C")]) }
            }
        } else {
            Unavailable(title: title, symbol: "thermometer.medium")
        }
    }
}

struct ProcessesWidget: View {
    let widget: Widget, title: String, feed: SystemData
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        let list = feed.sample.consumers
        if let top = list.first {
            let rows = min(max(Int(Double(m.h) * 100 - 70) / 42, 2), 8), most = max(top.cpu, 0.01)
            let colors = [style.accent, style.accent.opacity(0.75), style.accent.opacity(0.5), style.accent.opacity(0.35)]
            LookView(widget: widget, title: title, symbol: "list.bullet", strip: (top.name, (top.cpu * 100).text(1), "%", min(top.cpu, 1))) {
                if m.tall { Hero(label: String(localized: "Top consumer"), value: top.cpu.percent, unit: "%", notes: [top.name]) }
                Meters(items: list.dropFirst(m.tall ? 1 : 0).prefix(m.tall ? rows - 2 : rows).map { ($0.name, $0.cpu / most, ($0.cpu * 100).text(1), nil) }, labelWidth: 6)
            } chart: {
                Orb { c in
                    for (i, consumer) in list.prefix(4).enumerated() {
                        c.arc(radius: 90 - Double(i) * 15, width: 11, length: 1, color: style.track)
                        c.arc(radius: 90 - Double(i) * 15, width: 11, length: min(max(consumer.cpu, 0.02), 1), color: colors[i], round: true)
                    }
                    c.center(top.cpu.percent, unit: "%", size: 22, style: style)
                }
            } side: {
                Legend(items: list.prefix(4).enumerated().map { (colors[$0.offset], $0.element.name, ($0.element.cpu * 100).text(1) + " %") })
            } console: {
                Meters(items: list.prefix(rows).map { ($0.name, $0.cpu / most, ($0.cpu * 100).text(1), nil) }, labelWidth: 6)
                if m.tall { KeyValues(items: [(String(localized: "Processes"), feed.sample.processCount.formatted())]) }
            }
        } else {
            Unavailable(title: title, symbol: "list.bullet")
        }
    }
}

/// Shown while a source has no data.
struct Unavailable: View {
    let title: String
    let symbol: String
    var message: LocalizedStringKey = "Not available"
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        VStack(spacing: m.text * 0.5) {
            if m.h > 1 { Image(systemName: symbol).font(.system(size: m.text * 2.2)).foregroundStyle(style.accent) }
            Text(verbatim: title).fontWeight(.semibold)
            Text(message).foregroundStyle(style.muted).multilineTextAlignment(.center).lineLimit(3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .minimumScaleFactor(0.6)
    }
}
