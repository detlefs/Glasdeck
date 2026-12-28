import GlasdeckKit
import SwiftUI

/// A widget the user has put together from values.
struct BuilderWidget: View {
    let widget: Widget, title: String, feed: ValueFeed
    @Environment(\.metrics) private var m

    var body: some View {
        let parts = widget.options.parts, symbol = widget.kind.symbol
        if parts.isEmpty {
            Unavailable(title: title, symbol: symbol, message: "Add a value in the settings.")
        } else {
            VStack(alignment: .leading, spacing: m.gap) {
                if m.h > 1 { Header(title: title, symbol: symbol) }
                // Side by side in wide widgets, one below the other in the others.
                if m.h == 1 || parts.count > 1 && Double(m.w) >= Double(m.h) * 1.8 {
                    HStack(spacing: m.unit * 0.2) { ForEach(parts) { PartView(part: $0, feed: feed, isTile: m.h > 1).frame(maxWidth: .infinity) } }
                        .frame(maxHeight: .infinity)
                } else {
                    VStack(spacing: m.gap) { ForEach(parts) { PartView(part: $0, feed: feed, isTile: parts.count == 1) } }
                        .frame(maxHeight: .infinity, alignment: .top)
                }
            }
            .clipped()
        }
    }
}

private struct PartView: View {
    let part: BuilderPart, feed: ValueFeed
    /// Has a large area for itself; otherwise it is a line among others.
    let isTile: Bool
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        let state = feed.state(part.source), history = feed.histories[part.source] ?? []
        let number = if case let .ready(value) = state { value.number } else { Double?.none }
        let unit = if case let .ready(value) = state, part.unit.isEmpty { value.unit } else { part.unit }
        let color = number.map(part.warns) == true ? style.warning : style.accent
        let range = part.scale(part.style == .chart ? history : number.map { [$0] } ?? [], unit: unit)
        let share = number.map { min(max(($0 - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1) } ?? 0
        let shown = text(state, unit: unit), ink = number.map(part.warns) == true ? style.warning : style.ink
        Group {
            switch part.style {
            case .ring where isTile || m.h > 1:
                VStack(spacing: m.text * 0.3) {
                    Orb { c in
                        c.arc(radius: 84, width: 20, length: 1, color: style.track)
                        c.arc(radius: 84, width: 20, length: share, color: color, round: true)
                        c.center(shown.value, unit: shown.unit, size: shown.value.count > 4 ? 32 : 46, style: style, color: ink)
                    }
                    .aspectRatio(1, contentMode: .fit)
                    if !label.isEmpty { Text(verbatim: label).foregroundStyle(style.muted) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .chart where isTile || m.h > 1:
                VStack(alignment: .leading, spacing: m.text * 0.3) {
                    line(shown, ink)
                    GeometryReader { space in
                        let block = m.unit * 0.1
                        Blocks(values: history.map { max($0 - range.lowerBound, 0) }, rows: max(Int(space.size.height / block), 1),
                               columns: min(max(Int(space.size.width / block), 1), ValueFeed.historyLength), maximum: range.upperBound - range.lowerBound, color: color)
                    }
                }
                .frame(maxHeight: .infinity)
            default:
                if isTile {
                    VStack(alignment: .leading, spacing: m.text * 0.3) {
                        if !label.isEmpty { Text(verbatim: label).foregroundStyle(style.muted) }
                        Figure(value: shown.value, unit: shown.unit, size: m.text * (m.mid ? 4.5 : 3)).foregroundStyle(ink)
                        if part.style != .number { Cells(value: share, count: 24, color: color) }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                } else if part.style == .number {
                    line(shown, ink)
                } else {
                    VStack(spacing: m.text * 0.25) { line(shown, ink); Cells(value: share, count: 32, color: color) }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityValue(Text(verbatim: shown.unit.isEmpty ? shown.value : shown.value + " " + shown.unit))
    }

    private var label: String { part.label.isEmpty && part.source.kind == .system ? part.source.system.name : part.label }

    private func line(_ shown: (value: String, unit: String), _ color: Color) -> some View {
        HStack(spacing: m.text * 0.5) {
            Text(verbatim: label).foregroundStyle(style.muted)
            Spacer(minLength: 0)
            Figure(value: shown.value, unit: shown.unit, size: m.text * 1.5).foregroundStyle(color).layoutPriority(1)
        }
    }

    private func text(_ state: ValueFeed.State, unit: String) -> (value: String, unit: String) {
        switch state {
        case .loading: ("…", "")
        case .failed: ("–", "")
        case .notSetUp: ("?", "")
        case .notAllowed: (String(localized: "Allow in the settings"), "")
        case let .ready(value): value.text(for: part, unit: unit)
        }
    }
}

extension Value {
    /// Data sizes choose their unit themselves.
    func text(for part: BuilderPart, unit: String) -> (value: String, unit: String) {
        guard let number else { return (text, "") }
        return switch unit {
        case "B": amount(number)
        case "B/s": amount(number, perSecond: true)
        default: (number.text(part.decimals), unit)
        }
    }
}

extension SystemValue {
    var name: String {
        switch self {
        case .cpu: "CPU"
        case .gpu: "GPU"
        case .memory: String(localized: "Memory")
        case .pressure: String(localized: "Memory pressure")
        case .swap: String(localized: "Swap")
        case .diskUsed: String(localized: "Disk used")
        case .diskFree: String(localized: "Disk free")
        case .received: String(localized: "Download")
        case .sent: String(localized: "Upload")
        case .cpuTemperature: String(localized: "CPU temperature")
        case .gpuTemperature: String(localized: "GPU temperature")
        case .ssdTemperature: String(localized: "SSD temperature")
        case .processes: String(localized: "Processes")
        case .battery: String(localized: "Battery")
        }
    }
}
