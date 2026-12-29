import Foundation
import GlasdeckKit
import os

/// The web widgets in the folder of this computer.
@Observable @MainActor
final class WebWidgetStore {
    private(set) var installed: [WebWidget] = []
    /// By name of the folder.
    private(set) var problems: [String: WebWidgetError] = [:]
    /// Counts permissions given and taken, so that the widgets notice.
    private var decisions = 0

    let folder: URL
    @ObservationIgnored var onChange: () -> Void = {}
    @ObservationIgnored private let approved = ApprovedList(key: "approvedWebWidgets")
    /// Counts the scans asked for, so that an older one cannot undo an installation.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private let log = Logger(subsystem: "de.feltedred.glasdeck", category: "web")
    @ObservationIgnored private var watcher: Task<Void, Never>?

    init(folder: URL) {
        self.folder = folder
        writeSchema()
        (installed, problems) = WebWidget.scan(folder)
    }

    subscript(id: String) -> WebWidget? { installed.first { $0.id == id } }

    /// While the settings are open, a changed file shows up at once.
    var watches = false {
        didSet {
            guard watches != oldValue else { return }
            watcher?.cancel()
            // ponytail: looks every two seconds; FSEvents would not follow a linked folder.
            watcher = !watches ? nil : Task { [weak self] in
                while !Task.isCancelled, let folder = self?.folder, let generation = self?.generation {
                    let found = await Self.scan(folder)
                    if Task.isCancelled { return }
                    if self?.generation == generation { self?.use(found) }
                    try? await Task.sleep(for: .seconds(2))
                }
            }
        }
    }

    @concurrent nonisolated private static func scan(_ folder: URL) async -> (widgets: [WebWidget], problems: [String: WebWidgetError]) { WebWidget.scan(folder) }

    func reload() {
        generation += 1
        use(WebWidget.scan(folder))
    }

    private func use(_ found: (widgets: [WebWidget], problems: [String: WebWidgetError])) {
        if found.problems != problems { problems = found.problems }
        guard found.widgets != installed else { return }
        installed = found.widgets
        onChange()
    }

    // MARK: - Install

    /// Copies the widget. One with the same ID goes to the trash.
    func install(_ source: URL) throws -> String {
        let access = source.startAccessingSecurityScopedResource(), files = FileManager.default
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        let widget = try WebWidget(folder: source)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        writeSchema()
        let target = folder.appending(path: widget.id, directoryHint: .isDirectory)
        guard target.resolvingSymlinksInPath().path != widget.folder.path else { return widget.id }
        // Another widget in the folder of this name, put there by hand.
        if let other = try? WebWidget(folder: target), other.id != widget.id { throw WebWidgetError.taken(widget.id) }
        // Copied first, so that a failure leaves the old one in place.
        let copy = folder.appending(path: ".new-\(UUID().uuidString)", directoryHint: .isDirectory)
        try files.copyItem(at: widget.folder, to: copy)
        do {
            if let old = self[widget.id] { try trash(old) }
            // One that could not be read is in the way as well.
            if (try? target.checkResourceIsReachable()) == true { try files.trashItem(at: target, resultingItemURL: nil) }
            try files.moveItem(at: copy, to: target)
        } catch {
            try? files.removeItem(at: copy)
            throw error
        }
        reload()
        return widget.id
    }

    /// Next to the widgets, so that a manifest can name it as `../manifest.schema.json` and a text editor knows the fields.
    private func writeSchema() {
        guard FileManager.default.fileExists(atPath: folder.path), let source = Bundle.main.url(forResource: "manifest.schema", withExtension: "json") else { return }
        let target = folder.appending(path: "manifest.schema.json")
        do {
            let data = try Data(contentsOf: source)
            if (try? Data(contentsOf: target)) != data { try data.write(to: target, options: .atomic) }
        } catch { log.error("schema not written: \(error.localizedDescription, privacy: .public)") }
    }

    /// The example of the app, as a start for own widgets.
    func installExample() throws -> String {
        // It may have been edited since.
        if self["de.feltedred.example"] != nil { return "de.feltedred.example" }
        let folder = URL.temporaryDirectory.appending(path: "glasdeck-example-\(UUID().uuidString)", directoryHint: .isDirectory), files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: folder) }
        for (name, type) in [("manifest", "json"), ("index", "html")] {
            guard let file = Bundle.main.url(forResource: name, withExtension: type) else { throw CocoaError(.fileNoSuchFile) }
            try files.copyItem(at: file, to: folder.appending(path: "\(name).\(type)"))
        }
        return try install(folder)
    }

    func remove(_ widget: WebWidget) throws {
        try trash(widget)
        reload()
    }

    /// The entry in the folder of Glasdeck; if that is a link, the linked folder stays.
    private func trash(_ widget: WebWidget) throws {
        let entries = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        for entry in entries where entry.resolvingSymlinksInPath().path == widget.folder.path { try FileManager.default.trashItem(at: entry, resultingItemURL: nil) }
    }

    // MARK: - Permissions

    func isAllowed(_ manifest: WebManifest) -> Bool {
        _ = decisions
        return !manifest.needsApproval || approved.contains(manifest.approvalKey)
    }

    func allow(_ manifest: WebManifest, _ allowed: Bool = true) {
        if allowed { approved.insert(manifest.approvalKey) } else { approved.remove(manifest.approvalKey) }
        decisions += 1
    }
}

func describe(_ error: WebWidgetError) -> String {
    switch error {
    case .noManifest: String(localized: "There is no readable manifest.json in the folder.")
    case let .manifest(field): String(localized: "manifest.json is not valid: \(field)")
    case let .noEntry(name): String(localized: "The file \(name) is missing.")
    case let .link(name): String(localized: "Links to other files are not allowed: \(name)")
    case let .taken(name): String(localized: "The folder \(name) already contains another web widget.")
    case .tooLarge: String(localized: "The widget is too large. Up to 500 files and 20 MB are allowed.")
    }
}
