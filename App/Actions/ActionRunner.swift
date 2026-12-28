import AppKit
import ApplicationServices
import CoreAudio
import AudioToolbox
import CryptoKit
import GlasdeckKit
import os
import SwiftUI

/// Runs the actions of the keys and remembers for a moment how it went.
@Observable @MainActor
final class ActionRunner {
    enum Result: Equatable { case running, done, failed(String) }

    enum Failure: LocalizedError {
        case notSetUp, notAllowed, message(String)
        var errorDescription: String? {
            switch self {
            case .notSetUp: String(localized: "The action is not set up.")
            case .notAllowed: String(localized: "Glasdeck may not press keys yet. Allow it in the settings under Connections.")
            case let .message(text): text
            }
        }
    }

    private(set) var results: [UUID: Result] = [:]
    @ObservationIgnored unowned let model: AppModel
    @ObservationIgnored private let log = Logger(subsystem: "de.feltedred.glasdeck", category: "action")

    init(model: AppModel) { self.model = model }

    /// - Parameter id: widget that shows the result.
    func run(_ action: Action, for id: UUID) {
        guard results[id] != .running else { return }
        results[id] = .running
        Task {
            do {
                try await perform(action)
                results[id] = .done
            } catch {
                log.error("\(action.kind.rawValue, privacy: .public) failed: \(error.localizedDescription, privacy: .private)")
                results[id] = .failed(error is ConnectionError ? describe(error) : error.localizedDescription)
            }
            let shown = results[id]
            try? await Task.sleep(for: .seconds(shown == .done ? 0.8 : 4))
            if results[id] == shown { results[id] = nil }
        }
    }

    private func perform(_ action: Action) async throws {
        let target = action.target.trimmingCharacters(in: .whitespacesAndNewlines)
        switch action.kind {
        case .none: throw Failure.notSetUp
        case .url:
            // Files are opened by the app action only, so that a link cannot start a program.
            guard let url = URL(string: target.contains(":") ? target : "https://" + target), let scheme = url.scheme?.lowercased(), scheme != "file", !target.isEmpty else { throw Failure.notSetUp }
            _ = try await NSWorkspace.shared.open(url, configuration: .init())
        case .app:
            guard target.hasSuffix(".app"), FileManager.default.fileExists(atPath: target) else { throw Failure.message(String(localized: "The app was not found.")) }
            _ = try await NSWorkspace.shared.openApplication(at: URL(filePath: target), configuration: .init())
        case .shortcut:
            guard !target.isEmpty else { throw Failure.notSetUp }
            try await Self.launch("/usr/bin/shortcuts", ["run", target])
        case .shell:
            guard !target.isEmpty else { throw Failure.notSetUp }
            guard ShellApproval.confirm(target) else { throw Failure.message(String(localized: "The command was not allowed.")) }
            try await Self.launch("/bin/zsh", ["-lc", target])
        case .hotkey:
            guard let hotkey = action.hotkey else { throw Failure.notSetUp }
            try press(hotkey)
        case .media: try await media(action.media)
        case .page:
            guard let index = model.profile.pages.firstIndex(where: { $0.id == action.page }) else { throw Failure.notSetUp }
            withAnimation(.snappy(duration: 0.35)) { model.go(to: index) }
        case .homeAssistant:
            guard let connection = model.connections[action.connection], connection.kind == .homeAssistant, !action.method.isEmpty else { throw Failure.notSetUp }
            guard connection.isOn else { throw Failure.message(String(localized: "The connection is switched off.")) }
            try await model.connections.client(connection).call(action.method, entity: target)
            model.connections.refresh(connection.id)
        case .http: try await http(action, target)
        }
    }

    private func http(_ action: Action, _ target: String) async throws {
        guard let url = URL(string: target), ["http", "https"].contains(url.scheme?.lowercased()) else { throw Failure.notSetUp }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = action.method.isEmpty ? "GET" : action.method
        if !action.body.isEmpty, request.httpMethod != "GET" {
            request.httpBody = Data(action.body.utf8)
            let isJSON = (try? JSONSerialization.jsonObject(with: Data(action.body.utf8))) != nil
            request.setValue(isJSON ? "application/json" : "text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type")
        }
        let (_, response) = try await URLSession(configuration: .ephemeral).data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw ConnectionError.status(status) }
    }

    // MARK: - Programs

    @concurrent nonisolated private static func launch(_ path: String, _ arguments: [String]) async throws {
        let process = Process(), errors = Pipe()
        process.executableURL = URL(filePath: path)
        process.arguments = arguments
        process.currentDirectoryURL = .homeDirectory
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errors
        try process.run()
        // Reads until the program ends. A program it leaves running in the background may keep the pipe open.
        let text = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let line = text.split(separator: "\n").last.map(String.init) ?? ""
            throw Failure.message(String(localized: "Error \(process.terminationStatus). \(String(line.prefix(120)))"))
        }
    }

    // MARK: - Keys and media

    static var mayPressKeys: Bool { AXIsProcessTrusted() }

    /// macOS ignores the request if it was denied recently, so the list is opened as well.
    static func requestKeyPermission() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    private func press(_ hotkey: Hotkey) throws {
        guard Self.mayPressKeys else { throw Failure.notAllowed }
        let source = CGEventSource(stateID: .hidSystemState)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: hotkey.keyCode, keyDown: down)
            event?.flags = CGEventFlags(rawValue: UInt64(hotkey.modifiers))
            event?.post(tap: .cghidEventTap)
        }
    }

    private func media(_ command: Action.Media) async throws {
        switch command {
        case .playPause, .next, .previous:
            let sent = await model.media.send(command == .playPause ? .playPause : command == .next ? .next : .previous)
            if !sent { throw Failure.message(model.media.isRefused ? String(localized: "macOS does not allow Glasdeck to control the player.") : String(localized: "No player is running.")) }
        case .volumeUp: try Volume.change(by: 1 / 16)
        case .volumeDown: try Volume.change(by: -1 / 16)
        case .mute: try Volume.toggleMute()
        }
    }
}

/// Volume of the current output device.
private enum Volume {
    private static func device() throws -> AudioDeviceID {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var device = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
        try check(AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device))
        return device
    }

    /// Displays and some interfaces have no volume that can be changed.
    private static func check(_ status: OSStatus) throws {
        guard status == noErr else { throw ActionRunner.Failure.message(String(localized: "The output device does not support this.")) }
    }

    static func change(by step: Float32) throws {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
        let device = try device()
        var volume = Float32(0), size = UInt32(MemoryLayout<Float32>.size)
        try check(AudioObjectGetPropertyData(device, &address, 0, nil, &size, &volume))
        volume = min(max(volume + step, 0), 1)
        try check(AudioObjectSetPropertyData(device, &address, 0, nil, size, &volume))
    }

    static func toggleMute() throws {
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
        let device = try device()
        var muted = UInt32(0), size = UInt32(MemoryLayout<UInt32>.size)
        try check(AudioObjectGetPropertyData(device, &address, 0, nil, &size, &muted))
        muted = muted == 0 ? 1 : 0
        try check(AudioObjectSetPropertyData(device, &address, 0, nil, size, &muted))
    }
}

/// Every shell command has to be confirmed once with its full text before it runs, because
/// profiles can come from other people. The list stays on this computer, outside the profile.
enum ShellApproval {
    private static let list = ApprovedList(key: "approvedCommands")

    static func isApproved(_ command: String) -> Bool { list.contains(command) }

    static func confirm(_ command: String) -> Bool {
        if isApproved(command) { return true }
        let alert = NSAlert()
        alert.messageText = String(localized: "Allow this shell command?")
        alert.informativeText = String(localized: "It runs with your rights. Glasdeck asks once for each command.")
        let text = NSTextView(frame: NSRect(x: 0, y: 0, width: 420, height: 120))
        text.string = command
        text.isEditable = false
        text.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        let scroll = NSScrollView(frame: text.frame)
        scroll.documentView = text
        scroll.hasVerticalScroller = true
        alert.accessoryView = scroll
        // The safe choice is the default.
        alert.addButton(withTitle: String(localized: "Cancel"))
        let allow = alert.addButton(withTitle: String(localized: "Allow"))
        allow.keyEquivalent = ""
        NSApp.activate()
        guard alert.runModal() == .alertSecondButtonReturn else { return false }
        list.insert(command)
        return true
    }
}

/// What the user has allowed on this computer, stored as fingerprints outside the profile.
struct ApprovedList {
    let key: String

    private var stored: [String] { UserDefaults.standard.stringArray(forKey: key) ?? [] }
    private func hash(_ text: String) -> String { SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined() }

    func contains(_ text: String) -> Bool { stored.contains(hash(text)) }
    func insert(_ text: String) { if !contains(text) { UserDefaults.standard.set(stored + [hash(text)], forKey: key) } }
    func remove(_ text: String) { UserDefaults.standard.set(stored.filter { $0 != hash(text) }, forKey: key) }
}
