import GlasdeckKit
import SwiftUI
import UniformTypeIdentifiers

struct KeyInspector: View {
    let model: AppModel
    let id: UUID
    @Binding var key: Key
    @State private var importsImage = false
    @State private var imageFailed = false

    var body: some View {
        Section("Key") {
            TextField("Label", text: $key.label)
            Picker("Picture", selection: $key.picture) {
                Text("App icon").tag(Key.Picture.app)
                Text("Symbol").tag(Key.Picture.symbol)
                Text("Own image").tag(Key.Picture.image)
            }
            .pickerStyle(.segmented)
            switch key.picture {
            case .app: Text("Shows the icon of the app the action opens. Without one, the symbol is used.").foregroundStyle(.secondary)
            case .symbol: SymbolPicker(symbol: $key.symbol)
            case .image:
                Button(key.image == nil ? "Choose image …" : "Choose another image …") { importsImage = true }
                if imageFailed { Text("This file could not be read as an image.").foregroundStyle(.orange) }
            }
        }
        .fileImporter(isPresented: $importsImage, allowedContentTypes: [.image]) { result in
            guard case let .success(url) = result else { return }
            guard let data = ImageFile.scaled(url, to: 256, as: .png, limit: 400_000) else { imageFailed = true; return }
            imageFailed = false
            key.image = data
        }
        Section("Action") {
            ActionEditor(title: "When tapped", model: model, id: id, action: $key.action) { app in
                if key.label.isEmpty { key.label = app }
                key.picture = .app
            }
        }
        Section("Second action") {
            ActionEditor(title: "When held", model: model, id: id, action: $key.heldAction) { _ in }
        }
    }
}

/// Kind and settings of one action.
private struct ActionEditor: View {
    let title: LocalizedStringKey
    let model: AppModel
    /// Key that shows the result.
    let id: UUID
    @Binding var action: Action
    let onApp: (String) -> Void
    @State private var importsApp = false
    @State private var shortcuts: [String] = []

    var body: some View {
        Picker(title, selection: $action.kind) {
            ForEach(Action.Kind.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        .fileImporter(isPresented: $importsApp, allowedContentTypes: [.application]) { result in
            guard case let .success(url) = result else { return }
            action.target = url.path
            onApp(url.deletingPathExtension().lastPathComponent)
        }
        .fileDialogDefaultDirectory(.applicationDirectory)
        settings
        if action.kind != .none {
            Button("Run now") { model.actions.run(action, for: id) }
            if case let .failed(message) = model.actions.results[id] { Text(verbatim: message).foregroundStyle(.orange) }
        }
    }

    @ViewBuilder private var settings: some View {
        switch action.kind {
        case .none: EmptyView()
        case .url: TextField("Address", text: $action.target, prompt: Text(verbatim: "https://example.com"))
        case .app:
            LabeledContent("App") {
                Text(verbatim: action.target.isEmpty ? "–" : URL(filePath: action.target).deletingPathExtension().lastPathComponent)
                Button("Choose …") { importsApp = true }
            }
        case .shortcut:
            Picker("Shortcut", selection: $action.target) {
                if !shortcuts.contains(action.target) { Text(verbatim: action.target.isEmpty ? "–" : action.target).tag(action.target) }
                ForEach(shortcuts, id: \.self) { Text(verbatim: $0).tag($0) }
            }
            .task { shortcuts = await Self.shortcutNames() }
        case .hotkey:
            LabeledContent("Hotkey") { HotkeyField(hotkey: $action.hotkey) }
            LabeledContent("Permission") { KeyPermission() }
        case .shell:
            TextField("Command", text: $action.target, axis: .vertical).font(.body.monospaced())
            Text("Runs in zsh. Glasdeck asks once before a new command runs for the first time.").foregroundStyle(.secondary)
        case .http:
            Picker("Method", selection: $action.method) {
                ForEach(["", "POST", "PUT", "PATCH", "DELETE"], id: \.self) { Text(verbatim: $0.isEmpty ? "GET" : $0).tag($0) }
            }
            TextField("Address", text: $action.target, prompt: Text(verbatim: "https://example.com/hook"))
            if !action.method.isEmpty { TextField("Body", text: $action.body, axis: .vertical).font(.body.monospaced()) }
            Text("Address and body are stored in the profile as plain text and are part of every export, so do not enter passwords, tokens or secret addresses. Glasdeck asks once before a new request is sent.").foregroundStyle(.secondary)
        case .homeAssistant:
            ConnectionPicker(store: model.connections, kind: .homeAssistant, id: $action.connection)
            EntityPicker(store: model.connections, connection: action.connection, chosen: Binding(get: { action.target.isEmpty ? [] : [action.target] }, set: { chosen in
                let new = chosen.first ?? ""
                action.method = ConnectionClient.service(action.method, from: action.target, to: new)
                action.target = new
            }), single: true)
            ServicePicker(entity: action.target, service: $action.method)
        case .media:
            Picker("Command", selection: $action.media) {
                ForEach(Action.Media.allCases, id: \.self) { Text($0.name).tag($0) }
            }
        case .page:
            Picker("Page", selection: $action.page) {
                Text(verbatim: "–").tag(UUID?.none)
                ForEach(model.profile.pages) { Text(verbatim: $0.name).tag(Optional($0.id)) }
            }
        }
    }

    @concurrent nonisolated private static func shortcutNames() async -> [String] {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/shortcuts")
        process.arguments = ["list"]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return [] }
        let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        return text.split(separator: "\n").map(String.init).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}

/// The usual services of an entity, or any other one by its name.
private struct ServicePicker: View {
    let entity: String
    @Binding var service: String
    @State private var typing = false

    var body: some View {
        let services = ConnectionClient.services(for: entity), other = typing || !(service.isEmpty || services.contains(service))
        Picker("Service", selection: Binding<String?>(get: { other ? nil : service }, set: { new in
            typing = new == nil
            if let new { service = new }
        })) {
            if service.isEmpty { Text(verbatim: "–").tag(Optional("")) }
            ForEach(services, id: \.self) { Text(Self.name($0)).tag(Optional($0)) }
            Divider()
            Text("Other …").tag(String?.none)
        }
        if other { TextField("Name of the service", text: $service, prompt: Text(verbatim: "light.toggle")) }
    }

    private static func name(_ service: String) -> LocalizedStringKey {
        switch service {
        case "homeassistant.toggle", "cover.toggle": "Toggle"
        case "homeassistant.turn_on": "Turn on"
        case "homeassistant.turn_off": "Turn off"
        case "script.turn_on", "scene.turn_on", "automation.trigger", "vacuum.start": "Start"
        case "script.turn_off", "cover.stop_cover": "Stop"
        case "button.press", "input_button.press": "Press"
        case "cover.open_cover": "Open"
        case "cover.close_cover": "Close"
        case "lock.lock": "Lock"
        case "lock.unlock": "Unlock"
        case "media_player.media_play_pause": "Play / pause"
        case "media_player.media_next_track": "Next title"
        case "media_player.media_previous_track": "Previous title"
        case "media_player.volume_up": "Louder"
        case "media_player.volume_down": "Quieter"
        case "vacuum.pause": "Pause"
        case "vacuum.return_to_base": "Return to the base"
        default: "\(service)"
        }
    }
}

extension Action.Kind {
    var name: LocalizedStringKey {
        switch self {
        case .none: "Nothing"
        case .url: "Open website"
        case .app: "Open app"
        case .shortcut: "Run shortcut"
        case .hotkey: "Press hotkey"
        case .shell: "Shell command"
        case .http: "HTTP request"
        case .homeAssistant: "Home Assistant"
        case .media: "Media"
        case .page: "Switch page"
        }
    }
}

extension Action.Media {
    var name: LocalizedStringKey {
        switch self {
        case .playPause: "Play / pause"
        case .next: "Next title"
        case .previous: "Previous title"
        case .volumeUp: "Louder"
        case .volumeDown: "Quieter"
        case .mute: "Mute"
        }
    }
}

private struct SymbolPicker: View {
    @Binding var symbol: String
    private static let choice = [
        "star.fill", "mic.fill", "mic.slash.fill", "lightbulb.fill", "video.fill", "camera.fill", "terminal.fill", "play.fill",
        "speaker.wave.2.fill", "speaker.slash.fill", "link", "globe", "house.fill", "lock.fill", "folder.fill", "envelope.fill",
        "message.fill", "phone.fill", "calendar", "gearshape.fill", "bolt.fill", "power", "moon.fill", "sun.max.fill",
        "display", "server.rack", "printer.fill", "gamecontroller.fill", "headphones", "music.note", "cup.and.saucer.fill", "paperplane.fill",
    ]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 34), spacing: 6)], spacing: 6) {
            ForEach(Self.choice, id: \.self) { name in
                Button { symbol = name } label: {
                    Image(systemName: name).frame(width: 34, height: 30)
                        .background(symbol == name ? Color.accentColor : .secondary.opacity(0.15), in: .rect(cornerRadius: 6))
                        .foregroundStyle(symbol == name ? .white : .primary)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(symbol == name ? .isSelected : [])
            }
        }
        TextField("Name of an SF Symbol", text: $symbol)
    }
}

/// Records a key combination.
private struct HotkeyField: View {
    @Binding var hotkey: Hotkey?
    @State private var monitor: Any?

    var body: some View {
        Button(monitor != nil ? "Press the keys …" : hotkey.map { "\($0.label)" } ?? "Record …") { monitor == nil ? start() : stop() }
            .onDisappear(perform: stop)
    }

    private func start() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let flags = event.modifierFlags.intersection([.command, .option, .control, .shift, .function])
            hotkey = Hotkey(keyCode: event.keyCode, modifiers: flags.rawValue, label: Self.label(event, flags))
            stop()
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private static func label(_ event: NSEvent, _ flags: NSEvent.ModifierFlags) -> String {
        let symbols: [(NSEvent.ModifierFlags, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
        let special: [UInt16: String] = [36: "↩", 48: "⇥", 49: "␣", 51: "⌫", 53: "⎋", 117: "⌦", 123: "←", 124: "→", 125: "↓", 126: "↑", 122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12"]
        return symbols.filter { flags.contains($0.0) }.map(\.1).joined() + (special[event.keyCode] ?? event.charactersIgnoringModifiers?.uppercased() ?? "?")
    }
}
