import GlasdeckKit
import os
import SwiftUI

@main
struct GlasdeckApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarExtra("Glasdeck", image: "MenuBarIcon") {
            Button("Settings…") { delegate.model.openSettings() }
                .keyboardShortcut(",")
            Toggle("Show dashboard", isOn: Bindable(delegate.model).showsDashboard)
            if let update = delegate.model.update {
                Link("Version \(update.version) is available", destination: update.page)
            }
            Divider()
            Button("About Glasdeck…") { delegate.showAbout() }
            Button("Quit Glasdeck") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    #if DEBUG
    /// The self-test must not touch the profile of the user.
    let model = AppModel(storage: CommandLine.arguments.contains("--selftest") ? ProfileStorage(folder: .temporaryDirectory.appending(path: "glasdeck-selftest-\(UUID().uuidString)")) : .standard)
    #else
    let model = AppModel()
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.start()
        #if DEBUG
        if CommandLine.arguments.contains("--selftest") { SelfTest.run(model) }
        #endif
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.flush()
        model.touch.stop()
    }

    /// The standard panel of macOS; its text area carries the licenses of adopted code.
    func showAbout() {
        let small = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        let credits = NSMutableAttributedString(string: "github.com/detlefs/Glasdeck", attributes: [.link: URL(string: "https://github.com/detlefs/Glasdeck")!, .font: small])
        if let file = Bundle.main.url(forResource: "THIRD_PARTY_NOTICES", withExtension: "md") {
            do {
                let notices = try String(contentsOf: file, encoding: .utf8).replacing(#/(?m)^#+ /#, with: "")
                credits.append(NSAttributedString(string: "\n\n" + notices, attributes: [.font: small, .foregroundColor: NSColor.secondaryLabelColor]))
            } catch {
                Logger(subsystem: "de.feltedred.glasdeck", category: "app").error("cannot read the notices: \(error.localizedDescription, privacy: .public)")
            }
        }
        NSApp.activate()
        var options: [NSApplication.AboutPanelOptionKey: Any] = [.credits: credits]
        // Read from the bundle: the icon cache of macOS can hold a placeholder for some sizes.
        if let icon = NSImage(named: "AppIcon") { options[.applicationIcon] = icon }
        NSApp.orderFrontStandardAboutPanel(options: options)
    }

    /// Opening the app again from the Finder shows the settings; there is no Dock icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        model.openSettings()
        return false
    }
}
