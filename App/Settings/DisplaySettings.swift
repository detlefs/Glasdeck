import GlasdeckKit
import IOKit.hid
import ServiceManagement
import SwiftUI

struct DisplaySettings: View {
    let model: AppModel
    @State private var diagonal: Double?

    var body: some View {
        Form {
            Section("Display") {
                Picker("Dashboard on", selection: Binding(get: { model.chosenDisplay }, set: { model.choose($0) })) {
                    Text("Automatic").tag(String?.none)
                    ForEach(model.candidates) { Text($0.name).tag(Optional($0.id)) }
                    if let chosen = model.chosenDisplay, !model.candidates.contains(where: { $0.id == chosen }) {
                        Text("Not connected").tag(Optional(chosen))
                    }
                }
                if let display = model.target {
                    details(display)
                } else {
                    Text("No touch display found. Connect one or choose a display above. The main display is not available, because the dashboard would cover it.")
                        .foregroundStyle(.secondary)
                }
                Toggle("Show dashboard", isOn: Bindable(model).showsDashboard)
            }
            Section("Night") { night }
            Section("Touch") { touch }
            Section("General") { GeneralSettings(update: model.update) }
        }
        .formStyle(.grouped)
        .onAppear { diagonal = model.diagonalCorrection }
        .onChange(of: model.target?.id) { diagonal = model.diagonalCorrection }
    }

    @ViewBuilder private func details(_ display: ConnectedDisplay) -> some View {
        let mm = model.sizeMM(of: display), grid = model.grid
        LabeledContent("Resolution", value: "\(Int(display.frame.width)) × \(Int(display.frame.height))")
        LabeledContent("Size", value: "\(Int(mm.width.rounded())) × \(Int(mm.height.rounded())) mm")
        TextField("Correct the diagonal (inches)", value: $diagonal, format: .number.precision(.fractionLength(0...2)), prompt: Text(PhysicalSize.diagonal(mm), format: .number.precision(.fractionLength(1))))
            .onSubmit {
                model.setDiagonal(diagonal)
                diagonal = model.diagonalCorrection
            }
        Picker("Cell size", selection: model.gridBinding(\.cell)) {
            // Sizes that divide common displays without a remainder, plus one from an imported profile.
            ForEach(Set([20, 30, 40, 60, 80, 120, model.profile.cell]).sorted(), id: \.self) { Text("\(Int($0)) px").tag($0) }
        }
        LabeledContent("Grid", value: "\(grid.columns) × \(grid.rows)")
    }

    @ViewBuilder private var night: some View {
        Toggle("Dim at night", isOn: model.binding(\.night.isOn))
        if model.profile.night.isOn {
            DatePicker("From", selection: time(\.night.start), displayedComponents: .hourAndMinute)
            DatePicker("Until", selection: time(\.night.end), displayedComponents: .hourAndMinute)
            Slider(value: model.binding(\.night.strength), in: Night.strengthRange, step: 0.05) {
                Text("Strength \(model.profile.night.strength.percent) %")
            } onEditingChanged: { model.showsNight = $0 }
            Text("The display shows the strength while you move the slider.").foregroundStyle(.secondary)
        }
    }

    /// Minutes since midnight as a time of today.
    private func time(_ path: WritableKeyPath<Profile, Int>) -> Binding<Date> {
        let minutes = model.binding(path), calendar = Calendar.autoupdatingCurrent
        return Binding {
            calendar.date(bySettingHour: minutes.wrappedValue / 60, minute: minutes.wrappedValue % 60, second: 0, of: .now) ?? .now
        } set: {
            minutes.wrappedValue = calendar.component(.hour, from: $0) * 60 + calendar.component(.minute, from: $0)
        }
    }

    /// Two panels with the same controller look alike, so the user shows which one belongs to the display.
    @ViewBuilder private var assignment: some View {
        let touch = model.touch
        if touch.isAssigning {
            LabeledContent { Button("Cancel") { touch.assign(false) } } label: { Text("Touch \(model.target?.name ?? "") now.").fontWeight(.semibold) }
        } else if touch.panels.count > 1 || touch.panel != nil {
            LabeledContent("Touch panel") {
                if touch.panel != nil { Button("Use every panel") { touch.assign(to: nil) } }
                Button("Assign …") { touch.assign(true) }
            }
            if let panel = touch.panel {
                Text(touch.panels.contains(panel) ? "Only the assigned touch panel controls this dashboard." : "The assigned touch panel is not at its USB port. Until it is back, every panel controls this dashboard.").foregroundStyle(.secondary)
            } else {
                Text("Several touch panels are connected, and all of them control this dashboard. Assign the one of this display.").foregroundStyle(.orange)
            }
        }
    }

    @ViewBuilder private var touch: some View {
        LabeledContent("Status") {
            switch model.touch.state {
            case .stopped: Text("Off")
            case .waiting: Text("No touch panel found")
            case .needsPermission: Text("Permission missing")
            case .needsRelaunch: Text("Restart required")
            case .busy: Text("In use by another program")
            case .running: Text("Ready")
            case let .failed(code): Text("Error \(String(UInt32(bitPattern: code), radix: 16))")
            }
        }
        switch model.touch.state {
        case .needsPermission:
            Text("Glasdeck needs Input Monitoring to read the touch panel. Without it, macOS moves the mouse pointer instead.")
                .foregroundStyle(.secondary)
            Button("Open System Settings") {
                IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
            }
        case .needsRelaunch:
            Text("The permission takes effect after a restart of Glasdeck.").foregroundStyle(.secondary)
        case .busy:
            Text("Quit other programs that use the panel, for example Fremkit, Dashledge or iCUE.").foregroundStyle(.secondary)
        case .running:
            assignment
            LabeledContent("Most fingers at once", value: model.touch.mostContacts, format: .number)
            Toggle("Show touch test on the display", isOn: Bindable(model).showsTouchTest)
        default: EmptyView()
        }
        Text("Holding the page dots on the dashboard opens this window.").foregroundStyle(.secondary)
    }
}

private struct GeneralSettings: View {
    let update: Release?
    @AppStorage("checksForUpdates") private var checksForUpdates = true
    @State private var startsAtLogin = SMAppService.mainApp.status == .enabled
    @State private var failure: String?
    // Only the own domain; the standard lookup would return the languages of the system.
    @State private var language = (UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?["AppleLanguages"] as? [String])?.first ?? ""
    @State private var languageChanged = false

    var body: some View {
        Picker("Language", selection: $language) {
            Text("Like the system").tag("")
            ForEach(Bundle.main.localizations.filter { $0 != "Base" }.sorted(), id: \.self) { code in
                Text(verbatim: Locale(identifier: code).localizedString(forLanguageCode: code)?.capitalized ?? code).tag(code)
            }
        }
        .onChange(of: language) {
            UserDefaults.standard.set(language.isEmpty ? nil : [language], forKey: "AppleLanguages")
            languageChanged = true
        }
        if languageChanged { Text("The language changes after a restart of Glasdeck.").foregroundStyle(.secondary) }
        Toggle("Start at login", isOn: Binding(get: { startsAtLogin }, set: setLogin))
        if let failure { Text(verbatim: failure).foregroundStyle(.orange) }
        Toggle("Tell me about new versions", isOn: $checksForUpdates)
        if let update { Link("Version \(update.version) is available", destination: update.page) }
        LabeledContent("Crash reports") {
            Button("Show in Finder") { NSWorkspace.shared.open(.libraryDirectory.appending(path: "Logs/DiagnosticReports")) }
        }
        Text("macOS saves crash reports on this Mac only. You decide whether you attach one to an issue on GitHub.").foregroundStyle(.secondary)
    }

    private func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            failure = nil
        } catch { failure = error.localizedDescription }
        startsAtLogin = SMAppService.mainApp.status == .enabled
    }
}
