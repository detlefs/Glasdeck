import SwiftUI

/// Clock in the looks of the prototype. `w` and `h` are the size in cells.
struct ClockView: View {
    let widget: ClockWidget
    let w: Int
    let h: Int
    let unit: Double

    private var text: Double { unit * 0.145 }

    var body: some View {
        TimelineView(.periodic(from: .init(timeIntervalSinceReferenceDate: 0), by: widget.seconds ? 1 : 60)) { context in
            let now = context.date
            Group {
                if h == 1 {
                    strip(now)
                } else {
                    switch widget.look {
                    case .family: family(now)
                    case .orbit: orbit(now)
                    case .console: console(now)
                    }
                }
            }
            .font(.system(size: text).monospacedDigit())
            .lineLimit(1)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(now, format: .dateTime.hour().minute().weekday(.wide).day().month(.wide)))
        }
    }

    // MARK: - Texts

    private func time(_ now: Date) -> Text {
        Text(now, format: widget.seconds ? .dateTime.hour().minute().second() : .dateTime.hour().minute())
    }

    private func date(_ now: Date) -> String {
        now.formatted(w < 4 ? .dateTime.weekday(.abbreviated).day().month(.abbreviated) : .dateTime.weekday(.wide).day().month(.wide))
    }

    private func week(_ now: Date) -> Text {
        Text("Week \(Calendar.autoupdatingCurrent.component(.weekOfYear, from: now))")
    }

    /// Share of the day that has passed.
    private func day(_ now: Date) -> Double {
        now.timeIntervalSince(Calendar.autoupdatingCurrent.startOfDay(for: now)) / 86400
    }

    /// As large as the space allows.
    private func big(_ now: Date, weight: Font.Weight = .bold, design: Font.Design = .default) -> some View {
        time(now)
            .font(.system(size: unit * CGFloat(h), weight: weight, design: design).monospacedDigit())
            .minimumScaleFactor(0.02)
            .kerning(-unit * 0.01)
    }

    // MARK: - Looks

    private func strip(_ now: Date) -> some View {
        HStack(spacing: text * 0.9) {
            if widget.date, w > 2 {
                Text(now, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated)).fontWeight(.semibold)
                Cells(value: day(now), count: 20, height: unit * 0.075)
            }
            time(now).font(.system(size: unit * 0.36, weight: .semibold).monospacedDigit()).minimumScaleFactor(0.3)
        }
    }

    private func family(_ now: Date) -> some View {
        VStack(spacing: unit * 0.09) {
            big(now)
                .foregroundStyle(Theme.heroInk)
                .padding(.horizontal, unit * 0.14)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.hero, in: .rect(cornerRadius: unit * 0.14))
            if widget.date {
                HStack {
                    Text(date(now)).fontWeight(.semibold)
                    Spacer(minLength: 0)
                    week(now).foregroundStyle(Theme.muted)
                }
            }
            if h > 2 {
                HStack {
                    Text("Day").fontWeight(.semibold)
                    Spacer(minLength: 0)
                    Text(day(now), format: .percent.precision(.fractionLength(0))).foregroundStyle(Theme.muted)
                }
                Cells(value: day(now), count: 24, height: unit * 0.075)
            }
        }
    }

    @ViewBuilder private func orbit(_ now: Date) -> some View {
        let wide = Double(w) >= Double(h) * 1.3
        let hasText = (widget.digital || widget.date) && (wide || h > 2)
        let layout = wide ? AnyLayout(HStackLayout(spacing: unit * 0.25)) : AnyLayout(VStackLayout(spacing: unit * 0.12))
        layout {
            Dial(now: now, seconds: widget.seconds).aspectRatio(1, contentMode: .fit).frame(maxWidth: .infinity)
            if hasText {
                if !wide { Rectangle().fill(Theme.line).frame(height: 1.5) }
                let stats = wide ? AnyLayout(VStackLayout(alignment: .leading, spacing: unit * 0.12)) : AnyLayout(HStackLayout(spacing: unit * 0.1))
                stats {
                    if widget.digital { stat(time(now), Text("Local time")) }
                    if widget.digital, widget.date, !wide { Spacer(minLength: 0) }
                    if widget.date { stat(Text(now, format: .dateTime.day().month(.abbreviated)), Text(now, format: .dateTime.weekday(.wide))) }
                }
            }
        }
    }

    private func stat(_ value: Text, _ label: Text) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            value.font(.system(size: text * (h > 3 ? 1.7 : 1.3), weight: .bold).monospacedDigit())
            label.font(.system(size: text * 0.9)).foregroundStyle(Theme.muted)
        }
        .fixedSize()
    }

    private func console(_ now: Date) -> some View {
        VStack(alignment: .leading, spacing: unit * 0.075) {
            if h > 2 {
                HStack {
                    Text("clock").fontWeight(.bold)
                    Rectangle().fill(Theme.line).frame(height: 2)
                    Circle().fill(Theme.ok).frame(width: text * 0.6, height: text * 0.6)
                    Text(verbatim: TimeZone.autoupdatingCurrent.abbreviation(for: now)?.lowercased() ?? "").foregroundStyle(Theme.ok)
                }
            }
            big(now, design: .monospaced).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            if widget.date {
                HStack(spacing: 0) {
                    Text(verbatim: date(now).lowercased())
                    if w >= 4 { Text(verbatim: " · "); week(now).textCase(.lowercase) }
                }
                .foregroundStyle(Theme.muted)
            }
            Cells(value: day(now), count: 24, height: unit * 0.075)
            if h > 2 {
                HStack { Text(verbatim: "00:00"); Spacer(); Text(verbatim: "12:00"); Spacer(); Text(verbatim: "24:00") }
                    .font(.system(size: text * 0.88)).foregroundStyle(Theme.muted)
            }
        }
        .fontDesign(.monospaced)
    }
}

/// Progress bar made of blocks.
struct Cells: View {
    let value: Double
    let count: Int
    let height: Double

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<count, id: \.self) { i in
                Rectangle().fill(Double(i) < (value * Double(count)).rounded() ? Theme.accent : Theme.track)
            }
        }
        .frame(height: height)
    }
}

private struct Dial: View {
    let now: Date
    let seconds: Bool

    var body: some View {
        Canvas { context, size in
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: min(size.width, size.height) / 200, y: min(size.width, size.height) / 200)
            let parts = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute, .second], from: now)
            let second = Double(parts.second ?? 0), minute = Double(parts.minute ?? 0), hour = Double((parts.hour ?? 0) % 12) + minute / 60

            /// `turn`: 0 is 12 o'clock, 1 a full circle.
            func point(_ turn: Double, _ r: Double) -> CGPoint {
                CGPoint(x: sin(turn * 2 * .pi) * r, y: -cos(turn * 2 * .pi) * r)
            }
            func line(_ turn: Double, from: Double, to: Double, width: Double, color: Color) {
                let path = Path { $0.move(to: point(turn, from)); $0.addLine(to: point(turn, to)) }
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            for i in 0..<60 { line(Double(i) / 60, from: 95, to: i % 5 == 0 ? 84 : 93, width: 2.2, color: Theme.muted) }
            if seconds {
                let arc = Path { $0.addArc(center: .zero, radius: 78, startAngle: .degrees(-90), endAngle: .degrees(second * 6 - 90), clockwise: false) }
                context.stroke(arc, with: .color(Theme.accent), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            }
            line(hour / 12, from: -10, to: 46, width: 8, color: Theme.ink)
            line(minute / 60, from: -10, to: 70, width: 6, color: Theme.ink)
            if seconds { line(second / 60, from: -10, to: 76, width: 2.5, color: Theme.accent) }
            context.fill(Path(ellipseIn: CGRect(x: -6, y: -6, width: 12, height: 12)), with: .color(Theme.accent))
        }
    }
}
