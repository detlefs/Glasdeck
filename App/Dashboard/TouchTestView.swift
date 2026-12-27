import GlasdeckKit
import SwiftUI

/// Shows what the panel reports: every finger, the highest number at once, and how far a tap
/// lands from its target.
struct TouchTestView: View {
    let touch: TouchController
    let unit: Double
    let close: () -> Void
    @Environment(\.style) private var style
    @State private var taps = 0
    @State private var misses: [Double] = []
    /// Last tap on each cross, as shares of the display.
    @State private var hits: [Int: CGPoint] = [:]
    @State private var failed = false

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let targets = [0.05, 0.5, 0.95].flatMap { x in [0.12, 0.88].map { CGPoint(x: x * size.width, y: $0 * size.height) } }
            ZStack {
                Color.clear.contentShape(.rect)
                    .onTapGesture(coordinateSpace: .local) { point in
                        let distances = targets.map { hypot($0.x - point.x, $0.y - point.y) }
                        guard let i = distances.indices.min(by: { distances[$0] < distances[$1] }), distances[i] < unit else { return }
                        misses.append(distances[i])
                        hits[i] = CGPoint(x: point.x / size.width, y: point.y / size.height)
                    }
                ForEach(Array(targets.enumerated()), id: \.offset) { i, target in
                    Image(systemName: "plus.circle").font(.system(size: unit * 0.4, weight: .light)).foregroundStyle(hits[i] == nil ? style.ink : style.accent).position(target)
                }
                .allowsHitTesting(false)

                VStack(spacing: unit * 0.15) {
                    Text("Touch test").font(.system(size: unit * 0.3, weight: .bold))
                    Text(failed ? "The taps do not fit together. Tap the crosses again." : hits.count == targets.count ? "Calibrate moves all touches by the average miss." : "Tap all six crosses in their middle to calibrate the panel.").foregroundStyle(style.muted)
                    HStack(spacing: unit * 0.5) {
                        value(Text(touch.contacts.count, format: .number), "Fingers")
                        value(Text(touch.mostContacts, format: .number), "Most at once")
                        value(Text(misses.isEmpty ? "–" : (misses.reduce(0, +) / Double(misses.count)).formatted(.number.precision(.fractionLength(0))) + " pt"), "Average miss")
                    }
                    HStack(spacing: unit * 0.2) {
                        Button { taps += 1 } label: {
                            Text("Taps: \(taps)").frame(minWidth: unit * 2, minHeight: unit * 0.5)
                        }
                        .probe("button")
                        if hits.count == targets.count {
                            Button { calibrate(targets, size) } label: { Text("Calibrate").frame(minWidth: unit * 1.6, minHeight: unit * 0.5) }.probe("calibrate")
                        } else if touch.calibration != Calibration() {
                            Button { touch.calibrate(nil); reset() } label: { Text("Remove calibration").padding(.horizontal, unit * 0.2).frame(minHeight: unit * 0.5) }
                        }
                        Button(action: close) {
                            Text("Close").frame(minWidth: unit * 1.4, minHeight: unit * 0.5)
                        }
                        .probe("close")
                    }
                    .buttonStyle(TouchButtonStyle())
                }
                .font(.system(size: unit * 0.17).monospacedDigit())
                .padding(unit * 0.25)
                .surface(style, in: .rect(cornerRadius: unit * style.radius))

                ForEach(touch.contacts, id: \.id) { contact in
                    Circle().stroke(style.accent, lineWidth: 4).frame(width: unit, height: unit).position(contact.point)
                }
                .allowsHitTesting(false)
            }
            #if DEBUG
            .onChange(of: taps) { SelfTest.taps = taps }
            #endif
        }
    }

    private func calibrate(_ targets: [CGPoint], _ size: CGSize) {
        let taps = hits.map { (measured: $0.value, target: CGPoint(x: targets[$0.key].x / size.width, y: targets[$0.key].y / size.height)) }
        let new = touch.calibration.improved(by: taps)
        if let new { touch.calibrate(new) }
        reset()
        failed = new == nil
    }

    private func reset() {
        hits = [:]
        misses = []
        failed = false
    }

    private func value(_ number: Text, _ label: LocalizedStringKey) -> some View {
        VStack(spacing: 0) {
            number.font(.system(size: unit * 0.42, weight: .bold).monospacedDigit())
            Text(label).foregroundStyle(style.muted)
        }
    }
}
