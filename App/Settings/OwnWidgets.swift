import AppKit
import GlasdeckKit
import SwiftUI

/// The values of a builder widget.
struct PartsInspector: View {
    let model: AppModel
    @Binding var parts: [BuilderPart]

    var body: some View {
        ForEach(Array(parts.enumerated()), id: \.element.id) { index, part in
            Section {
                PartEditor(model: model, part: Binding { parts.first { $0.id == part.id } ?? part } set: { new in
                    if let i = parts.firstIndex(where: { $0.id == part.id }) { parts[i] = new.checked }
                })
                HStack {
                    Button("Move up", systemImage: "arrow.up") { parts.swapAt(index, index - 1) }.disabled(index == 0)
                    Button("Move down", systemImage: "arrow.down") { parts.swapAt(index, index + 1) }.disabled(index == parts.count - 1)
                    Spacer()
                    Button("Remove value", role: .destructive) { parts.removeAll { $0.id == part.id } }
                }
                .labelStyle(.iconOnly)
            } header: { Text("Value \(index + 1)") }
        }
        Section {
            Button("Add value") { parts.append(BuilderPart()) }.disabled(parts.count >= ProfileFile.maxParts)
            Text("Wide widgets show their values side by side, others one below the other.").foregroundStyle(.secondary)
        }
    }
}

private struct PartEditor: View {
    let model: AppModel
    @Binding var part: BuilderPart
    @State private var found: [(path: String, value: Value)] = []
    @State private var failure: String?
    @State private var search = ""

    var body: some View {
        TextField("Label", text: $part.label)
        Picker("Show as", selection: $part.style) {
            Text("Number").tag(BuilderPart.Style.number)
            Text("Bar").tag(BuilderPart.Style.bar)
            Text("Ring").tag(BuilderPart.Style.ring)
            Text("Chart").tag(BuilderPart.Style.chart)
        }
        .pickerStyle(.segmented)
        Picker("Source", selection: $part.source.kind) {
            Text("This Mac").tag(ValueSource.Kind.system)
            Text("Connection").tag(ValueSource.Kind.connection)
            Text("Web address").tag(ValueSource.Kind.web)
        }
        switch part.source.kind {
        case .system:
            Picker("Value", selection: $part.source.system) { ForEach(SystemValue.allCases) { Text(verbatim: $0.name).tag($0) } }
        case .connection: connection
        case .web: web
        }
        LabeledContent("Now") { Text(verbatim: now).foregroundStyle(.secondary) }
        DisclosureGroup("Format and limits") {
            TextField("Unit", text: $part.unit, prompt: Text("from the source"))
            Stepper("Decimals: \(part.decimals)", value: $part.decimals, in: 0...4)
            if part.style != .number {
                TextField("Smallest value", value: $part.minimum, format: .number, prompt: Text("automatic"))
                TextField("Largest value", value: $part.maximum, format: .number, prompt: Text("automatic"))
                if part.style != .chart, part.maximum == nil, part.source.kind == .system, part.source.system.unit.hasPrefix("B") { Text("Enter the largest value, for example the size of the disk in bytes.").foregroundStyle(.secondary) }
            }
            TextField("Red from", value: $part.warning, format: .number, prompt: Text("never"))
            if part.warning != nil {
                Picker("Red if the value is", selection: $part.warnsBelow) {
                    Text("higher").tag(false)
                    Text("lower").tag(true)
                }
                .pickerStyle(.segmented)
            }
        }
    }

    private var now: String {
        switch model.values.state(part.source) {
        case .loading: String(localized: "Loading …")
        case let .failed(message): message
        case .notSetUp: String(localized: "not set up")
        case .notAllowed: String(localized: "not allowed yet")
        case let .ready(value):
            { $0.unit.isEmpty ? $0.value : $0.value + " " + $0.unit }(value.text(for: part, unit: part.unit.isEmpty ? value.unit : part.unit))
        }
    }

    @ViewBuilder private var connection: some View {
        let store = model.connections
        Picker("Connection", selection: Binding { part.source.connection } set: { part.source.connection = $0; part.source.reading = "" }) {
            Text("None").tag(UUID?.none)
            ForEach(store.list) { Text(verbatim: $0.name).tag(Optional($0.id)) }
            if let id = part.source.connection, store[id] == nil { Text("Not on this Mac").tag(Optional(id)) }
        }
        if store.list.isEmpty { Text("Add the connection under Connections first.").foregroundStyle(.secondary) }
        if let connection = store[part.source.connection] {
            if connection.kind == .homeAssistant {
                EntityPicker(store: store, connection: connection.id, chosen: Binding { part.source.reading.isEmpty ? [] : [part.source.reading] } set: { part.source.reading = $0.first ?? "" }, single: true)
            } else {
                ReadingPicker(store: store, connection: connection, reading: $part.source.reading)
            }
        }
    }

    @ViewBuilder private var web: some View {
        let address = part.source.address, isValid = WebFetcher.url(address) != nil
        TextField("Address", text: $part.source.address, prompt: Text(verbatim: "https://example.com/data.json"))
            .onChange(of: address) { found = []; failure = nil }
        Button(model.values.isAllowed(address) ? "Load values" : "Allow and load") {
            model.values.allow(address)
            Task {
                do {
                    let values = try await model.values.values(at: address)
                    guard address == part.source.address else { return }
                    found = values
                    failure = values.isEmpty ? String(localized: "The answer has no values.") : nil
                } catch { if address == part.source.address { failure = describe(error) } }
            }
        }
        .disabled(!isValid)
        Text("Glasdeck requests this address regularly. It becomes part of the profile, so do not enter passwords or keys.").foregroundStyle(.secondary)
        if let failure { Text(verbatim: failure).foregroundStyle(.orange) }
        if !found.isEmpty {
            TextField("Search value", text: $search)
            let matches = found.filter { search.isEmpty || $0.path.localizedStandardContains(search) || $0.value.text.localizedStandardContains(search) }
            ForEach(matches.prefix(12), id: \.path) { item in
                Button { part.source.path = item.path; found = []; search = "" } label: {
                    LabeledContent { Text(verbatim: item.value.text) } label: { Text(verbatim: item.path.isEmpty ? "–" : item.path) }.contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            if matches.count > 12 { Text("\(matches.count - 12) more. Type more to narrow them down.").foregroundStyle(.secondary) }
        }
        TextField("Path of the value", text: $part.source.path, prompt: Text(verbatim: "rooms.0.temperature"))
        Picker("Update", selection: $part.source.every) {
            ForEach(Array(Set([10, 30, 60, 300, 900, 3600, part.source.every])).sorted(), id: \.self) { Text("every \($0) s").tag($0) }
        }
    }
}

/// Values of Proxmox, GitHub and Claude.
private struct ReadingPicker: View {
    let store: ConnectionStore, connection: Connection
    @Binding var reading: String
    @State private var all: [Reading] = []
    @State private var failure: String?

    var body: some View {
        let choices = connection.kind == .github ? GitHubEntry.allCases.map { ($0.rawValue, $0.name) } : all.filter { $0.number != nil }.map { ($0.id, $0.name(in: connection.kind)) }
        Picker("Value", selection: $reading) {
            if !choices.contains(where: { $0.0 == reading }) { Text(verbatim: reading.isEmpty ? "–" : reading).tag(reading) }
            ForEach(choices, id: \.0) { Text(verbatim: $0.1).tag($0.0) }
        }
        .task(id: connection.id) {
            all = []
            failure = nil
            guard connection.kind != .github else { return }
            do { all = try await store.client(connection).read() } catch { if !Task.isCancelled { failure = describe(error) } }
        }
        if let failure { Text(verbatim: failure).foregroundStyle(.orange) }
    }
}

/// Choice, permissions and settings of a web widget.
struct WebWidgetInspector: View {
    let model: AppModel
    @Binding var id: String
    @Binding var settings: [String: SettingValue]
    @State private var importsFolder = false
    @State private var failure: String?

    var body: some View {
        let store = model.web, language = Bundle.main.preferredLocalizations.first ?? "en"
        Section("Web widget") {
            Picker("Widget", selection: Binding { id } set: { id = $0; settings = [:] }) {
                Text("None").tag("")
                ForEach(store.installed) { Text(verbatim: $0.manifest.name.text(language)).tag($0.id) }
                if !id.isEmpty, store[id] == nil { Text("Not on this Mac").tag(id) }
            }
            HStack {
                Button("Add folder …") { importsFolder = true }
                Button("Add example") { attempt { select(try store.installExample()) } }
                if FileManager.default.fileExists(atPath: store.folder.path) { Button("Show in Finder") { NSWorkspace.shared.open(store.folder) } }
            }
            .fileImporter(isPresented: $importsFolder, allowedContentTypes: [.folder]) { result in
                if case let .success(url) = result { attempt { select(try store.install(url)) } }
            }
            if let failure { Text(verbatim: failure).foregroundStyle(.orange) }
            ForEach(store.problems.sorted { $0.key < $1.key }, id: \.key) { name, error in Text(verbatim: "\(name): \(describe(error))").foregroundStyle(.orange) }
            Text("A web widget is a folder with manifest.json and index.html. Changes to its files show up at once while this window is open.").foregroundStyle(.secondary)
        }
        if let web = store[id] {
            permissions(web)
            if !web.manifest.settings.isEmpty {
                Section("Options") { ForEach(web.manifest.settings) { field($0, language) } }
            }
            Section { Button("Move web widget to the trash", role: .destructive) { attempt { try store.remove(web) } } }
        }
    }

    @ViewBuilder private func permissions(_ web: WebWidget) -> some View {
        let manifest = web.manifest
        Section("Permissions") {
            if !manifest.values.isEmpty { LabeledContent("Reads") { Text(verbatim: manifest.values.map(\.name).formatted()) } }
            if !manifest.permissions.hosts.isEmpty { LabeledContent("Connects to") { Text(verbatim: manifest.permissions.hosts.joined(separator: ", ")).textSelection(.enabled) } }
            if manifest.permissions.local, !manifest.permissions.hosts.isEmpty { Text("May reach devices in your home network").foregroundStyle(.orange) }
            if manifest.permissions.links { Text("Opens web pages after a tap") }
            if manifest.needsApproval {
                Toggle("Allow", isOn: Binding { model.web.isAllowed(manifest) } set: { model.web.allow(manifest, $0) })
                Text("The servers can receive everything the widget reads. Allow it only if you trust its author.").foregroundStyle(.secondary)
            } else {
                Text("This widget has no access to the network.").foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private func field(_ setting: WebManifest.Setting, _ language: String) -> some View {
        let label = Text(verbatim: setting.label.text(language)), value = setting.value(settings[setting.key])
        switch value {
        case let .bool(on): Toggle(isOn: Binding { on } set: { settings[setting.key] = .bool($0) }) { label }
        case let .number(number): TextField(value: Binding { number } set: { if $0.isFinite { settings[setting.key] = .number($0) } }, format: .number) { label }
        case let .text(text):
            let binding = Binding { text } set: { settings[setting.key] = .text($0) }
            if setting.type == .choice {
                Picker(selection: binding) { ForEach(setting.choices, id: \.self) { Text(verbatim: $0).tag($0) } } label: { label }
            } else { TextField(text: binding) { label } }
        }
    }

    private func select(_ new: String) {
        guard new != id else { return }
        id = new
        settings = [:]
    }

    private func attempt(_ work: () throws -> Void) {
        do { try work(); failure = nil } catch { failure = (error as? WebWidgetError).map { describe($0) } ?? error.localizedDescription }
    }
}
