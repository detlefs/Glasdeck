import GlasdeckKit
import os
import SwiftUI
import UniformTypeIdentifiers
import WebKit

extension EnvironmentValues {
    /// Off for pages that are too far away to come into view; their web widgets rest.
    @Entry var isNearby = true
}

struct WebWidgetView: View {
    let widget: Widget, title: String, model: AppModel
    @Environment(\.style) private var style
    @Environment(\.metrics) private var m
    @Environment(\.isNearby) private var isNearby
    @State private var tap: WebTap?

    var body: some View {
        let symbol = widget.kind.symbol, id = widget.options.webWidget
        if id.isEmpty {
            Unavailable(title: title, symbol: symbol, message: "Choose a web widget in the settings.")
        } else if let web = model.web[id] {
            if model.web.isAllowed(web.manifest) {
                VStack(alignment: .leading, spacing: m.gap) {
                    // The widget itself has a name; a second title only if the user wants one.
                    if !widget.title.isEmpty, m.h > 1 { Header(title: title, symbol: symbol) }
                    WebHost(web: web, widget: widget, model: model, update: update(web), tap: tap)
                        .id(web.revision)
                        .opacity(isNearby ? 1 : 0)
                        // The web view gets no events of its own: a swipe has to reach the page, and the window is never key.
                        .allowsHitTesting(false)
                        .overlay { Color.clear.contentShape(.rect).onTapGesture { tap = WebTap(point: $0) } }
                }
            } else {
                Unavailable(title: title, symbol: symbol, message: "Allow this widget in the settings.")
            }
        } else {
            Unavailable(title: title, symbol: symbol, message: "This web widget is not installed on this Mac.")
        }
    }

    private func update(_ web: WebWidget) -> WebUpdate {
        let settings = web.manifest.settings.map { ($0.key, $0.value(widget.options.settings[$0.key])) }
        let values = web.manifest.values
        // Reading the sample only here keeps widgets without values from being redrawn every second.
        let sample = values.isEmpty || !isNearby ? nil : model.system.data.sample
        return WebUpdate(settings: Dictionary(uniqueKeysWithValues: settings), values: sample.map { sample in Dictionary(uniqueKeysWithValues: values.map { ($0.rawValue, $0.read(sample)) }) },
                         theme: [
                             "color-scheme": style.dark ? "dark" : "light", "--text": "\(m.text)px", "--unit": "\(m.unit)px",
                             "--accent": style.accent.css, "--ink": style.ink.css, "--muted": style.muted.css, "--track": style.track.css, "--line": style.line.css, "--ok": style.ok.css, "--warning": style.warning.css,
                         ])
    }
}

struct WebTap: Equatable {
    let id = UUID()
    let time = ProcessInfo.processInfo.systemUptime
    let point: CGPoint
}

/// What the widget is told; only the parts that have changed are sent.
struct WebUpdate: Equatable {
    var settings: [String: SettingValue]
    /// nil while the page is out of sight.
    var values: [String: Double?]?
    var theme: [String: String]
}

private extension Color {
    var css: String {
        guard let rgb = NSColor(self).usingColorSpace(.sRGB) else { return "currentColor" }
        return String(format: "rgba(%.0f, %.0f, %.0f, %.3f)", rgb.redComponent * 255, rgb.greenComponent * 255, rgb.blueComponent * 255, rgb.alphaComponent)
    }
}

/// A web view that is cut off from the network, the disk and everything else but the bridge in glasdeck.js.
struct WebHost: NSViewRepresentable {
    let web: WebWidget, widget: Widget, model: AppModel, update: WebUpdate, tap: WebTap?

    func makeCoordinator() -> WebWidgetHost { WebWidgetHost(web: web, widget: widget.id, model: model) }
    func makeNSView(context: Context) -> WKWebView { context.coordinator.view }

    func updateNSView(_ view: WKWebView, context: Context) {
        // A hidden web view slows its timers down and draws nothing.
        view.isHidden = !context.environment.isNearby
        context.coordinator.send(update)
        context.coordinator.send(tap)
    }

    static func dismantleNSView(_ view: WKWebView, coordinator: WebWidgetHost) { coordinator.stop() }
}

/// A page can ask for the keyboard focus and would then read what is typed in the settings, see `SettingsWindow`.
final class SilentWebView: WKWebView {
    override var acceptsFirstResponder: Bool { false }
    override func becomeFirstResponder() -> Bool { false }
}

/// Keeps the focus where it is when a web widget in the preview asks for it.
final class SettingsWindow: NSWindow {
    override func makeFirstResponder(_ responder: NSResponder?) -> Bool {
        var view = responder as? NSView
        while let current = view {
            if current is SilentWebView { return false }
            view = current.superview
        }
        return super.makeFirstResponder(responder)
    }
}

@MainActor
final class WebWidgetHost: NSObject, WKNavigationDelegate, WKURLSchemeHandler, WKScriptMessageHandlerWithReply {
    static let scheme = "glasdeck-widget"

    /// Scripts and styles only from the folder of the widget, nothing from the network, no frames and forms.
    static let policy = "default-src 'none'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; font-src 'self' data:; media-src 'self' data: blob:; connect-src 'self'; frame-src 'none'; worker-src 'none'; object-src 'none'; form-action 'none'; base-uri 'none'; webrtc 'block'"

    /// Second fence behind the policy.
    private static let blockList = #"[{"trigger": {"url-filter": "^https?:"}, "action": {"type": "block"}}, {"trigger": {"url-filter": "^wss?:"}, "action": {"type": "block"}}]"#
    private static let fetcher = WebFetcher()

    let view: WKWebView
    private let web: WebWidget
    private let widget: UUID
    private unowned let model: AppModel
    private var isLoaded = false
    private var wanted: WebUpdate?
    private var sent: WebUpdate?
    private var lastTap: WebTap?
    /// A tap opens one page only.
    private var usedTap: UUID?
    private var fetches = 0
    /// What the widget has asked for in the current minute.
    private var usage = (minute: 0, messages: 0, bytes: 0)
    private var running: Set<ObjectIdentifier> = []
    private var lastRead: Task<Void, Never>?
    private let log = Logger(subsystem: "de.feltedred.glasdeck", category: "web")

    init(web: WebWidget, widget: UUID, model: AppModel) {
        self.web = web
        self.widget = widget
        self.model = model
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        view = SilentWebView(frame: .zero, configuration: {
            configuration.setURLSchemeHandler(WeakSchemeHandler(), forURLScheme: Self.scheme)
            return configuration
        }())
        super.init()
        (view.configuration.urlSchemeHandler(forURLScheme: Self.scheme) as? WeakSchemeHandler)?.target = self
        view.navigationDelegate = self
        view.allowsLinkPreview = false
        // Not public on macOS; without it the page is white instead of showing the glass.
        view.setValue(false, forKey: "drawsBackground")
        let content = view.configuration.userContentController
        content.addScriptMessageHandler(WeakMessageHandler(self), contentWorld: .page, name: "glasdeck")
        for source in [Self.removals, Self.bridge] {
            content.addUserScript(WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: source == Self.bridge))
        }
        Task { [weak self] in
            do {
                guard let rules = try await WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "glasdeck-widgets", encodedContentRuleList: Self.blockList) else { return }
                self?.view.configuration.userContentController.add(rules)
                self?.load()
            } catch { self?.log.error("block list failed: \(error.localizedDescription, privacy: .public)") }
        }
    }

    /// Peer connections are not covered by every version of the policy. The others would work without a tap,
    /// because WebKit takes every call from the app for an action of the user.
    private static let removals = """
    for (const [object, names] of [
      [window, ['RTCPeerConnection', 'webkitRTCPeerConnection', 'WebTransport']],
      [Navigator.prototype, ['clipboard', 'share', 'canShare', 'mediaDevices', 'geolocation', 'credentials', 'serviceWorker']],
      [Document.prototype, ['execCommand']],
    ]) for (const name of names) { try { Object.defineProperty(object, name, { value: undefined }) } catch {} }
    """

    private static let bridge = Bundle.main.url(forResource: "glasdeck", withExtension: "js").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""

    private var start: URL { URL(string: "\(Self.scheme)://\(web.id)/")!.appending(path: web.manifest.entry) }

    private func load() {
        isLoaded = false
        sent = nil
        view.load(URLRequest(url: start))
    }

    func stop() {
        view.stopLoading()
        view.configuration.userContentController.removeAllScriptMessageHandlers()
    }

    // MARK: - To the widget

    func send(_ update: WebUpdate) {
        wanted = update
        guard isLoaded, update != sent else { return }
        var change: [String: Any] = [:]
        if update.settings != sent?.settings {
            change["settings"] = update.settings.mapValues { value -> Any in
                switch value {
                case let .bool(value): value
                case let .number(value): value
                case let .text(value): value
                }
            }
        }
        if let values = update.values, values != sent?.values { change["values"] = values.mapValues { $0.map { $0 as Any } ?? NSNull() } }
        if update.theme != sent?.theme { change["theme"] = update.theme }
        if sent == nil { change["locale"] = Locale.preferredLanguages.first ?? "en" }
        sent = update
        call("__glasdeckUpdate(change)", ["change": change])
    }

    func send(_ tap: WebTap?) {
        // A widget that was loaded again must not get the last tap once more.
        guard let tap, tap.id != lastTap?.id, ProcessInfo.processInfo.systemUptime - tap.time < 1 else { return }
        lastTap = tap
        call("__glasdeckTap(x, y)", ["x": tap.point.x, "y": tap.point.y])
    }

    private func call(_ script: String, _ arguments: [String: Any]) {
        view.callAsyncJavaScript(script, arguments: arguments, in: nil, in: .page) { [log] result in
            if case let .failure(error) = result { log.error("widget script failed: \(error.localizedDescription, privacy: .public)") }
        }
    }

    // MARK: - From the widget

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) async -> (Any?, String?) {
        count(messages: 1)
        // The bridge sends nothing else, so this is a widget that wants to keep the app busy.
        guard usage.messages <= 600, let body = message.body as? [String: Any], body.count == 2, let kind = body["kind"] as? String, let text = body["url"] as? String, text.utf8.count < 10_000 else {
            log.error("a web widget was cut off after wrong or too many messages")
            controller.removeScriptMessageHandler(forName: "glasdeck", contentWorld: .page)
            return (nil, "cut off")
        }
        guard message.frameInfo.isMainFrame, let url = WebFetcher.url(text), model.web.isAllowed(web.manifest) else { return (nil, "not allowed") }
        switch kind {
        case "fetch":
            guard let host = url.host()?.lowercased(), web.manifest.permissions.hosts.contains(host) else { return (nil, "\(url.host() ?? "") is not listed under permissions.hosts") }
            guard fetches < 6 else { return (nil, "too many requests at once") }
            fetches += 1
            defer { fetches -= 1 }
            do {
                let (status, data) = try await Self.fetcher.load(url, allowsLocal: web.manifest.permissions.allowsLocal(host))
                return (["status": status, "body": String(decoding: data, as: UTF8.self)], nil)
            } catch { return (nil, describe(error)) }
        case "open":
            guard web.manifest.permissions.links else { return (nil, "permissions.links is off") }
            guard let lastTap, lastTap.id != usedTap, ProcessInfo.processInfo.systemUptime - lastTap.time < 1 else { return (nil, "only right after a tap") }
            usedTap = lastTap.id
            var action = Action()
            action.kind = .url
            action.target = url.absoluteString
            model.actions.run(action, for: widget)
            return (nil, nil)
        default: return (nil, "unknown request")
        }
    }

    // MARK: - Loading

    /// Leaving the page would be a way to send data out, so only the start page is ever loaded.
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        action.targetFrame?.isMainFrame == true && action.request.url == start ? .allow : .cancel
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { isLoaded = false; sent = nil }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        isLoaded = true
        if let wanted { send(wanted) }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        log.error("a web widget has crashed and is loaded again")
        // Not at once, so that one that always crashes does not keep the Mac busy.
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            self?.load()
        }
    }

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        guard let url = task.request.url, url.host() == web.id else { return task.didFailWithError(URLError(.unsupportedURL)) }
        let path = url.path(percentEncoded: false)
        let file = path == "/glasdeck.css" ? Bundle.main.url(forResource: "glasdeck", withExtension: "css") : web.file(path)
        guard let file else { return task.didFailWithError(URLError(.fileDoesNotExist)) }
        let id = ObjectIdentifier(task)
        running.insert(id)
        // One after the other and not on the main thread, so that a widget cannot hold up the app.
        lastRead = Task { [weak self, lastRead] in
            await lastRead?.value
            guard self?.running.contains(id) == true else { return }
            let data = await Self.read(file)
            // A stopped task must not be answered.
            guard let self, self.running.remove(id) != nil else { return }
            self.count(bytes: data?.count ?? 0)
            guard let data, self.usage.bytes <= 100_000_000 else { return task.didFailWithError(URLError(.cannotOpenFile)) }
            Self.answer(task, url, file, data)
        }
    }

    private func count(messages: Int = 0, bytes: Int = 0) {
        let minute = Int(ProcessInfo.processInfo.systemUptime / 60)
        if usage.minute != minute { usage = (minute, 0, 0) }
        usage.messages += messages
        usage.bytes += bytes
    }

    @concurrent nonisolated private static func read(_ file: URL) async -> Data? { try? Data(contentsOf: file) }

    private static func answer(_ task: any WKURLSchemeTask, _ url: URL, _ file: URL, _ data: Data) {
        let type = UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        let headers = ["Content-Type": type.hasPrefix("text/") ? type + "; charset=utf-8" : type, "Content-Length": String(data.count), "Content-Security-Policy": policy, "Cache-Control": "no-store"]
        task.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers)!)
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) { running.remove(ObjectIdentifier(task)) }
}

/// The web view keeps its handlers, and the host keeps the web view.
private final class WeakSchemeHandler: NSObject, WKURLSchemeHandler {
    weak var target: WebWidgetHost?
    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        if let target { target.webView(webView, start: task) } else { task.didFailWithError(URLError(.cancelled)) }
    }
    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) { target?.webView(webView, stop: task) }
}

private final class WeakMessageHandler: NSObject, WKScriptMessageHandlerWithReply {
    weak var target: WebWidgetHost?
    init(_ target: WebWidgetHost) { self.target = target }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) async -> (Any?, String?) {
        await target?.userContentController(controller, didReceive: message) ?? (nil, "closed")
    }
}
