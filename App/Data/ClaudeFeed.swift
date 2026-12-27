import Foundation
import GlasdeckKit
import os

/// Sessions and usage limits of Claude Code on this Mac. Asks only the installed program and
/// its status line; the login of the user is never read.
@Observable @MainActor
final class ClaudeFeed {
    enum Problem { case notInstalled, failed }

    struct Topics: OptionSet {
        let rawValue: Int
        static let sessions = Self(rawValue: 1), limits = Self(rawValue: 2)
    }

    private(set) var sessions: [ClaudeSession]?
    private(set) var problem: Problem?
    private(set) var limits: ClaudeLimits?

    @ObservationIgnored private let folder: URL
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private let log = Logger(subsystem: "de.feltedred.glasdeck", category: "claude")

    init(folder: URL) { self.folder = folder }

    var needed: Topics = [] {
        didSet {
            guard needed != oldValue else { return }
            loop?.cancel()
            if needed.contains(.limits) { installScript() }
            loop = needed.isEmpty ? nil : Task { [weak self, needed] in
                while !Task.isCancelled {
                    if needed.contains(.limits) { self?.readLimits() }
                    if needed.contains(.sessions) { await self?.readSessions() }
                    try? await Task.sleep(for: .seconds(5), tolerance: .seconds(1))
                }
            }
        }
    }

    // MARK: - Sessions

    /// Apps started from the Finder do not know the PATH of the shell.
    private static var program: URL? {
        [URL.homeDirectory.appending(path: ".local/bin/claude"), URL(filePath: "/opt/homebrew/bin/claude"), URL(filePath: "/usr/local/bin/claude")]
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    private func readSessions() async {
        guard let program = Self.program else { sessions = nil; problem = .notInstalled; return }
        do {
            let new = try ClaudeSession.decode(try await Self.list(program))
            if new != sessions { sessions = new }
            problem = nil
        } catch {
            log.error("sessions: \(error.localizedDescription, privacy: .public)")
            sessions = nil
            problem = .failed
        }
    }

    @concurrent nonisolated private static func list(_ program: URL) async throws -> Data {
        let process = Process(), output = Pipe()
        process.executableURL = program
        process.arguments = ["agents", "--json"]
        process.currentDirectoryURL = .homeDirectory
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let timeout = Task { try await Task.sleep(for: .seconds(10)); process.terminate() }
        defer { timeout.cancel() }
        let data = try output.fileHandleForReading.readToEnd() ?? Data()
        process.waitUntilExit()
        return data
    }

    // MARK: - Limits

    private var script: URL { folder.appending(path: ClaudeLimits.scriptName) }

    private func readLimits() {
        let file = folder.appending(path: ClaudeLimits.fileName)
        guard let data = FileManager.default.contents(atPath: file.path), !data.isEmpty else { limits = nil; return }
        do {
            let new = try JSONDecoder().decode(ClaudeLimits.self, from: data)
            if new != limits { limits = new }
        } catch {
            log.error("limits: \(error.localizedDescription, privacy: .public)")
            limits = nil
        }
    }

    /// Outside the app, so that the status line keeps working when the app is moved.
    private func installScript() {
        let data = Data(ClaudeLimits.script.utf8)
        guard FileManager.default.contents(atPath: script.path) != data else { return }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: script, options: .atomic)
        } catch { log.error("status line script: \(error.localizedDescription, privacy: .public)") }
    }

    /// Entry for `~/.claude/settings.json`, or nil if it is already there. The user adds it:
    /// the file belongs to Claude Code.
    func statusLineEntry() -> String? {
        struct Settings: Decodable {
            struct StatusLine: Decodable { var command: String? }
            var statusLine: StatusLine?
        }
        let file = URL.homeDirectory.appending(path: ".claude/settings.json")
        let before = FileManager.default.contents(atPath: file.path).flatMap { try? JSONDecoder().decode(Settings.self, from: $0) }?.statusLine?.command
        if before?.contains(ClaudeLimits.scriptName) == true, before?.contains("Glasdeck") == true { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes, .sortedKeys]
        let value = try? encoder.encode(["type": "command", "command": ClaudeLimits.command(script: script.path, before: before)])
        return value.map { "\"statusLine\": " + String(decoding: $0, as: UTF8.self) }
    }
}
