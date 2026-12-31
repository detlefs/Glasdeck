import Foundation
import Testing
@testable import GlasdeckKit

/// Samples of the profile formats of released versions. Never change one: later versions have to read it as is.
struct ReleasedProfileTests {
    /// 0.1.0
    static let version8 = Data(#"""
    {"format": "glasdeck.profile", "version": 8, "cell": 48,
     "navigation": {"size": "large", "rotation": 30, "items": [{"gauge": "network", "side": "right"}, {"gauge": "temperature", "side": "left"}]},
     "theme": {"name": "Mine", "mode": "light", "accent": "#112233", "glass": "off", "tint": 0.5, "radius": 0.1},
     "night": {"isOn": true, "start": 1290, "end": 390, "strength": 0.4},
     "pages": [
      {"id": "6F9619FF-8B86-D011-B42D-00C04FC90001", "name": "All", "apps": ["com.apple.Notes"], "background": {"kind": "gradient", "motif": "coast", "top": "#000000", "bottom": "#FFFFFF", "image": "iVBORw0KGgo=", "dim": 0.2}, "widgets": [
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90010", "kind": "cpu", "place": {"x": 0, "y": 1, "w": 3, "h": 2}, "title": "Mine", "showsTitle": false, "look": "console", "rate": 5, "accent": "#ABCDEF", "tint": 0.7},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90011", "kind": "gpu", "place": {"x": 1, "y": 1, "w": 3, "h": 2}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90012", "kind": "memory", "place": {"x": 2, "y": 1, "w": 3, "h": 2}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90013", "kind": "disk", "place": {"x": 3, "y": 1, "w": 3, "h": 2}, "options": {"volume": "Data"}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90014", "kind": "network", "place": {"x": 4, "y": 1, "w": 3, "h": 2}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90015", "kind": "temperature", "place": {"x": 5, "y": 1, "w": 3, "h": 2}, "options": {"warning": 75.5}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90016", "kind": "processes", "place": {"x": 6, "y": 1, "w": 3, "h": 2}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90017", "kind": "batteries", "place": {"x": 7, "y": 1, "w": 3, "h": 2}, "options": {"showsBars": true}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90018", "kind": "clock", "place": {"x": 8, "y": 1, "w": 3, "h": 2}, "options": {"showsDate": false, "showsSeconds": true, "showsDigital": false}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90019", "kind": "weather", "place": {"x": 9, "y": 1, "w": 3, "h": 2}, "options": {"city": {"name": "Berlin, DE", "latitude": 52.52, "longitude": 13.41}, "cityName": "Home"}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC9001A", "kind": "calendar", "place": {"x": 10, "y": 1, "w": 3, "h": 2}, "options": {"lists": ["Work"]}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC9001B", "kind": "reminders", "place": {"x": 11, "y": 1, "w": 3, "h": 2}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC9001C", "kind": "media", "place": {"x": 12, "y": 1, "w": 3, "h": 2}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC9001D", "kind": "note", "place": {"x": 13, "y": 1, "w": 3, "h": 2}, "options": {"text": "Hello"}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC9001E", "kind": "key", "place": {"x": 14, "y": 1, "w": 3, "h": 2}, "options": {"key": {"label": "Go", "picture": "image", "symbol": "bolt", "image": "iVBORw0KGgo=", "action": {"kind": "hotkey", "hotkey": {"keyCode": 46, "modifiers": 1179648, "label": "⌘⇧M"}}, "heldAction": {"kind": "http", "target": "https://example.com", "method": "POST", "body": "{}"}}}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC9001F", "kind": "homeAssistant", "place": {"x": 15, "y": 1, "w": 3, "h": 2}, "options": {"connection": "6F9619FF-8B86-D011-B42D-00C04FC900C0", "entities": ["light.desk"], "names": {"light.desk": "Desk"}}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90020", "kind": "proxmox", "place": {"x": 16, "y": 1, "w": 3, "h": 2}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90021", "kind": "github", "place": {"x": 17, "y": 1, "w": 3, "h": 2}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90022", "kind": "githubCalendar", "place": {"x": 18, "y": 1, "w": 3, "h": 2}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90023", "kind": "claude", "place": {"x": 19, "y": 1, "w": 3, "h": 2}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90024", "kind": "claudeSessions", "place": {"x": 20, "y": 1, "w": 3, "h": 2}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90025", "kind": "claudeLimits", "place": {"x": 21, "y": 1, "w": 3, "h": 2}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90026", "kind": "builder", "place": {"x": 22, "y": 1, "w": 3, "h": 2}, "options": {"parts": [{"id": "6F9619FF-8B86-D011-B42D-00C04FC900B0", "label": "Load", "source": {"kind": "system", "system": "gpu.usage"}, "style": "ring", "unit": "%", "decimals": 1, "minimum": 5, "maximum": 95, "warning": 80, "warnsBelow": true}, {"id": "6F9619FF-8B86-D011-B42D-00C04FC900B1", "source": {"kind": "connection", "connection": "6F9619FF-8B86-D011-B42D-00C04FC900C0", "reading": "sensor.a"}, "style": "bar"}, {"id": "6F9619FF-8B86-D011-B42D-00C04FC900B2", "source": {"kind": "web", "address": "https://example.com/a.json", "path": "a.0.b", "every": 30}, "style": "chart"}]}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90027", "kind": "web", "place": {"x": 23, "y": 1, "w": 3, "h": 2}, "options": {"webWidget": "com.example.demo", "settings": {"on": true, "count": 2.5, "title": "Demo"}}}]},
      {"id": "6F9619FF-8B86-D011-B42D-00C04FC90002", "name": "Keys", "widgets": [
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90040", "kind": "key", "place": {"x": 0, "y": 0, "w": 2, "h": 2}, "options": {"key": {"action": {"kind": "url", "target": "https://example.com"}}}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90041", "kind": "key", "place": {"x": 2, "y": 0, "w": 2, "h": 2}, "options": {"key": {"action": {"kind": "app", "target": "/System/Applications/Notes.app"}}}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90042", "kind": "key", "place": {"x": 4, "y": 0, "w": 2, "h": 2}, "options": {"key": {"action": {"kind": "shortcut", "target": "Focus"}}}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90043", "kind": "key", "place": {"x": 6, "y": 0, "w": 2, "h": 2}, "options": {"key": {"action": {"kind": "shell", "target": "true"}}}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90044", "kind": "key", "place": {"x": 8, "y": 0, "w": 2, "h": 2}, "options": {"key": {"action": {"kind": "homeAssistant", "target": "light.desk", "method": "light.toggle", "connection": "6F9619FF-8B86-D011-B42D-00C04FC900C0"}}}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90045", "kind": "key", "place": {"x": 10, "y": 0, "w": 2, "h": 2}, "options": {"key": {"action": {"kind": "media", "media": "volumeUp"}}}},
       {"id": "6F9619FF-8B86-D011-B42D-00C04FC90046", "kind": "key", "place": {"x": 12, "y": 0, "w": 2, "h": 2}, "options": {"key": {"action": {"kind": "page", "page": "6F9619FF-8B86-D011-B42D-00C04FC90001"}}}}]}]}
    """#.utf8)

    @Test func readsVersion8() throws {
        let profile = try ProfileFile.decode(Self.version8)
        #expect(Set(profile.pages[0].widgets.map(\.kind)).count == 24)
        // A field that is renamed or no longer read is missing after saving.
        let saved = try JSONSerialization.jsonObject(with: ProfileFile.encode(profile))
        var sample = try #require(JSONSerialization.jsonObject(with: Self.version8) as? [String: Any])
        sample["version"] = Profile.currentVersion
        #expect(lost(sample, in: saved) == [])
    }

    /// 0.2.0 added a field to the options without a new format version.
    @Test func readsBackdropOfVersion8() throws {
        let sample = Data(#"{"format": "glasdeck.profile", "version": 8, "pages": [{"name": "Music", "widgets": [{"kind": "media", "place": {"x": 0, "y": 0, "w": 5, "h": 2}, "look": "orbit", "options": {"showsBackdrop": true}}]}]}"#.utf8)
        let widget = try #require(try ProfileFile.decode(ProfileFile.encode(ProfileFile.decode(sample))).pages[0].widgets.first)
        #expect(widget.look == .orbit && widget.options.showsBackdrop)
        #expect(try ProfileFile.decode(Self.version8).pages[0].widgets.allSatisfy { !$0.options.showsBackdrop })
    }

    /// Added after 0.2.0, also without a new format version.
    @Test func readsHiddenZerosOfVersion8() throws {
        let sample = Data(#"{"format": "glasdeck.profile", "version": 8, "pages": [{"name": "Work", "widgets": [{"kind": "github", "place": {"x": 0, "y": 0, "w": 5, "h": 2}, "options": {"hidesZeros": true}}]}]}"#.utf8)
        #expect(try ProfileFile.decode(ProfileFile.encode(ProfileFile.decode(sample))).pages[0].widgets[0].options.hidesZeros)
        #expect(try ProfileFile.decode(Self.version8).pages[0].widgets.allSatisfy { !$0.options.hidesZeros })
    }

    /// Paths of the values that are different or missing.
    private func lost(_ old: Any, in new: Any?, at path: String = "") -> [String] {
        if let old = old as? [String: Any] {
            let new = new as? [String: Any]
            return old.flatMap { lost($0.value, in: new?[$0.key], at: "\(path).\($0.key)") }
        }
        if let old = old as? [Any] {
            guard let new = new as? [Any], new.count == old.count else { return [path] }
            return zip(old, new).enumerated().flatMap { lost($1.0, in: $1.1, at: "\(path).\($0)") }
        }
        return (old as? NSObject) == (new as? NSObject) ? [] : [path]
    }
}
