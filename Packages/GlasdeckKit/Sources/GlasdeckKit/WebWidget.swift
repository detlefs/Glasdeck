import Foundation

/// Value of a setting of a web widget.
public enum SettingValue: Codable, Hashable, Sendable {
    case bool(Bool), number(Double), text(String)

    public init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let value = try? c.decode(Bool.self) { self = .bool(value) } else if let value = try? c.decode(Double.self) { self = .number(value) } else { self = .text(try c.decode(String.self)) }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case let .bool(value): try c.encode(value)
        case let .number(value): try c.encode(value)
        case let .text(value): try c.encode(value)
        }
    }
}

/// `"CPU"` or `{"en": "Clock", "de": "Uhr"}`
public struct LocalizedText: Decodable, Hashable, Sendable {
    let texts: [String: String]

    public init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        texts = if let text = try? c.decode(String.self) { ["en": text] } else { try c.decode([String: String].self) }
    }

    public func text(_ language: String) -> String { String((texts[language] ?? texts["en"] ?? texts.sorted { $0.key < $1.key }.first?.value ?? "").prefix(200)) }
}

/// `manifest.json` of a web widget. It comes from other people, so `check` has to accept it before use.
public struct WebManifest: Decodable, Equatable, Sendable {
    public struct Permissions: Decodable, Equatable, Sendable {
        /// Names of `SystemValue`; `cpu.*` stands for all that start with `cpu.`.
        public var values: [String] = []
        /// Servers `glasdeck.fetch` may reach.
        public var hosts: [String] = []
        /// May open web pages in the browser after a tap.
        public var links = false
        /// The hosts may be in the home network although their names are public.
        public var local = false
        public init() {}

        public func allowsLocal(_ host: String) -> Bool { local || LocalNetwork.isLocal(name: host) }
    }

    public struct Setting: Decodable, Equatable, Sendable, Identifiable {
        public enum Kind: String, Decodable, Sendable { case boolean, text, number, choice }
        public var key: String
        public var type: Kind
        public var label: LocalizedText
        public var standard: SettingValue
        public var choices: [String]
        public var id: String { key }

        private enum CodingKeys: String, CodingKey { case key, type, label, standard = "default", choices }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            key = try c.decode(String.self, forKey: .key)
            type = try c.decode(Kind.self, forKey: .type)
            label = try c.decode(LocalizedText.self, forKey: .label)
            choices = try c.decodeIfPresent([String].self, forKey: .choices) ?? []
            let empty: SettingValue = switch type {
            case .boolean: .bool(false)
            case .number: .number(0)
            case .text: .text("")
            case .choice: .text(choices.first ?? "")
            }
            let given = try c.decodeIfPresent(SettingValue.self, forKey: .standard)
            standard = if let given, Self.fits(given, type, choices) { given } else { empty }
        }

        /// The stored value, unless it no longer fits a changed manifest.
        public func value(_ stored: SettingValue?) -> SettingValue { stored.flatMap { Self.fits($0, type, choices) ? $0 : nil } ?? standard }

        private static func fits(_ value: SettingValue, _ type: Kind, _ choices: [String]) -> Bool {
            switch (type, value) {
            case (.boolean, .bool), (.number, .number), (.text, .text): true
            case let (.choice, .text(text)): choices.contains(text)
            default: false
            }
        }
    }

    public var id: String
    public var name: LocalizedText
    public var version: String
    public var entry: String
    public var permissions: Permissions
    public var settings: [Setting]

    private enum CodingKeys: String, CodingKey { case id, name, version, entry, permissions, settings }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(LocalizedText.self, forKey: .name)
        version = try c.decodeIfPresent(String.self, forKey: .version) ?? ""
        entry = try c.decodeIfPresent(String.self, forKey: .entry) ?? "index.html"
        permissions = try c.decodeIfPresent(Permissions.self, forKey: .permissions) ?? Permissions()
        settings = try c.decodeIfPresent([Setting].self, forKey: .settings) ?? []
        // The name becomes a folder and the host of an address.
        guard id.count <= 100, id.wholeMatch(of: /[a-z0-9]+([.\-][a-z0-9]+)*/) != nil else { throw Self.wrong("id", c) }
        let allowed = Set(SystemValue.allCases.map(\.rawValue))
        guard permissions.values.allSatisfy({ name in name.hasSuffix(".*") ? allowed.contains { $0.hasPrefix(name.dropLast()) } : allowed.contains(name) }) else { throw Self.wrong("permissions.values", c) }
        permissions.hosts = permissions.hosts.map { $0.lowercased() }
        guard permissions.hosts.count <= 20, permissions.hosts.allSatisfy({ $0.wholeMatch(of: /[a-z0-9]([a-z0-9.\-]*[a-z0-9])?/) != nil }) else { throw Self.wrong("permissions.hosts", c) }
        guard settings.count <= 50, Set(settings.map(\.key)).count == settings.count else { throw Self.wrong("settings", c) }
    }

    private static func wrong(_ field: String, _ c: KeyedDecodingContainer<CodingKeys>) -> DecodingError { .dataCorrupted(.init(codingPath: [], debugDescription: field)) }

    public var values: [SystemValue] {
        SystemValue.allCases.filter { value in
            permissions.values.contains { $0.hasSuffix(".*") ? value.rawValue.hasPrefix($0.dropLast()) : $0 == value.rawValue }
        }
    }

    /// Values of this Mac stay in the widget, so only a way to the outside needs a decision.
    public var needsApproval: Bool { !permissions.hosts.isEmpty || permissions.links }

    /// Changes with everything the user has agreed to.
    public var approvalKey: String {
        // Only added when set, so that earlier decisions stay valid.
        ([id, "links \(permissions.links)"] + (permissions.local ? ["local true"] : []) + permissions.hosts.sorted() + values.map(\.rawValue)).joined(separator: "\n")
    }
}

extension WebManifest.Permissions {
    private enum CodingKeys: String, CodingKey { case values, hosts, links, local }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        values = try c.decodeIfPresent([String].self, forKey: .values) ?? []
        hosts = try c.decodeIfPresent([String].self, forKey: .hosts) ?? []
        links = try c.decodeIfPresent(Bool.self, forKey: .links) ?? false
        local = try c.decodeIfPresent(Bool.self, forKey: .local) ?? false
    }
}

public enum WebWidgetError: Error, Equatable {
    case noManifest
    /// Field that is missing or wrong.
    case manifest(String)
    case noEntry(String)
    case link(String)
    /// Another widget is in the folder with this name.
    case taken(String)
    case tooLarge
}

/// The folder of a web widget.
public struct WebWidget: Equatable, Sendable, Identifiable {
    static let maxFiles = 500
    static let maxBytes = 20_000_000

    public let manifest: WebManifest
    /// Without symbolic links.
    public let folder: URL
    /// Changes with every file, so that an edited widget is loaded again.
    public let revision: Int
    public var id: String { manifest.id }

    public init(folder: URL) throws {
        // The folder itself may be a link, for example to a project of the developer; its content may not.
        let folder = folder.resolvingSymlinksInPath()
        let file = folder.appending(path: "manifest.json")
        guard let size = try? file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]), size.isRegularFile == true, size.fileSize ?? 0 < 200_000, let data = try? Data(contentsOf: file) else { throw WebWidgetError.noManifest }
        do { manifest = try JSONDecoder().decode(WebManifest.self, from: data) } catch let error as DecodingError {
            throw WebWidgetError.manifest(Self.field(error))
        }
        self.folder = folder
        var hash = Hasher(), bytes = 0, files = 0
        let keys: [URLResourceKey] = [.isSymbolicLinkKey, .isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
        guard let all = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else { throw WebWidgetError.noManifest }
        for case let url as URL in all {
            let info = try url.resourceValues(forKeys: Set(keys))
            if info.isSymbolicLink == true { throw WebWidgetError.link(url.lastPathComponent) }
            files += 1
            bytes += info.fileSize ?? 0
            guard files <= Self.maxFiles, bytes <= Self.maxBytes else { throw WebWidgetError.tooLarge }
            hash.combine(url.path)
            hash.combine(info.contentModificationDate)
            hash.combine(info.fileSize)
        }
        revision = hash.finalize()
        guard self.file(manifest.entry) != nil else { throw WebWidgetError.noEntry(manifest.entry) }
    }

    /// A file of the widget; nil for everything outside its folder.
    public func file(_ path: String) -> URL? {
        let parts = path.split(separator: "/")
        guard !parts.isEmpty, !parts.contains(where: { $0.hasPrefix(".") || $0.contains("\0") }) else { return nil }
        let url = folder.appending(path: parts.joined(separator: "/"))
        // A link that was put there after the check.
        guard url.resolvingSymlinksInPath().path == url.path, (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { return nil }
        return url
    }

    /// All widgets in a folder, sorted by name of the folder, and what is wrong with the others.
    public static func scan(_ folder: URL) -> (widgets: [WebWidget], problems: [String: WebWidgetError]) {
        var widgets: [WebWidget] = [], problems: [String: WebWidgetError] = [:]
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { !$0.hasPrefix(".") }.sorted()
        for name in names {
            let url = folder.appending(path: name)
            guard (try? url.resolvingSymlinksInPath().resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else { continue }
            do {
                let widget = try WebWidget(folder: url)
                if widgets.contains(where: { $0.id == widget.id }) { problems[name] = .manifest("id") } else { widgets.append(widget) }
            } catch { problems[name] = error as? WebWidgetError ?? .noManifest }
        }
        return (widgets, problems)
    }

    private static func field(_ error: DecodingError) -> String {
        func name(_ path: [any CodingKey]) -> String { path.map { $0.intValue.map(String.init) ?? $0.stringValue }.joined(separator: ".") }
        return switch error {
        case let .keyNotFound(key, context): name(context.codingPath + [key])
        case let .typeMismatch(_, context), let .valueNotFound(_, context): name(context.codingPath)
        case let .dataCorrupted(context): context.codingPath.isEmpty && !context.debugDescription.contains(" ") ? context.debugDescription : name(context.codingPath)
        @unknown default: ""
        }
    }
}
