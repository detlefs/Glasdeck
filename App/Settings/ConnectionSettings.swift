import EventKit
import GlasdeckKit
import SwiftUI

struct ConnectionSettings: View {
    let model: AppModel
    @State private var edited: Connection?
    @State private var failure: String?

    var body: some View {
        Form {
            Section("Third-party systems") {
                if let failure = failure ?? model.connections.failure { Text(verbatim: failure).foregroundStyle(.orange) }
                if model.connections.list.isEmpty { Text("There are no connections yet.").foregroundStyle(.secondary) }
                ForEach(model.connections.list) { connection in
                    LabeledContent {
                        Toggle("Active", isOn: Binding(get: { connection.isOn }, set: { on in
                            var changed = connection
                            changed.isOn = on
                            store { try model.connections.save(changed) }
                        })).labelsHidden()
                        Button("Edit …") { edited = connection }
                    } label: {
                        Text(verbatim: connection.name)
                        Text(verbatim: connection.kind.name + state(connection)).foregroundStyle(.secondary)
                    }
                }
                Menu("Add connection") {
                    ForEach(Connection.Kind.allCases, id: \.self) { kind in
                        Button { edited = Connection(kind: kind, name: kind.name) } label: { Text(verbatim: kind.name) }
                    }
                }
                .fixedSize()
                Text("Connections stay on this Mac. They are not part of the profile, and tokens are kept in the keychain.").foregroundStyle(.secondary)
            }
            Section("On this Mac") {
                AccessRow(title: "Calendar", type: .event, feed: model.calendar)
                AccessRow(title: "Reminders", type: .reminder, feed: model.calendar)
                LabeledContent("Music and Spotify") { Text("macOS asks at the first command").foregroundStyle(.secondary) }
                LabeledContent("Hotkeys") { KeyPermission() }
            }
        }
        .formStyle(.grouped)
        .sheet(item: $edited) { ConnectionEditor(store: model.connections, connection: $0) }
    }

    private func state(_ connection: Connection) -> String {
        switch model.connections.states[connection.id] {
        case .ready: " · " + String(localized: "connected")
        case let .failed(error): " · " + (error.map { describe($0) } ?? String(localized: "no connection"))
        default: ""
        }
    }

    private func store(_ work: () throws -> Void) {
        do { try work(); failure = nil } catch { failure = error.localizedDescription }
    }
}

struct AccessRow: View {
    let title: LocalizedStringKey
    let type: EKEntityType
    let feed: CalendarFeed

    var body: some View {
        LabeledContent(title) {
            switch feed.access[type] {
            case .fullAccess: Text("allowed").foregroundStyle(.secondary)
            case .notDetermined: Button("Allow access …") { Task { await feed.request(type) } }
            default:
                Button("Open System Settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(type == .event ? "Calendars" : "Reminders")")!)
                }
            }
        }
    }
}

struct KeyPermission: View {
    @State private var allowed = ActionRunner.mayPressKeys

    var body: some View {
        Group {
            if allowed {
                Text("allowed").foregroundStyle(.secondary)
            } else {
                VStack(alignment: .trailing) {
                    Button("Allow access …") { ActionRunner.requestKeyPermission() }
                    Text("Turn on Glasdeck in the list that opens. If it is missing there, add it with the plus button.").font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
                }
            }
        }
        // macOS does not report the change, and System Settings may stay in front.
        .task {
            while !Task.isCancelled {
                allowed = ActionRunner.mayPressKeys
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}

private struct ConnectionEditor: View {
    let store: ConnectionStore
    @State var connection: Connection
    @State private var secret = ""
    @State private var testing = false
    @State private var saving = false
    @State private var message: (text: String, ok: Bool)?
    /// Certificate the server has shown and that needs a decision.
    @State private var certificate: String?
    @Environment(\.dismiss) private var dismiss

    private var isNew: Bool { store[connection.id] == nil }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Name", text: $connection.name)
                    if connection.kind.needsAddress {
                        TextField("Address", text: $connection.address, prompt: Text(verbatim: connection.kind == .proxmox ? "https://pve.example.lan:8006" : "http://homeassistant.local:8123"))
                        if connection.address.lowercased().hasPrefix("http://") {
                            Text("This address is not encrypted. Others in the network could read the token.").foregroundStyle(.orange)
                        }
                    }
                    SecureField("Token", text: $secret, prompt: Text(isNew ? "" : "unchanged"))
                    Text(help).foregroundStyle(.secondary)
                } header: { Text(verbatim: connection.kind.name).font(.headline) }
                if let message { Text(verbatim: message.text).foregroundStyle(message.ok ? .green : .orange) }
                if let certificate {
                    Section("Certificate") {
                        Text("The server uses a certificate macOS does not know. That is normal for Proxmox. Compare the fingerprint before you trust it:")
                        Text(verbatim: certificate).font(.body.monospaced()).textSelection(.enabled)
                        Button("Trust this certificate") {
                            connection.certificate = certificate
                            self.certificate = nil
                            test()
                        }
                    }
                }
            }
            .formStyle(.grouped)
            HStack {
                if !isNew {
                    Button("Delete connection", role: .destructive) { finish { try await store.delete(connection.id) } }
                }
                Button("Test connection", action: test).disabled(testing)
                if testing { ProgressView().controlSize(.small) }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { finish { try await store.save(connection, secret: secret) } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(connection.name.isEmpty || connection.baseURL == nil || (isNew && secret.isEmpty))
            }
            .padding()
        }
        .disabled(saving)
        .frame(width: 520, height: 440)
        // Trust belongs to the server it was given to.
        .onChange(of: connection.address) { connection.certificate = nil }
    }

    private var help: LocalizedStringKey {
        switch connection.kind {
        case .homeAssistant: "Create a long-lived access token in Home Assistant under your profile › Security."
        case .proxmox: "Create an API token under Datacenter › Permissions › API Tokens and enter it as user@realm!name=secret. The role PVEAuditor is enough."
        case .github: "Create a fine-grained token under Settings › Developer settings. Read access to pull requests and issues is enough."
        case .claude: "Needs an Admin API key of an organization in the Claude Console. Personal accounts and claude.ai plans have none; for them there are the widgets Claude Sessions and Claude Limits."
        }
    }

    private func test() {
        testing = true
        message = nil
        Task {
            do {
                _ = try await store.client(connection, secret: secret, asks: true).read()
                message = (String(localized: "The connection works."), true)
            } catch {
                if case let ConnectionError.certificate(found) = error { certificate = found }
                message = (describe(error), false)
            }
            testing = false
        }
    }

    private func finish(_ work: @escaping () async throws -> Void) {
        saving = true
        Task {
            do { try await work(); dismiss() } catch { message = (error.localizedDescription, false) }
            saving = false
        }
    }
}

// MARK: - Options of the widgets

struct ConnectionPicker: View {
    let store: ConnectionStore
    let kind: Connection.Kind
    @Binding var id: UUID?

    var body: some View {
        let list = store.list.filter { $0.kind == kind }
        Picker("Connection", selection: $id) {
            Text("None").tag(UUID?.none)
            ForEach(list) { Text(verbatim: $0.name).tag(Optional($0.id)) }
            if let id, !list.contains(where: { $0.id == id }) { Text("Not on this Mac").tag(Optional(id)) }
        }
        if list.isEmpty { Text("Add the connection under Connections first.").foregroundStyle(.secondary) }
    }
}

/// Search in the entities of a Home Assistant.
struct EntityPicker: View {
    let store: ConnectionStore
    let connection: UUID?
    @Binding var chosen: [String]
    /// Own names by entity ID; nil where names are not shown.
    var names: Binding<[String: String]>?
    var single = false
    /// nil until the connection has answered.
    @State private var all: [Reading]?
    @State var search = ""
    @State private var failure: String?

    var body: some View {
        let matches = matches, limit = 30
        ForEach(chosen, id: \.self) { id in
            let name = all?.first { $0.id == id }?.label ?? id
            LabeledContent {
                Button("Remove", systemImage: "minus.circle") { chosen.removeAll { $0 == id } }.labelStyle(.iconOnly).buttonStyle(.plain)
            } label: {
                if let names {
                    TextField("Name", text: Binding { names.wrappedValue[id] ?? "" } set: { names.wrappedValue[id] = $0.isEmpty ? nil : $0 }, prompt: Text(verbatim: name))
                        .labelsHidden()
                        .multilineTextAlignment(.leading)
                    Text(verbatim: id)
                } else { Text(verbatim: name) }
            }
        }
        if names != nil, !chosen.isEmpty { Text("Click a name to change it. An empty field shows the name from Home Assistant.").foregroundStyle(.secondary) }
        TextField("Search entity", text: $search)
            // Not on the list of matches: an empty ForEach has no view that could start the task.
            .task(id: connection) {
                all = nil
                failure = nil
                guard let connection = store[connection] else { return }
                do { all = try await store.client(connection).entities() } catch is CancellationError {} catch { failure = describe(error) }
            }
        if let failure {
            Text(verbatim: failure).foregroundStyle(.orange)
        } else if !search.isEmpty, matches.isEmpty, store[connection] != nil {
            Text(all == nil ? "Loading …" : "No entity found").foregroundStyle(.secondary)
        }
        ForEach(matches.prefix(limit)) { entity in
            Button { chosen = single ? [entity.id] : chosen + [entity.id]; search = "" } label: {
                HStack { Text(verbatim: entity.label); Text(verbatim: entity.id).foregroundStyle(.secondary) }
            }
            .buttonStyle(.plain)
        }
        if matches.count > limit { Text("\(matches.count - limit) more. Type more to narrow them down.").foregroundStyle(.secondary) }
    }

    /// Every word has to occur in the name or the ID, so "climate w600" works.
    private var matches: [Reading] {
        let words = search.split(separator: " ")
        guard !words.isEmpty else { return [] }
        return (all ?? []).filter { entity in
            !chosen.contains(entity.id) && words.allSatisfy { (entity.label + " " + entity.id).localizedStandardContains($0) }
        }
    }
}
