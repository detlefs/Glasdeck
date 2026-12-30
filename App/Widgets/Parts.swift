import GlasdeckKit
import SwiftUI

/// Size of a widget in units (about 20 mm), not in cells; everything inside is derived from it.
struct Metrics: Equatable {
    let w: Int
    let h: Int
    /// Exact height of the surface in units, for lists that fill it.
    let height: Double
    let unit: Double
    /// Off if the user has hidden the title.
    var title = true

    var text: Double { unit * 0.145 }
    var gap: Double { unit * 0.09 }
    var mid: Bool { h >= 3 }
    var tall: Bool { h >= 4 }
}

extension EnvironmentValues {
    @Entry var metrics = Metrics(w: 1, h: 1, height: 1, unit: 100)
}

extension Double {
    /// Rounded, in the user's number format.
    func text(_ digits: Int = 0) -> String { formatted(.number.precision(.fractionLength(digits))) }
    var percent: String { (self * 100).text() }
}

/// Value and unit of a data size or rate.
func amount(_ bytes: Double, perSecond: Bool = false) -> (value: String, unit: String) {
    let suffix = perSecond ? "/s" : ""
    if bytes >= 1e12 { return ((bytes / 1e12).text(1), "TB" + suffix) }
    if bytes >= 1e9 { return ((bytes / 1e9).text(bytes >= 1e11 ? 0 : 1), "GB" + suffix) }
    if bytes >= 1e6 { return ((bytes / 1e6).text(bytes >= 1e8 ? 0 : 1), "MB" + suffix) }
    return ((bytes / 1e3).text(), "KB" + suffix)
}

/// Memory is counted in powers of two, like in Activity Monitor.
func gibibytes(_ bytes: Double) -> String { (bytes / 1_073_741_824).text(1) }

// MARK: - Layout of the looks

/// Arranges the parts of a widget for its look and size, the same way for every kind.
struct LookView<Family: View, Chart: View, Side: View, Console: View>: View {
    let widget: Widget
    let title: String
    var symbol = ""
    /// Label, value, unit and share (0...1) for widgets that are one row high.
    let strip: (label: String, value: String, unit: String, share: Double)
    /// State in the title line of the Console look and as a dot in low widgets.
    var status: (text: String, color: Color)?
    @ViewBuilder let family: Family
    @ViewBuilder let chart: Chart
    @ViewBuilder let side: Side
    @ViewBuilder let console: Console

    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        if m.h == 1 {
            HStack(spacing: m.text * 0.9) {
                if m.title { Text(verbatim: strip.label).font(.system(size: m.text * 1.1, weight: .semibold)) }
                if let status { Circle().fill(status.color).frame(width: m.text * 0.75) }
                if m.w > 2 { Cells(value: strip.share, count: 20) } else { Spacer(minLength: 0) }
                Figure(value: strip.value, unit: strip.unit, size: m.text * 1.9)
            }
        } else {
            switch widget.look {
            case .family:
                let full = VStack(alignment: .leading, spacing: m.gap) {
                    Header(title: title, symbol: symbol)
                    family
                }
                if m.mid { full } else {
                    // In low widgets the title only goes when the values need its space.
                    ViewThatFits(in: .vertical) {
                        full
                        VStack(alignment: .leading, spacing: m.gap) { family }
                    }
                }
            case .orbit:
                VStack(alignment: .leading, spacing: m.gap) {
                    if m.title { Text(verbatim: title).font(.system(size: m.text * 1.15, weight: .semibold)) }
                    let wide = Double(m.w) >= Double(m.h) * 1.3
                    let layout = wide ? AnyLayout(HStackLayout(spacing: m.unit * 0.25)) : AnyLayout(VStackLayout(alignment: .leading, spacing: m.unit * 0.12))
                    layout {
                        chart.aspectRatio(1, contentMode: .fit).frame(maxWidth: wide ? nil : .infinity, maxHeight: .infinity)
                        if wide {
                            side.frame(maxWidth: .infinity)
                        } else if m.mid {
                            Rectangle().fill(style.line).frame(height: 1.5)
                            side
                        }
                    }
                }
            case .console:
                VStack(alignment: .leading, spacing: m.unit * 0.075) {
                    if m.title {
                        HStack(spacing: m.text * 0.6) {
                            Text(verbatim: title).font(.system(size: m.text * 1.15, weight: .bold)).layoutPriority(1)
                            Line().stroke(style.line, style: StrokeStyle(lineWidth: 2, dash: [2, 4])).frame(height: 2)
                            Circle().fill(status?.color ?? style.ok).frame(width: m.text * 0.6)
                            Text(verbatim: status?.text ?? "ok").foregroundStyle(status?.color ?? style.ok).fixedSize()
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    console
                }
                .fontDesign(.monospaced)
            }
        }
    }
}

nonisolated struct Line: Shape {
    func path(in rect: CGRect) -> Path {
        Path { $0.move(to: CGPoint(x: 0, y: rect.midY)); $0.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)) }
    }
}

struct Header: View {
    let title: String
    let symbol: String
    var trailing: String?
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        if m.title {
            HStack(spacing: m.text * 0.5) {
                Image(systemName: symbol).foregroundStyle(style.accent)
                Text(verbatim: title).fontWeight(.semibold)
                Spacer(minLength: 0)
                if let trailing { Text(verbatim: trailing).font(.system(size: m.text * 0.92)).foregroundStyle(style.muted) }
            }
            .font(.system(size: m.text * 1.15))
        }
    }
}

/// Large value with a small unit.
struct Figure: View {
    let value: String
    var unit = ""
    let size: Double
    var weight = Font.Weight.bold

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: size * 0.08) {
            Text(verbatim: value).font(.system(size: size, weight: weight)).kerning(-size * 0.03)
            if !unit.isEmpty { Text(verbatim: unit).font(.system(size: max(size * 0.42, 8), weight: weight == .bold ? .semibold : weight)) }
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.4)
    }
}

/// Solid panel with the most important value.
struct Hero: View {
    let label: String
    let value: String
    var unit = ""
    var notes: [String] = []
    /// Dot beside the label.
    var status: Color?
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: m.text * 0.5) {
                Text(verbatim: label).fontWeight(.semibold)
                if let status { Spacer(minLength: 0); Circle().fill(status).frame(width: m.text * 0.75, height: m.text * 0.75) }
            }
            HStack(alignment: .bottom) {
                Figure(value: value, unit: unit, size: m.text * 4)
                Spacer(minLength: 0)
                if m.w > 2 {
                    VStack(alignment: .trailing, spacing: 0) { ForEach(notes, id: \.self) { Text(verbatim: $0) } }
                        .font(.system(size: m.text * 0.88)).opacity(0.8).padding(.bottom, m.text * 0.3)
                }
            }
        }
        .foregroundStyle(style.heroInk)
        .padding(.horizontal, m.text * 0.8)
        .padding(.vertical, m.text * 0.5)
        .background(style.hero, in: .rect(cornerRadius: m.unit * style.radius * 0.55))
    }
}

/// Large value of the Console look.
struct ConsoleFigure: View {
    let value: String
    let unit: String
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: m.text * 0.4) {
            Text(verbatim: value).font(.system(size: m.text * 3.3, weight: .bold)).kerning(-m.text * 0.15)
            Text(verbatim: unit).font(.system(size: m.text * 1.15)).foregroundStyle(style.muted)
        }
        .lineLimit(1).minimumScaleFactor(0.4)
    }
}

struct Caption: View {
    let left: String
    var right = ""
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        HStack {
            Text(verbatim: left).fontWeight(.semibold)
            Spacer(minLength: 0)
            Text(verbatim: right).font(.system(size: m.text * 0.88)).foregroundStyle(style.muted)
        }
    }
}

/// Labels below a chart.
struct Foot: View {
    let labels: [String]
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        HStack {
            ForEach(Array(labels.enumerated()), id: \.offset) { i, label in
                if i > 0 { Spacer(minLength: 0) }
                Text(verbatim: label)
            }
        }
        .font(.system(size: m.text * 0.88)).foregroundStyle(style.muted)
    }

    /// Time axis of the values collected so far.
    static func time(_ count: Int) -> [String] { ["−\(count) s", "−\(count / 2) s", String(localized: "now")] }
}

/// Two values below the chart of the Orbit look, or beside it in wide widgets.
struct Stats: View {
    let items: [(value: String, label: String)]
    var firstColor: Color?
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        let wide = Double(m.w) >= Double(m.h) * 1.3
        let layout = wide ? AnyLayout(VStackLayout(alignment: .leading, spacing: m.text * 0.7)) : AnyLayout(HStackLayout(spacing: m.text * 0.5))
        layout {
            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                if i > 0, !wide { Spacer(minLength: 0) }
                VStack(alignment: i > 0 && !wide ? .trailing : .leading, spacing: 0) {
                    Text(verbatim: item.value).font(.system(size: m.text * 1.25, weight: .bold)).foregroundStyle(i == 0 ? firstColor ?? style.ink : style.ink)
                    Text(verbatim: item.label).font(.system(size: m.text * 0.9)).foregroundStyle(style.muted)
                }
            }
        }
        .minimumScaleFactor(0.6)
    }
}

struct Legend: View {
    let items: [(color: Color, label: String, value: String)]
    @Environment(\.metrics) private var m

    var body: some View {
        VStack(spacing: m.text * 0.35) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(spacing: m.text * 0.6) {
                    Circle().fill(item.color).frame(width: m.text * 0.75, height: m.text * 0.75)
                    Text(verbatim: item.label).truncationMode(.middle)
                    Spacer(minLength: 0)
                    Text(verbatim: item.value).fontWeight(.semibold).fixedSize()
                }
            }
        }
    }
}

/// Lines of label and value with dotted rules.
struct KeyValues: View {
    let items: [(label: String, value: String)]
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        VStack(spacing: m.text * 0.3) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                Line().stroke(style.line, style: StrokeStyle(lineWidth: 2, dash: [2, 4])).frame(height: 2)
                HStack {
                    Text(verbatim: item.label).foregroundStyle(style.muted)
                    Spacer(minLength: 0)
                    Text(verbatim: item.value).fontWeight(.bold)
                }
            }
        }
    }
}

/// Rows of label, bar and value.
struct Meters: View {
    let items: [(label: String, share: Double, value: String, color: Color?)]
    var labelWidth = 4.0
    var valueWidth = 2.7
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        VStack(spacing: m.text * 0.3) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(spacing: m.text * 0.7) {
                    Text(verbatim: item.label).foregroundStyle(style.muted).frame(width: m.text * labelWidth, alignment: .leading)
                    Cells(value: item.share, count: 20, color: item.color)
                    Text(verbatim: item.value).fontWeight(.semibold).frame(width: m.text * valueWidth, alignment: .trailing)
                }
                .frame(maxHeight: .infinity)
            }
        }
    }
}

// MARK: - Charts

/// Bar made of blocks.
struct Cells: View {
    let value: Double
    var count = 32
    var color: Color?
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        Canvas { context, size in
            let step = size.width / Double(count), on = value.isFinite ? Int((min(max(value, 0), 1) * Double(count)).rounded()) : 0
            for i in 0..<count {
                let block = Path(CGRect(x: Double(i) * step, y: 0, width: max(step - 3, 1), height: size.height))
                context.fill(block, with: .color(i < on ? color ?? style.accent : style.track))
            }
        }
        .frame(height: m.unit * 0.075)
    }
}

/// Bars over time made of square blocks.
struct Blocks: View {
    let values: [Double]
    let rows: Int
    let columns: Int
    var maximum = 1.0
    var color: Color?
    /// Blocks that are lit even at 0.
    var least = 1
    @Environment(\.style) private var style

    var body: some View {
        Canvas { context, size in
            let w = size.width / Double(columns), h = size.height / Double(rows)
            let shown = values.suffix(columns), offset = columns - shown.count
            var on = Path(), off = Path()
            for column in 0..<columns {
                let value = column >= offset ? shown[shown.startIndex + column - offset] : 0
                let share = value / max(maximum, .leastNonzeroMagnitude)
                let level = column < offset ? 0 : share.isFinite ? max(Int((min(max(share, 0), 1) * Double(rows)).rounded(.up)), least) : least
                for row in 0..<rows {
                    let block = CGRect(x: Double(column) * w, y: size.height - Double(row + 1) * h, width: w * 0.8, height: h * 0.8)
                    if row < level { on.addRect(block) } else { off.addRect(block) }
                }
            }
            context.fill(off, with: .color(style.track.opacity(0.6)))
            context.fill(on, with: .color(color ?? style.accent))
        }
    }
}

/// Draws in a square of 200 × 200 units with the origin in the middle.
struct Orb: View {
    let draw: (inout GraphicsContext) -> Void

    var body: some View {
        Canvas { context, size in
            context.translateBy(x: size.width / 2, y: size.height / 2)
            let scale = min(size.width, size.height) / 200
            context.scaleBy(x: scale, y: scale)
            draw(&context)
        }
    }
}

extension GraphicsContext {
    /// `turn`: 0 is 12 o'clock, 1 a full circle.
    static func point(_ turn: Double, _ radius: Double) -> CGPoint {
        CGPoint(x: sin(turn * 2 * .pi) * radius, y: -cos(turn * 2 * .pi) * radius)
    }

    func arc(radius: Double, width: Double, from: Double = 0, length: Double, color: Color, round: Bool = false) {
        guard length > 0 else { return }
        let path = Path { $0.addArc(center: .zero, radius: radius, startAngle: .degrees(from * 360 - 90), endAngle: .degrees((from + min(length, 1)) * 360 - 90), clockwise: false) }
        stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: round ? .round : .butt))
    }

    func ray(_ turn: Double, from: Double, to: Double, width: Double, color: Color) {
        let path = Path { $0.move(to: Self.point(turn, from)); $0.addLine(to: Self.point(turn, to)) }
        stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    /// One ray per value, the newest at 12 o'clock.
    func rays(_ values: [Double], count: Int, maximum: Double, from: Double, length: Double, color: Color, width: Double = 2.2) {
        for (i, value) in values.suffix(count).enumerated() {
            let turn = Double(count - min(values.count, count) + i + 1) / Double(count)
            ray(turn, from: from, to: from + (length < 0 ? -1 : 1) * (2 + value / max(maximum, .leastNonzeroMagnitude) * abs(length)), width: width, color: color)
        }
    }

    func center(_ value: String, unit: String = "", note: String = "", size: Double = 30, y: Double = 0, style: Style, color: Color? = nil) {
        let number = Text(verbatim: value).font(.system(size: size, weight: .bold))
        let small = Text(verbatim: unit.isEmpty ? "" : " " + unit).font(.system(size: size * 0.42, weight: .semibold))
        let text = Text("\(number)\(small)")
        draw(text.foregroundStyle(color ?? style.ink), at: CGPoint(x: 0, y: y - (note.isEmpty ? 0 : 5)))
        if !note.isEmpty { draw(Text(verbatim: note).font(.system(size: 10)).foregroundStyle(style.muted), at: CGPoint(x: 0, y: y + size * 0.55 + 2)) }
    }
}
