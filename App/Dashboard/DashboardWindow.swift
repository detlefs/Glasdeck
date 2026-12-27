import AppKit
import SwiftUI

/// Borderless window that covers the touch display. It never becomes key, so a tap leaves the
/// focus in the app the user is working in.
final class DashboardPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// AppKit draws Liquid Glass dull, without refraction and edge light, in windows that are not active.
    /// Private method: there is no public one, and if it ever goes away the glass is only dull again.
    @objc(_hasActiveAppearance) private func hasActiveAppearance() -> Bool { true }
}

/// The panel is never key, so the first tap has to count.
private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class DashboardWindow {
    let panel: DashboardPanel

    init(model: AppModel) {
        panel = DashboardPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .statusBar // above the menu bar of the display
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.canHide = false
        panel.isMovable = false
        panel.isReleasedWhenClosed = false
        panel.hasShadow = false
        panel.backgroundColor = .black
        panel.animationBehavior = .none
        let view = FirstMouseHostingView(rootView: DashboardView(model: model))
        view.sizingOptions = []
        panel.contentView = view
    }

    func show(on display: ConnectedDisplay) {
        panel.setFrame(display.frame, display: true)
        panel.orderFrontRegardless()
    }

    func hide() { panel.orderOut(nil) }
}
