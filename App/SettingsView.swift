import GlasdeckKit
import IOKit.hid
import SwiftUI

/// Display and touch setup. Pages and widgets follow in milestone 3.
struct SettingsView: View {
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
            Section("Touch") { touch }
        }
        .formStyle(.grouped)
        .frame(minWidth: 480, minHeight: 420)
        .onAppear { diagonal = model.diagonalCorrection }
        .onChange(of: model.target?.id) { diagonal = model.diagonalCorrection }
    }

    @ViewBuilder private func details(_ display: ConnectedDisplay) -> some View {
        let mm = model.sizeMM(of: display), grid = model.grid(of: display)
        LabeledContent("Resolution", value: "\(Int(display.frame.width)) × \(Int(display.frame.height))")
        LabeledContent("Size", value: "\(Int(mm.width.rounded())) × \(Int(mm.height.rounded())) mm")
        TextField("Correct the diagonal (inches)", value: $diagonal, format: .number.precision(.fractionLength(0...2)), prompt: Text(PhysicalSize.diagonal(mm), format: .number.precision(.fractionLength(1))))
            .onSubmit {
                model.setDiagonal(diagonal)
                diagonal = model.diagonalCorrection
            }
        Slider(value: Binding(get: { model.cellMM }, set: { model.setCell($0) }), in: CellGrid.cellRange, step: 1) {
            Text("Cell size: \(Int(model.cellMM)) mm")
        }
        LabeledContent("Grid", value: "\(grid.columns) × \(grid.rows)")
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
            LabeledContent("Most fingers at once", value: model.touch.mostContacts, format: .number)
        default: EmptyView()
        }
        Text("Holding the page dots on the dashboard opens this window.").foregroundStyle(.secondary)
    }
}
