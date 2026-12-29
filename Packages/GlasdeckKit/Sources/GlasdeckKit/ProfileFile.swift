import Foundation

public enum ProfileError: Error, Equatable {
    case notAProfile
    /// Written by a newer version of the app.
    case newerVersion(Int)
    case tooLarge
    case damaged(String)
}

/// Reading and writing of profiles and themes. Files can come from other people, so everything
/// is checked and clamped.
public enum ProfileFile {
    static let maxBytes = 40_000_000
    static let maxImageBytes = 3_000_000
    static let maxKeyImageBytes = 400_000
    public static let maxParts = 12

    fileprivate struct Header: Decodable {
        var format: String?
        var version: Int?
    }

    public static func encode(_ profile: Profile) throws -> Data { try encoder.encode(profile) }

    public static func decode(_ data: Data) throws -> Profile {
        try checkHeader(data, format: Profile.format, version: Profile.currentVersion)
        // Version 3 is converted by `Profile.migrateGrid`, which needs the display.
        return try sanitize(parse(Profile.self, data))
    }

    private struct ThemeFile: Codable {
        var format = Theme.format
        var version = 1
        var theme: Theme
    }

    public static func encode(_ theme: Theme) throws -> Data { try encoder.encode(ThemeFile(theme: theme)) }

    public static func decodeTheme(_ data: Data) throws -> Theme {
        try checkHeader(data, format: Theme.format, version: 1)
        return sanitize(try parse(ThemeFile.self, data).theme)
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return encoder
    }

    private static func checkHeader(_ data: Data, format: String, version: Int) throws {
        guard data.count <= maxBytes else { throw ProfileError.tooLarge }
        guard let header = try? JSONDecoder().decode(Header.self, from: data), header.format == format, let found = header.version else {
            throw ProfileError.notAProfile
        }
        if found > version { throw ProfileError.newerVersion(found) }
        if format == Profile.format, found < 3 { throw ProfileError.notAProfile }
    }

    private static func parse<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch let DecodingError.dataCorrupted(context), let DecodingError.typeMismatch(_, context), let DecodingError.keyNotFound(_, context), let DecodingError.valueNotFound(_, context) {
            throw ProfileError.damaged(context.codingPath.map { $0.intValue.map(String.init) ?? $0.stringValue }.joined(separator: "."))
        }
    }

    // MARK: - Limits

    private static func clamp<T: Comparable>(_ value: T, _ range: ClosedRange<T>) -> T { min(max(value, range.lowerBound), range.upperBound) }

    private static func sanitize(_ theme: Theme) -> Theme {
        var theme = theme
        theme.name = String(theme.name.prefix(40))
        theme.tint = clamp(theme.tint, 0...1)
        theme.radius = clamp(theme.radius, 0...0.5)
        return theme
    }

    static func sanitize(_ profile: Profile) throws -> Profile {
        var profile = profile
        guard (1...50).contains(profile.pages.count) else { throw ProfileError.damaged("pages") }
        profile.cell = clamp(profile.cell, CellGrid.cellRange)
        profile.navigation.rotation = clamp(profile.navigation.rotation, 0...3600)
        profile.navigation.items = Array(profile.navigation.items.prefix(8))
        profile.theme = sanitize(profile.theme)
        profile.night.start = clamp(profile.night.start, 0...1439)
        profile.night.end = clamp(profile.night.end, 0...1439)
        profile.night.strength = clamp(profile.night.strength, Night.strengthRange)
        var ids = Set<UUID>()
        func unique(_ id: UUID) -> UUID {
            let id = ids.contains(id) ? UUID() : id
            ids.insert(id)
            return id
        }
        for p in profile.pages.indices {
            var page = profile.pages[p]
            page.id = unique(page.id)
            page.name = String(page.name.prefix(60))
            page.background.dim = clamp(page.background.dim, 0...0.8)
            if (page.background.image?.count ?? 0) > maxImageBytes { throw ProfileError.tooLarge }
            page.widgets = Array(page.widgets.prefix(200))
            page.apps = page.apps.prefix(20).map { String($0.prefix(200)) }
            for w in page.widgets.indices {
                var widget = page.widgets[w]
                widget.id = unique(widget.id)
                widget.title = String(widget.title.prefix(60))
                widget.rate = clamp(widget.rate, 1...60)
                widget.tint = widget.tint.map { clamp($0, 0...1) }
                widget.place = Placement(x: clamp(widget.place.x, 0...999), y: clamp(widget.place.y, 0...999), w: clamp(widget.place.w, 1...999), h: clamp(widget.place.h, 1...999))
                widget.options.warning = clamp(widget.options.warning, 30...120)
                widget.options.text = String(widget.options.text.prefix(4000))
                widget.options.cityName = String(widget.options.cityName.prefix(60))
                widget.options.entities = Array(widget.options.entities.prefix(50))
                let chosen = Set(widget.options.entities)
                widget.options.names = widget.options.names.filter { chosen.contains($0.key) && !$0.value.isEmpty }.mapValues { String($0.prefix(60)) }
                widget.options.key.label = String(widget.options.key.label.prefix(60))
                if (widget.options.key.image?.count ?? 0) > maxKeyImageBytes { throw ProfileError.tooLarge }
                widget.options.parts = widget.options.parts.prefix(maxParts).map { part in
                    var part = part
                    part.id = unique(part.id)
                    part.label = String(part.label.prefix(60))
                    part.unit = String(part.unit.prefix(12))
                    part.decimals = clamp(part.decimals, 0...4)
                    part.source.reading = String(part.source.reading.prefix(200))
                    part.source.address = String(part.source.address.prefix(2000))
                    part.source.path = String(part.source.path.prefix(300))
                    part.source.every = clamp(part.source.every, 5...86400)
                    return part
                }
                widget.options.webWidget = String(widget.options.webWidget.prefix(100))
                if widget.options.settings.count > 50 { widget.options.settings = [:] }
                widget.options.settings = widget.options.settings.mapValues { if case let .text(text) = $0 { .text(String(text.prefix(1000))) } else { $0 } }
                page.widgets[w] = widget
            }
            profile.pages[p] = page
        }
        return profile
    }
}

/// Profiles on disk, one per display, with a daily backup.
public struct ProfileStorage: Sendable {
    public enum Loaded: Equatable, Sendable {
        case profile(Profile)
        case missing
        /// The file stays untouched, and nothing may be saved over it.
        case newer(Int)
        /// The file was moved aside to this location.
        case damaged(URL)
    }

    public static let keptBackups = 14
    public let folder: URL

    public init(folder: URL) { self.folder = folder }

    public static var standard: ProfileStorage {
        ProfileStorage(folder: URL.applicationSupportDirectory.appending(path: "Glasdeck", directoryHint: .isDirectory))
    }

    func file(_ key: String) -> URL { folder.appending(path: "profiles/\(key).json") }
    func backupFolder(_ key: String) -> URL { folder.appending(path: "backups/\(key)", directoryHint: .isDirectory) }

    public func load(_ key: String) throws -> Loaded {
        let url = file(key)
        guard FileManager.default.fileExists(atPath: url.path) else { return .missing }
        let data = try Data(contentsOf: url)
        do {
            return .profile(try ProfileFile.decode(data))
        } catch let ProfileError.newerVersion(version) {
            return .newer(version)
        } catch is ProfileError {
            let aside = url.deletingPathExtension().appendingPathExtension("damaged-\(Int(Date.now.timeIntervalSince1970)).json")
            try FileManager.default.moveItem(at: url, to: aside)
            return .damaged(aside)
        }
    }

    /// Keeps the state before the first change of a day.
    public func save(_ profile: Profile, key: String, now: Date = .now) throws {
        let url = file(key), files = FileManager.default
        try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if files.fileExists(atPath: url.path) {
            let backups = backupFolder(key), day = now.formatted(.iso8601.year().month().day())
            try files.createDirectory(at: backups, withIntermediateDirectories: true)
            var backup = backups.appending(path: "\(day).json")
            // The last state in an older format is always kept as well.
            if let version = try? JSONDecoder().decode(ProfileFile.Header.self, from: Data(contentsOf: url)).version, version < Profile.currentVersion {
                backup = backups.appending(path: "\(day) (format \(version)).json")
            }
            if !files.fileExists(atPath: backup.path) {
                try files.copyItem(at: url, to: backup)
                for old in try self.backups(key).dropFirst(Self.keptBackups) { try files.removeItem(at: old) }
            }
        }
        try ProfileFile.encode(profile).write(to: url, options: .atomic)
    }

    /// Newest first.
    public func backups(_ key: String) throws -> [URL] {
        let folder = backupFolder(key)
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
}

/// Undo and redo for a value. Changes with the same key in quick succession, such as dragging a
/// slider or typing, count as one step.
public struct History<Value: Equatable & Sendable>: Sendable {
    static var limit: Int { 100 }
    public private(set) var value: Value
    private var past: [Value] = []
    private var future: [Value] = []
    private var lastKey: String?
    private var lastTime: TimeInterval = 0

    public init(_ value: Value) { self.value = value }

    public var canUndo: Bool { !past.isEmpty }
    public var canRedo: Bool { !future.isEmpty }

    public mutating func change(_ new: Value, key: String? = nil, at time: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        guard new != value else { return }
        if key == nil || key != lastKey || time - lastTime > 1 || past.isEmpty {
            past.append(value)
            if past.count > Self.limit { past.removeFirst() }
        }
        future = []
        value = new
        lastKey = key
        lastTime = time
    }

    public mutating func undo() {
        guard let previous = past.popLast() else { return }
        future.append(value)
        value = previous
        lastKey = nil
    }

    public mutating func redo() {
        guard let next = future.popLast() else { return }
        past.append(value)
        value = next
        lastKey = nil
    }
}
