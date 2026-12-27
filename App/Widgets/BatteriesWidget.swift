import GlasdeckKit
import SwiftUI

/// Name and level of every battery, as a number or as a bar.
struct BatteriesWidget: View {
    let widget: Widget, title: String, batteries: [SystemSample.Battery]
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        if batteries.isEmpty {
            Unavailable(title: title, symbol: widget.kind.symbol, message: "No device reports a battery level.")
        } else {
            VStack(alignment: .leading, spacing: m.gap) {
                Header(title: title, symbol: widget.kind.symbol)
                ForEach(batteries.prefix(rowCount(m))) { row($0) }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    private func row(_ battery: SystemSample.Battery) -> some View {
        let color = battery.isLow && !battery.isCharging ? style.warning : battery.isCharging ? style.ok : nil
        let name = battery.kind == .mac ? String(localized: "This Mac") : battery.name
        return HStack(spacing: m.text * 0.6) {
            Image(systemName: battery.kind.symbol).foregroundStyle(style.accent).frame(width: m.text * 1.6)
            Text(verbatim: name).fontWeight(.semibold).frame(maxWidth: .infinity, alignment: .leading)
            if battery.isCharging { Image(systemName: "bolt.fill").foregroundStyle(style.ok) }
            if widget.options.showsBars {
                Cells(value: battery.level, count: m.w > 2 ? 20 : 10, color: color).frame(maxWidth: .infinity)
            } else {
                // Left, right and case of headphones, if they differ.
                if m.w > 3, Set(battery.parts.map(\.level)).count > 1 {
                    Text(verbatim: battery.parts.map { "\($0.label) \($0.level.percent)" }.joined(separator: " · ")).font(.system(size: m.text * 0.88)).foregroundStyle(style.muted).fixedSize()
                }
                Text(verbatim: battery.level.percent + " %").fontWeight(.bold).foregroundStyle(color ?? style.ink).fixedSize()
            }
        }
        .frame(height: m.unit * 0.33)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityValue(Text(verbatim: battery.level.percent + " %"))
    }
}

private extension SystemSample.Battery.Kind {
    var symbol: String {
        switch self {
        case .mac: "laptopcomputer"
        case .ups: "powerplug"
        case .keyboard: "keyboard"
        case .mouse: "computermouse"
        case .trackpad: "rectangle.and.hand.point.up.left"
        case .headphones: "headphones"
        case .gamepad: "gamecontroller"
        case .other: "battery.100percent"
        }
    }
}

private extension SystemSample.Battery.Part {
    var label: String {
        switch name {
        case "Left": String(localized: "L")
        case "Right": String(localized: "R")
        case "Case": String(localized: "Case")
        default: name
        }
    }
}
