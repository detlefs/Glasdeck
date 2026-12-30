import AppKit
import GlasdeckKit

/// Reads and presses the menu of the Radio Paradise app, which offers no other way in. It works
/// while the menu is closed and needs the permission for Accessibility, like hotkeys.
nonisolated struct RadioParadiseApp {
    static let identifier = "dev.rybr.radioparadise"
    private static let selectChannel = "selectChannel:"

    struct Reading: Sendable {
        /// "Artist - Title", as in the menu bar.
        let label: String
        let channel: String
        let isPlaying: Bool
    }

    private let menu: AXUIElement

    init?() {
        guard AXIsProcessTrusted(), let app = NSRunningApplication.runningApplications(withBundleIdentifier: Self.identifier).first else { return nil }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 2)
        guard let bar = Self.value(element, kAXExtrasMenuBarAttribute), CFGetTypeID(bar) == AXUIElementGetTypeID() else { return nil }
        menu = bar as! AXUIElement
    }

    func read() -> Reading? {
        let all = elements
        guard let label = all.first(where: { Self.text($0, kAXRoleAttribute) == kAXMenuBarItemRole }).flatMap({ Self.text($0, kAXTitleAttribute) }), let button = Self.playButton(all) else { return nil }
        return Reading(label: label, channel: Self.channels(all).first(where: \.isChosen)?.name ?? "", isPlaying: Self.text(button, kAXDescriptionAttribute) == "pause")
    }

    func playPause() -> Bool { Self.playButton(elements).map(Self.press) ?? false }

    /// - Parameter step: 1 for the next channel, -1 for the previous one.
    func changeChannel(by step: Int) -> Bool {
        let channels = Self.channels(elements)
        guard let index = channels.firstIndex(where: \.isChosen) else { return false }
        return Self.press(channels[(index + step + channels.count) % channels.count].element)
    }

    // MARK: - Accessibility

    /// The menu with everything below it; it is about 25 elements large.
    private var elements: [AXUIElement] {
        func below(_ element: AXUIElement, _ depth: Int) -> [AXUIElement] {
            [element] + (depth == 0 ? [] : (Self.value(element, kAXChildrenAttribute) as? [AXUIElement] ?? []).flatMap { below($0, depth - 1) })
        }
        return below(menu, 6)
    }

    private static func playButton(_ all: [AXUIElement]) -> AXUIElement? { all.first { text($0, kAXRoleAttribute) == kAXButtonRole && ["play", "pause"].contains(text($0, kAXDescriptionAttribute)) } }

    private static func channels(_ all: [AXUIElement]) -> [(name: String, isChosen: Bool, element: AXUIElement)] {
        all.filter { text($0, kAXIdentifierAttribute) == selectChannel }.map { (text($0, kAXTitleAttribute) ?? "", text($0, kAXMenuItemMarkCharAttribute)?.isEmpty == false, $0) }
    }

    private static func press(_ element: AXUIElement) -> Bool { AXUIElementPerformAction(element, kAXPressAction as CFString) == .success }

    private static func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }

    private static func text(_ element: AXUIElement, _ attribute: String) -> String? { value(element, attribute) as? String }
}
