import GlasdeckKit
import SwiftUI
import UniformTypeIdentifiers

struct StyleSettings: View {
    let model: AppModel
    @State private var importsTheme = false
    @State private var failure: String?

    var body: some View {
        let theme = model.profile.theme
        Form {
            Section("Theme") {
                HStack(spacing: 10) {
                    ForEach(Theme.presets, id: \.name) { preset in
                        Button { model.binding(\.theme).wrappedValue = preset } label: { PresetLabel(theme: preset, selected: theme == preset) }.buttonStyle(.plain)
                    }
                }
                HStack {
                    Button("Import theme …") { importsTheme = true }
                    Button("Export theme …") { failure = export { try ProfileFile.encode(theme) } name: { theme.name } }
                }
                if let failure { Text(verbatim: failure).foregroundStyle(.orange) }
            }
            Section("Color") {
                Picker("Appearance", selection: model.binding(\.theme.mode)) {
                    Text("Dark").tag(Theme.Mode.dark)
                    Text("Light").tag(Theme.Mode.light)
                }
                .pickerStyle(.segmented)
                LabeledContent("Accent color") {
                    AccentPicker(color: Binding(get: { theme.accent }, set: { if let color = $0 { model.binding(\.theme.accent).wrappedValue = color } }), allowsStandard: false)
                }
            }
            Section("Surface") {
                Picker("Glass", selection: model.binding(\.theme.glass)) {
                    Text("Clear").tag(Theme.Glass.clear)
                    Text("Regular").tag(Theme.Glass.regular)
                    Text("No glass").tag(Theme.Glass.off)
                }
                .pickerStyle(.segmented)
                Slider(value: model.binding(\.theme.tint), in: 0...1) {
                    Text(theme.glass == .off ? "Opacity: \(theme.tint.percent) %" : "Surface tint: \(theme.tint.percent) %")
                }
                Slider(value: model.binding(\.theme.radius), in: 0...0.5) { Text("Corner radius: \(theme.radius.percent) %") }
            }
        }
        .formStyle(.grouped)
        .fileImporter(isPresented: $importsTheme, allowedContentTypes: [.json]) { result in
            failure = attempt {
                let theme = try ProfileFile.decodeTheme(read(result.get()))
                model.edit { $0.theme = theme }
            }
        }
    }
}

private struct PresetLabel: View {
    let theme: Theme
    let selected: Bool

    var body: some View {
        let style = Style(theme)
        VStack(spacing: 6) {
            ZStack {
                BackgroundView(background: Background())
                VStack(alignment: .leading, spacing: 5) {
                    Text(verbatim: "42 %").font(.title2.bold())
                    Capsule().fill(style.track).frame(height: 5).overlay(alignment: .leading) { Capsule().fill(style.accent).frame(width: 34) }
                }
                .foregroundStyle(style.ink)
                .padding(10).frame(width: 100)
                .surface(style, in: .rect(cornerRadius: 40 * theme.radius))
                .environment(\.colorScheme, style.dark ? .dark : .light)
            }
            .frame(height: 84)
            .clipShape(.rect(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.accentColor, lineWidth: selected ? 3 : 0) }
            Text(theme.localizedName).fontWeight(selected ? .semibold : .regular)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(theme.localizedName))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

extension Theme {
    /// The names of the presets are translated, own names are not.
    var localizedName: LocalizedStringKey {
        switch name {
        case "Clear": "Clear"
        case "Tinted": "Tinted"
        case "Light": "Light"
        case "No glass": "No glass"
        default: "\(name)"
        }
    }
}

struct NavigationSettings: View {
    let model: AppModel

    var body: some View {
        let navigation = model.profile.navigation
        Form {
            Section("Navigation bar") {
                Picker("Size", selection: model.binding(\.navigation.size)) {
                    Text("Small").tag(Navigation.Size.small)
                    Text("Large").tag(Navigation.Size.large)
                }
                .pickerStyle(.segmented)
                Picker("Change page automatically", selection: model.binding(\.navigation.rotation)) {
                    Text("Off").tag(0)
                    ForEach([10, 20, 30, 60, 120, 300, 600], id: \.self) { Text("every \($0) s").tag($0) }
                    if ![0, 10, 20, 30, 60, 120, 300, 600].contains(navigation.rotation) { Text("every \(navigation.rotation) s").tag(navigation.rotation) }
                }
                Text("The automatic change pauses while the settings are open.").foregroundStyle(.secondary)
            }
            Section("Shown values") {
                ForEach(Navigation.Gauge.allCases) { gauge in
                    Picker(selection: side(gauge)) {
                        Text("Hidden").tag(Navigation.Side?.none)
                        Text("Left").tag(Optional(Navigation.Side.left))
                        Text("Right").tag(Optional(Navigation.Side.right))
                    } label: { Text(verbatim: gauge.name) }
                    .pickerStyle(.segmented)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func side(_ gauge: Navigation.Gauge) -> Binding<Navigation.Side?> {
        Binding { model.profile.navigation.items.first { $0.gauge == gauge }?.side } set: { side in
            model.edit { profile in
                if let i = profile.navigation.items.firstIndex(where: { $0.gauge == gauge }) {
                    if let side { profile.navigation.items[i].side = side } else { profile.navigation.items.remove(at: i) }
                } else if let side {
                    profile.navigation.items.append(.init(gauge: gauge, side: side))
                }
            }
        }
    }
}

struct ProfileSettings: View {
    let model: AppModel
    @State private var importsProfile = false
    @State private var failure: String?
    @State private var done = false

    var body: some View {
        Form {
            Section("Profile") {
                Text("The profile holds the pages, widgets and style of this display. It is saved automatically.").foregroundStyle(.secondary)
                HStack {
                    Button("Export …") { failure = export { try ProfileFile.encode(model.profile) } name: { "Glasdeck" } }
                    Button("Import …") { importsProfile = true }
                }
                if let failure { Text(verbatim: failure).foregroundStyle(.orange) }
                if done { Text("Profile loaded. Undo brings the previous one back.").foregroundStyle(.secondary) }
            }
            Section("Backups") {
                let backups = model.backups
                if backups.isEmpty { Text("There are no backups yet.").foregroundStyle(.secondary) }
                ForEach(backups, id: \.self) { url in
                    LabeledContent {
                        Button("Restore") { load(url) }
                    } label: { Text(verbatim: date(url)) }
                }
                Text("Before the first change of a day, Glasdeck keeps a copy of the profile. The last \(ProfileStorage.keptBackups) days are kept.").foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .fileImporter(isPresented: $importsProfile, allowedContentTypes: [.json]) { result in
            switch result {
            case let .success(url): load(url)
            case let .failure(error): failure = error.localizedDescription
            }
        }
    }

    private func load(_ url: URL) {
        failure = attempt {
            let profile = try ProfileFile.decode(read(url))
            model.edit { $0 = profile }
        }
        done = failure == nil
    }

    private func date(_ url: URL) -> String {
        let name = url.deletingPathExtension().lastPathComponent
        return (try? Date(name, strategy: .iso8601.year().month().day()))?.formatted(date: .long, time: .omitted) ?? name
    }
}

// MARK: - Files

private func read(_ url: URL) throws -> Data {
    let access = url.startAccessingSecurityScopedResource()
    defer { if access { url.stopAccessingSecurityScopedResource() } }
    return try Data(contentsOf: url)
}

/// Runs the work and returns a message for the user if it failed.
private func attempt(_ work: () throws -> Void) -> String? {
    do { try work(); return nil } catch let error as ProfileError {
        return switch error {
        case .notAProfile: String(localized: "This is not a Glasdeck file.")
        case let .newerVersion(version): String(localized: "The file needs a newer version of Glasdeck (format \(version)).")
        case .tooLarge: String(localized: "The file is too large.")
        case let .damaged(place): String(localized: "The file is damaged at \(place).")
        }
    } catch { return error.localizedDescription }
}

@MainActor private func export(_ content: () throws -> Data, name: () -> String) -> String? {
    attempt {
        let data = try content(), panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = name() + ".json"
        if panel.runModal() == .OK, let url = panel.url { try data.write(to: url, options: .atomic) }
    }
}
