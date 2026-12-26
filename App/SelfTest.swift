import GlasdeckKit
import SwiftUI

extension View {
    /// Lets the self-test find a control. Does nothing in release builds.
    @ViewBuilder func probe(_ name: String) -> some View {
        #if DEBUG
        onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { SelfTest.frames[name] = $0 }
        #else
        self
        #endif
    }
}

#if DEBUG
/// `Glasdeck --selftest` feeds simulated fingers into the app at the point where the panel
/// delivers them and checks how the real window reacts. Needs a dashboard display.
@MainActor
enum SelfTest {
    static var frames: [String: CGRect] = [:]
    static var taps = 0

    static func run(_ model: AppModel) {
        setvbuf(stdout, nil, _IOLBF, 0)
        Task {
            guard let size = model.target?.frame.size else { print("FAIL no dashboard display"); exit(1) }
            var failed = false
            @MainActor func check(_ name: String, _ ok: Bool) {
                print(ok ? "ok  " : "FAIL", name)
                failed = failed || !ok
            }
            func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
            @MainActor func fingers(_ points: [CGPoint]) {
                model.touch.receive(points.enumerated().map { Contact(id: $0, x: $1.x / (size.width - 1), y: $1.y / (size.height - 1)) })
            }
            @MainActor func tap(_ point: CGPoint) async {
                for _ in 0..<5 { fingers([point]); await wait(0.01) }
                fingers([])
                await wait(0.6)
            }
            @MainActor func swipe(from a: CGPoint, by dx: Double, lift: Bool = true) async {
                for i in 0...20 { fingers([CGPoint(x: a.x + dx * Double(i) / 20, y: a.y)]); await wait(0.01) }
                if lift { fingers([]); await wait(0.8) }
            }
            @MainActor func center(_ name: String) -> CGPoint { frames[name].map { CGPoint(x: $0.midX, y: $0.midY) } ?? .zero }

            await wait(1.5)
            let middle = CGPoint(x: size.width / 2, y: size.height / 3)
            let pointer = NSEvent.mouseLocation, frontmost = NSWorkspace.shared.frontmostApplication?.processIdentifier

            check("starts on page 1", model.page == 0)
            await tap(center("dot1"))
            check("tap on dot 2 opens page 2", model.page == 1)
            await swipe(from: middle, by: -600)
            check("swipe left opens page 3", model.page == 2)
            await tap(center("button"))
            check("tap presses the button once", taps == 1)
            await swipe(from: center("button"), by: 600)
            check("swipe that starts on the button turns the page", model.page == 1)
            check("and does not press the button", taps == 1)
            await swipe(from: middle, by: 60)
            check("short slow swipe stays", model.page == 1)
            await swipe(from: middle, by: 600)
            await swipe(from: middle, by: 600)
            check("swipe right stops at page 1", model.page == 0)
            await tap(center("dot2"))
            for _ in 0..<5 { fingers([center("button")]); await wait(0.01) }
            await wait(1.8)
            print("info after lost finger: taps \(taps), contacts \(model.touch.contacts.count)")
            check("lost finger is not a tap", taps == 1 && model.touch.contacts.isEmpty)
            for _ in 0..<5 { fingers([center("button")]); await wait(0.01) }
            model.showsDashboard = false
            await wait(0.5)
            check("hiding the dashboard releases the panel", model.touch.state == .stopped && !NSApp.windows.contains { $0 is DashboardPanel && $0.isVisible })
            model.showsDashboard = true
            await wait(0.8)
            check("showing it again seizes the panel", model.touch.state == .running)
            check("losing the panel is not a tap", taps == 1)
            await tap(center("button"))
            check("touch works again", taps == 2)
            await swipe(from: middle, by: 400, lift: false)
            await wait(1.8)
            check("lost finger during a swipe stays on the page", model.page == 2)
            fingers([middle, CGPoint(x: 100, y: 100)])
            check("second finger is seen", model.touch.contacts.count == 2)
            fingers([])
            await wait(0.3)
            // The user may be moving the mouse, so a difference is only reported.
            print("info pointer unchanged:", NSEvent.mouseLocation == pointer, "| focus unchanged:", NSWorkspace.shared.frontmostApplication?.processIdentifier == frontmost)

            check("settings are closed", model.visibleSettingsWindow == nil)
            for _ in 0..<90 { fingers([center("dot0")]); await wait(0.01) }
            fingers([])
            await wait(0.8)
            check("long press on the dots opens the settings", model.visibleSettingsWindow != nil)
            print("settings window:", model.visibleSettingsWindow ?? -1)
            check("and does not turn the page", model.page == 2)
            print("touch panel:", model.touch.state)
            if let shots = CommandLine.arguments.firstIndex(of: "--hold").map({ CommandLine.arguments[$0 + 1] }).flatMap(Double.init) {
                for page in model.pages.indices { model.go(to: page); await wait(shots) }
            }
            model.touch.stop()
            exit(failed ? 1 : 0)
        }
    }
}
#endif
