import Foundation
import Testing
@testable import GlasdeckKit

struct BuilderTests {
    @Test func jsonValues() {
        let data = Data(#"{"ok": true, "rooms": [{"name": "Bad", "temp": 21.5}, {"temp": "19"}], "a.b": {"c": 3}, "none": null}"#.utf8)
        func value(_ path: String) -> Value? { JSONValues.value(in: data, at: path) }
        #expect(value("rooms.0.temp") == Value(number: 21.5, text: "21.5"))
        #expect(value("rooms.1.temp")?.number == 19 && value("rooms.0.name") == Value(number: nil, text: "Bad"))
        #expect(value("ok") == Value(number: 1, text: "true") && value("a.b.c")?.number == 3)
        #expect(["rooms", "rooms.2.temp", "rooms.-1", "none", "", "rooms.0.temp.x", "."].allSatisfy { value($0) == nil })
        #expect(JSONValues.all(in: data).map(\.path) == ["a.b.c", "ok", "rooms.0.name", "rooms.0.temp", "rooms.1.temp"])
        // Every path from the list leads back to its value.
        #expect(JSONValues.all(in: data).allSatisfy { value($0.path) == $0.value })
        #expect(JSONValues.value(in: Data(" 42.5\n".utf8), at: "")?.number == 42.5)
        #expect(JSONValues.value(in: Data("[-1e400]".utf8), at: "0")?.number == nil)
        #expect(JSONValues.value(in: Data("open".utf8), at: "") == Value(number: nil, text: "open"))
        #expect(JSONValues.value(in: Data("nan".utf8), at: "")?.number == nil && JSONValues.value(in: Data(), at: "") == nil)
    }

    @Test func scale() {
        var part = BuilderPart(.bar)
        #expect(part.scale([42], unit: "%") == 0...100 && part.scale([250], unit: "W") == 0...250 && part.scale([-5], unit: "°C") == -5...100)
        part.style = .chart
        #expect(part.scale([3, 8], unit: "°C") == 0...8 && part.scale([], unit: "") == 0...1)
        (part.minimum, part.maximum) = (10, 5)
        #expect(part.scale([7], unit: "") == 10...11)
        #expect(BuilderPart(.bar).scale([-1e300], unit: "W").upperBound == 100)
        (part.minimum, part.maximum) = (1e16, nil)
        #expect(part.scale([1e16], unit: "").upperBound > 1e16)
        (part.minimum, part.maximum, part.warning) = (.nan, .infinity, -.infinity)
        #expect(part.checked.minimum == nil && part.checked.maximum == nil && part.checked.warning == nil)
        part.warning = 20
        #expect(part.warns(20) && !part.warns(19))
        part.warnsBelow = true
        #expect(part.warns(20) && !part.warns(21))
    }

    @Test func profile() throws {
        var widget = Widget(.builder, Placement(x: 0, y: 0, w: 5, h: 5))
        var part = BuilderPart(.ring)
        part.source.kind = .web
        part.source.every = 0
        part.decimals = 99
        widget.options.parts = [part, part] + Array(repeating: BuilderPart(), count: 20)
        var web = Widget(.web, Placement(x: 5, y: 0, w: 5, h: 5))
        web.options.webWidget = "de.example.clock"
        web.options.settings = ["on": .bool(true), "n": .number(1), "t": .text("x")]
        var page = Page(name: "p")
        page.widgets = [widget, web]
        let read = try ProfileFile.decode(ProfileFile.encode(Profile(pages: [page]))), parts = read.pages[0].widgets[0].options.parts
        #expect(parts.count == ProfileFile.maxParts && Set(parts.map(\.id)).count == parts.count)
        #expect(parts[0].source.every == 5 && parts[0].decimals == 4 && parts[0].style == .ring)
        #expect(read.pages[0].widgets[1].options == web.options)
    }

    @Test func addresses() {
        #expect(WebFetcher.url(" https://a.example/x?y=1 ")?.host() == "a.example")
        #expect(["file:///etc/passwd", "ftp://a.example", "https://user:pass@a.example", "https://", "a.example", "javascript:1"].allSatisfy { WebFetcher.url($0) == nil })
    }
}

struct WebWidgetTests {
    private func folder(_ manifest: String, files: [String: String] = ["index.html": "<p>"]) throws -> URL {
        let url = URL.temporaryDirectory.appending(path: "glasdeck-web-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        for (name, text) in files.merging(["manifest.json": manifest], uniquingKeysWith: { $1 }) { try Data(text.utf8).write(to: url.appending(path: name)) }
        return url
    }

    @Test func manifest() throws {
        let url = try folder("""
        {"id": "de.example.cpu", "name": {"en": "Load", "de": "Last"}, "permissions": {"values": ["cpu.*", "memory.used"], "hosts": ["API.example.com"]},
         "settings": [{"key": "big", "type": "boolean", "label": "Big", "default": true}, {"key": "city", "type": "choice", "label": "City", "choices": ["Rom", "Bonn"], "default": "Paris"}]}
        """)
        defer { try? FileManager.default.removeItem(at: url) }
        let widget = try WebWidget(folder: url), manifest = widget.manifest
        #expect(manifest.name.text("de") == "Last" && manifest.name.text("fr") == "Load" && manifest.entry == "index.html")
        #expect(manifest.values == [.cpu, .memory] && manifest.permissions.hosts == ["api.example.com"] && manifest.needsApproval)
        #expect(manifest.settings.map(\.standard) == [.bool(true), .text("Rom")])
        #expect(manifest.settings[1].value(.text("Bonn")) == .text("Bonn") && manifest.settings[1].value(.text("Paris")) == .text("Rom") && manifest.settings[0].value(.number(1)) == .bool(true))
        #expect(try WebWidget(folder: url) == widget)
        try Data("<b>".utf8).write(to: url.appending(path: "more.html"))
        #expect(try WebWidget(folder: url).revision != widget.revision)
    }

    /// The examples in the project can be installed, and each service is on a server the user is asked about.
    @Test func examples() throws {
        struct Services: Decodable { struct Service: Decodable { let name: String, url: URL }; let services: [Service]? }
        let root = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../Web-Widgets").standardizedFileURL
        let (widgets, problems) = WebWidget.scan(root)
        #expect(!widgets.isEmpty && problems.isEmpty)
        for widget in widgets {
            let services = try JSONDecoder().decode(Services.self, from: Data(contentsOf: widget.folder.appending(path: "manifest.json"))).services ?? []
            #expect(services.allSatisfy { widget.manifest.permissions.hosts.contains($0.url.host() ?? "") })
        }
    }

    /// The schema for text editors names the same values as the app.
    @Test func schema() throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../App/WebWidgets/manifest.schema.json").standardizedFileURL
        let schema = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? NSDictionary)
        let names = try #require(schema.value(forKeyPath: "properties.permissions.properties.values.items.enum") as? [String])
        let values = SystemValue.allCases.map(\.rawValue)
        #expect(Set(names) == Set(values + values.map { $0.prefix { $0 != "." } + ".*" }))
    }

    @Test(arguments: [#"{"id": "../x", "name": "x"}"#, #"{"id": "A b", "name": "x"}"#, #"{"name": "x"}"#, #"{"id": "x", "name": "x", "permissions": {"values": ["passwords"]}}"#,
                      #"{"id": "x", "name": "x", "permissions": {"values": [".*"]}}"#, #"{"id": "x", "name": "x", "permissions": {"hosts": ["*"]}}"#, #"{"id": "x", "name": "x", "permissions": {"hosts": ["a.example/path"]}}"#, "{"])
    func wrongManifest(_ text: String) throws {
        let url = try folder(text)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect { try WebWidget(folder: url) } throws: { if case .manifest = $0 as? WebWidgetError { true } else { false } }
    }

    @Test func staysInItsFolder() throws {
        let url = try folder(#"{"id": "x", "name": "x"}"#), files = FileManager.default
        defer { try? files.removeItem(at: url) }
        let widget = try WebWidget(folder: url)
        #expect(widget.file("index.html") != nil && widget.file("/index.html") != nil)
        #expect(["../\(url.lastPathComponent)/index.html", "..", "", "/", ".hidden", "missing.js", "a/../index.html"].allSatisfy { widget.file($0) == nil })
        try files.createSymbolicLink(at: url.appending(path: "hosts"), withDestinationURL: URL(filePath: "/etc/hosts"))
        #expect(widget.file("hosts") == nil)
        #expect(throws: WebWidgetError.link("hosts")) { try WebWidget(folder: url) }
    }

    @Test func scan() throws {
        let parent = URL.temporaryDirectory.appending(path: "glasdeck-scan-\(UUID().uuidString)", directoryHint: .isDirectory), files = FileManager.default
        try files.createDirectory(at: parent, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: parent) }
        #expect(WebWidget.scan(parent.appending(path: "missing")).widgets.isEmpty)
        for (name, manifest) in [("a", #"{"id": "x", "name": "x"}"#), ("b", #"{"id": "x", "name": "y"}"#), ("c", "{}")] { try files.moveItem(at: folder(manifest), to: parent.appending(path: name)) }
        try Data().write(to: parent.appending(path: "note.txt"))
        let found = WebWidget.scan(parent)
        #expect(found.widgets.map(\.folder.lastPathComponent) == ["a"] && found.problems == ["b": .manifest("id"), "c": .manifest("id")])
    }
}
