import GlasdeckKit
import SwiftUI

@main
struct GlasdeckApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarExtra("Glasdeck", systemImage: "rectangle.split.3x1") {
            Button("Settings…") { delegate.model.openSettings() }
                .keyboardShortcut(",")
            Toggle("Show dashboard", isOn: Bindable(delegate.model).showsDashboard)
            if let update = delegate.model.update {
                Link("Version \(update.version) is available", destination: update.page)
            }
            Divider()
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

    /// Opening the app again from the Finder shows the settings; there is no Dock icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        model.openSettings()
        return false
    }
}
