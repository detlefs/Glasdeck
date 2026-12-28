import GlasdeckKit
import SwiftUI

/// Contribution calendar of GitHub: one column per week, as many as fit, the current one on the right.
struct ContributionsWidget: View {
    let title: String, symbol: String, reading: Reading
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        VStack(alignment: .leading, spacing: m.gap) {
            Header(title: title, symbol: symbol, trailing: m.w > 3 ? String(localized: "\(reading.value) in 12 months") : reading.value)
            GeometryReader { space in grid(space.size) }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text("\(reading.value) in 12 months"))
    }

    private func grid(_ size: CGSize) -> some View {
        let all = Contribution.weeks(reading.days, firstWeekday: Calendar.autoupdatingCurrent.firstWeekday)
        let label = m.text * 1.25
        // Narrow widgets still show a quarter of a year.
        let pitch = max(min((size.height - label) / 7, size.width / 13), 1)
        let weeks = Array(all.suffix(max(Int(size.width / pitch), 1)))
        let side = pitch * 0.82, left = (size.width - Double(weeks.count) * pitch + pitch - side) / 2
        let today = reading.days.last?.day
        return Canvas { context, _ in
            var free = 0.0
            for (column, week) in weeks.enumerated() {
                let x = left + Double(column) * pitch
                // A month is named above the week with its first day.
                if let first = week.compactMap(\.self).first(where: { Contribution.calendar.component(.day, from: $0.day) == 1 }) {
                    let name = context.resolve(Text(verbatim: first.day.formatted(Self.month)).font(.system(size: m.text * 0.85)).foregroundStyle(style.muted))
                    let width = name.measure(in: size).width
                    if x >= free, x + width <= size.width {
                        context.draw(name, at: CGPoint(x: x, y: 0), anchor: .topLeading)
                        free = x + width + m.text * 0.5
                    }
                }
                for (row, day) in week.enumerated() {
                    guard let day else { continue }
                    let cell = Path(roundedRect: CGRect(x: x, y: label + Double(row) * pitch, width: side, height: side), cornerRadius: side * 0.22)
                    context.fill(cell, with: .color(day.level == 0 ? style.track : style.accent.opacity([0.35, 0.55, 0.78, 1][min(day.level, 4) - 1])))
                    if day.day == today { context.stroke(cell, with: .color(style.ink), lineWidth: max(side * 0.09, 1)) }
                }
            }
        }
    }

    private static let month: Date.FormatStyle = {
        var style = Date.FormatStyle().month(.abbreviated)
        style.timeZone = .gmt
        return style
    }()
}
