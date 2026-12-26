import GlasdeckKit
import SwiftUI

/// Shows what the panel reports: every finger, the highest number at once, and how far a tap
/// lands from its target.
struct TouchTestView: View {
    let touch: TouchController
    let unit: Double
    @State private var taps = 0
    @State private var misses: [Double] = []

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let targets = [0.05, 0.5, 0.95].flatMap { x in [0.12, 0.88].map { CGPoint(x: x * size.width, y: $0 * size.height) } }
            ZStack {
                Color.clear.contentShape(.rect)
                    .onTapGesture(coordinateSpace: .local) { point in
                        guard let miss = targets.map({ hypot($0.x - point.x, $0.y - point.y) }).min(), miss < unit else { return }
                        misses.append(miss)
                    }
                ForEach(Array(targets.enumerated()), id: \.offset) { _, target in
                    Image(systemName: "plus.circle").font(.system(size: unit * 0.4, weight: .light)).position(target)
                }
                .allowsHitTesting(false)

                VStack(spacing: unit * 0.15) {
                    Text("Touch test").font(.system(size: unit * 0.3, weight: .bold))
                    Text("Put several fingers on the display, then tap the crosses.").foregroundStyle(Theme.muted)
                    HStack(spacing: unit * 0.5) {
                        value(Text(touch.contacts.count, format: .number), "Fingers")
                        value(Text(touch.mostContacts, format: .number), "Most at once")
                        value(Text(misses.isEmpty ? "–" : (misses.reduce(0, +) / Double(misses.count)).formatted(.number.precision(.fractionLength(0))) + " pt"), "Average miss")
                    }
                    Button { taps += 1 } label: {
                        Text("Taps: \(taps)").frame(minWidth: unit * 2.2, minHeight: unit * 0.5)
                    }
                    .buttonStyle(TouchButtonStyle())
                    .probe("button")
                }
                .font(.system(size: unit * 0.17).monospacedDigit())
                .padding(unit * 0.25)
                .glassEffect(.clear.tint(Theme.glassTint), in: .rect(cornerRadius: unit * 0.25))

                ForEach(touch.contacts, id: \.id) { contact in
                    Circle().stroke(Theme.accent, lineWidth: 4).frame(width: unit, height: unit).position(contact.point)
                }
                .allowsHitTesting(false)
            }
            #if DEBUG
            .onChange(of: taps) { SelfTest.taps = taps }
            #endif
        }
    }

    private func value(_ number: Text, _ label: LocalizedStringKey) -> some View {
        VStack(spacing: 0) {
            number.font(.system(size: unit * 0.42, weight: .bold).monospacedDigit())
            Text(label).foregroundStyle(Theme.muted)
        }
    }
}
