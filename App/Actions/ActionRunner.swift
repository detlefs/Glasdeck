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
            try await model.connections.client(connection, asks: true).call(action.method, entity: target)
            model.connections.refresh(connection.id)
        case .http: try await http(action, target)
        }
    }

    private func http(_ action: Action, _ target: String) async throws {
        guard let url = URL(string: target), ["http", "https"].contains(url.scheme?.lowercased()) else { throw Failure.notSetUp }
        var request = URLRequest(url: url, timeoutInterval: 20)
        let methods = ["GET", "POST", "PUT", "PATCH", "DELETE"], method = action.method.isEmpty ? "GET" : action.method
        guard methods.contains(method) else { throw Failure.notSetUp }
        request.httpMethod = method
        if !action.body.isEmpty, request.httpMethod != "GET" {
            request.httpBody = Data(action.body.utf8)
            let isJSON = (try? JSONSerialization.jsonObject(with: Data(action.body.utf8))) != nil
            request.setValue(isJSON ? "application/json" : "text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type")
        }
        guard HTTPApproval.confirm(request) else { throw Failure.message(String(localized: "The request was not allowed.")) }
        let (_, response) = try await URLSession(configuration: .ephemeral).data(for: request, delegate: SameHost())
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw ConnectionError.status(status) }
    }

    /// The user has allowed one address, so a redirect must not lead to another server.
    private final class SameHost: NSObject, URLSessionTaskDelegate {
        nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? {
            WebFetcher.mayRedirect(from: task.originalRequest?.url, to: request.url) ? request : nil
        }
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
        guard ApprovalQuestion(String(localized: "Allow this shell command?"), String(localized: "It runs with your rights. Glasdeck asks once for each command."), text: command).ask() else { return false }
        list.insert(command)
        return true
    }
}

/// The same for HTTP requests, which could otherwise reach devices in the home network.
enum HTTPApproval {
    private static let list = ApprovedList(key: "approvedRequests")

    private static func parts(_ request: URLRequest) -> [String] {
        [request.httpMethod ?? "GET", request.url?.absoluteString ?? "", request.httpBody.map { String(decoding: $0, as: UTF8.self) } ?? ""]
    }

    /// As JSON, so that the end of the address cannot be taken for the start of the body.
    private static func key(_ request: URLRequest) -> String { String(decoding: (try? JSONEncoder().encode(parts(request))) ?? Data(), as: UTF8.self) }

    static func isApproved(_ request: URLRequest) -> Bool { list.contains(key(request)) }

    static func confirm(_ request: URLRequest) -> Bool {
        if isApproved(request) { return true }
        let parts = parts(request), text = "\(parts[0]) \(parts[1])" + (parts[2].isEmpty ? "" : "\n\n" + parts[2])
        guard ApprovalQuestion(String(localized: "Allow this HTTP request?"), String(localized: "It can change something on the server or on a device in your home network. Glasdeck asks once for each request."), text: text).ask() else { return false }
        list.insert(key(request))
        return true
    }

    #if DEBUG
    static func allow(_ request: URLRequest, _ allowed: Bool) { if allowed { list.insert(key(request)) } else { list.remove(key(request)) } }
    #endif
}

/// Shows text from a profile. It can only be allowed after its end has been on the screen.
@MainActor
final class ApprovalQuestion: NSObject {
    let allow: NSButton
    let scroll: NSScrollView
    private let alert = NSAlert()

    /// While it opens, the alert gives the focus to the first view and scrolls to its middle, which would hide the beginning.
    /// Afterwards the tab key reaches the text, so that it can be scrolled without a mouse.
    private final class LateTextView: NSTextView {
        var isOpen = false
        override var canBecomeKeyView: Bool { isOpen && super.canBecomeKeyView }
    }

    init(_ question: String, _ note: String, text: String) {
        let shown = VisibleText.show(text)
        scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 420, height: 160))
        // Always visible, because it is the sign that there is more.
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .legacy
        let view = LateTextView(frame: NSRect(origin: .zero, size: scroll.contentSize))
        view.isEditable = false
        view.isRichText = false
        view.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        view.string = shown
        if let container = view.textContainer { view.layoutManager?.ensureLayout(for: container) }
        view.sizeToFit()
        scroll.documentView = view
        alert.messageText = question
        alert.informativeText = note + "\n" + String(localized: "Lines: \(text.unicodeScalars.count { $0 == "\n" } + 1), characters: \(text.count). Scroll to the end to allow it.")
        alert.accessoryView = scroll
        // The safe choice is the default.
        alert.addButton(withTitle: String(localized: "Cancel"))
        allow = alert.addButton(withTitle: String(localized: "Allow"))
        allow.keyEquivalent = ""
        super.init()
        view.scroll(.zero)
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        allow.isEnabled = false
        scrolled()
    }

    @objc private func scrolled() {
        guard let view = scroll.documentView else { return }
        if scroll.contentView.bounds.maxY >= view.frame.height - 2 { allow.isEnabled = true }
    }

    func ask() -> Bool {
        NSApp.activate()
        RunLoop.main.perform(inModes: [.modalPanel]) { [scroll] in MainActor.assumeIsolated { (scroll.documentView as? LateTextView)?.isOpen = true } }
        return alert.runModal() == .alertSecondButtonReturn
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
