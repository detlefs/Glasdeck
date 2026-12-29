import Foundation
import Testing
@testable import GlasdeckKit

struct ProfileTests {
    /// Sample of a format from before the first release. Never change it: later versions have to read it as is.
    static let version3 = Data("""
    {"format": "glasdeck.profile", "version": 3, "cellMM": 18,
     "navigation": {"size": "large", "rotation": 30, "items": [{"gauge": "network", "side": "right"}]},
     "theme": {"name": "Mine", "mode": "light", "accent": "#112233", "glass": "off", "tint": 0.5, "radius": 0.1},
     "pages": [{"id": "6F9619FF-8B86-D011-B42D-00C04FC964FF", "name": "Desk", "background": {"kind": "gradient", "top": "#000000", "bottom": "#FFFFFF", "dim": 0.2},
       "widgets": [
         {"id": "6F9619FF-8B86-D011-B42D-00C04FC964F0", "kind": "clock", "place": {"x": 1, "y": 2, "w": 3, "h": 2}, "look": "orbit", "accent": "#ABCDEF", "options": {"showsDate": false}},
         {"kind": "key", "place": {"x": 0, "y": 0, "w": 1, "h": 1}, "options": {"key": {"label": "Go", "action": {"kind": "shell", "target": "true"}}}}]}]}
    """.utf8)

    @Test func entityNames() throws {
        var widget = Widget(.homeAssistant, Placement(x: 0, y: 0, w: 5, h: 5))
        widget.options.entities = ["sensor.a", "sensor.b"]
        widget.options.names = ["sensor.a": String(repeating: "x", count: 99), "sensor.b": "", "sensor.gone": "old"]
        widget.options.cityName = String(repeating: "y", count: 99)
        var page = Page(name: "p")
        page.widgets = [widget]
        let read = try ProfileFile.decode(ProfileFile.encode(Profile(pages: [page])))
        #expect(read.pages[0].widgets[0].options.names == ["sensor.a": String(repeating: "x", count: 60)])
        #expect(read.pages[0].widgets[0].options.cityName.count == 60 && City(name: "Hamburg, Hamburg, DE", latitude: 0, longitude: 0).shortName == "Hamburg")
    }

    @Test func night() throws {
        var night = Night()
        #expect(!night.isDark(at: 0))
        night.isOn = true
        #expect([22 * 60, 0, 7 * 60 - 1].allSatisfy { night.isDark(at: $0) })
        #expect([7 * 60, 12 * 60, 22 * 60 - 1].allSatisfy { !night.isDark(at: $0) })
        (night.start, night.end) = (60, 120)
        #expect(night.isDark(at: 60) && !night.isDark(at: 120) && !night.isDark(at: 0))
        // Older files have neither the night nor a second action; wrong values are limited.
        let old = try ProfileFile.decode(Data(#"{"format": "glasdeck.profile", "version": 5, "pages": [{"widgets": [{"kind": "key", "place": {"x":0,"y":0,"w":2,"h":2}, "options": {"key": {"label": "a"}}}]}]}"#.utf8))
        #expect(old.night == Night() && old.pages[0].widgets[0].options.key.heldAction.kind == .none)
        let wrong = try ProfileFile.decode(Data(#"{"format": "glasdeck.profile", "version": 5, "night": {"start": -5, "end": 9999, "strength": 1}, "pages": [{}]}"#.utf8))
        #expect(wrong.night.start == 0 && wrong.night.end == 1439 && wrong.night.strength == 0.9)
        #expect(try ProfileFile.decode(ProfileFile.encode(wrong)) == wrong)
    }

    @Test func pagesOfApps() throws {
        var pages = ["Desk", "Safari", "Mail", "Other"].map { Page(name: $0) }
        pages[1].apps = ["safari", "chrome"]
        pages[2].apps = ["mail"]
        #expect(try ProfileFile.decode(ProfileFile.encode(Profile(pages: pages))).pages == pages)
        var follow = AppPages(), page = 0
        func activate(_ app: String) -> Int {
            if let id = follow.page(for: app, in: pages, current: pages[page].id) { page = pages.firstIndex { $0.id == id }! }
            return page
        }
        #expect(activate("finder") == 0)
        #expect(activate("safari") == 1 && activate("chrome") == 1)
        // From one app page to the next, the way back stays the same.
        #expect(activate("mail") == 2 && activate("finder") == 0)
        // Turned by hand: stays there, and is the page to go back to.
        #expect(activate("safari") == 1)
        page = 3
        #expect(activate("finder") == 3 && activate("mail") == 2 && activate("finder") == 3)
    }

    /// Sample of format 5: stays readable, and new options have their defaults.
    @Test func readsVersion5() throws {
        let profile = try ProfileFile.decode(Data(#"{"format": "glasdeck.profile", "version": 5, "cell": 40, "pages": [{"name": "a", "apps": ["com.apple.Safari"], "widgets": [{"kind": "cpu", "place": {"x":0,"y":0,"w":9,"h":9}, "options": {"warning": 80}}]}]}"#.utf8))
        #expect(profile.pages[0].apps == ["com.apple.Safari"] && profile.pages[0].widgets[0].options.warning == 80 && !profile.pages[0].widgets[0].options.showsBars)
    }

    @Test func readsVersion3() throws {
        let profile = try ProfileFile.decode(Self.version3)
        #expect(profile.cellMM == 18 && profile.cell == 40 && profile.navigation.size == .large && profile.navigation.rotation == 30)
        #expect(profile.theme.accent == HexColor(0x112233) && profile.theme.glass == .off)
        let clock = profile.pages[0].widgets[0], key = profile.pages[0].widgets[1]
        #expect(clock.look == .orbit && !clock.options.showsDate && clock.options.showsDigital && clock.rate == 1)
        #expect(key.options.key.action.kind == .shell && key.options.key.action.target == "true")
    }

    @Test func convertsMillimetreGrid() throws {
        let size = CGSize(width: 2560, height: 720), mm = PhysicalSize.fromDiagonal(14.5, pixels: size)
        // A full page on the old 18 × 5 grid.
        let old = [(0, 0, 4, 3), (0, 3, 4, 2), (4, 0, 4, 5), (8, 0, 4, 5), (12, 0, 3, 5), (15, 0, 3, 5)].map { Placement(x: $0.0, y: $0.1, w: $0.2, h: $0.3) }
        var profile = Profile(pages: [Page(name: "1", widgets: old.map { Widget(.cpu, $0) })])
        profile.cellMM = 20
        // Unconverted profiles survive saving.
        #expect(try ProfileFile.decode(ProfileFile.encode(profile)) == profile)
        profile.migrateGrid(size: size, sizeMM: mm)
        let new = profile.pages[0].widgets.map(\.place)
        #expect(new.first == Placement(x: 0, y: 0, w: 14, h: 10) && new.last == Placement(x: 53, y: 0, w: 11, h: 17))
        #expect(new.map { $0.w * $0.h }.reduce(0, +) == 64 * 17)
        #expect(profile.grid(size: size, sizeMM: mm).fit(new) == new)
        let converted = profile
        profile.migrateGrid(size: size, sizeMM: mm)
        #expect(profile == converted)
        profile.changeGrid(size: size, sizeMM: mm) { $0.navigation.size = .large }
        #expect(profile.pages[0].widgets.last?.place.h == 16)
    }

    @Test func roundTrip() throws {
        var profile = try ProfileFile.decode(Self.version3)
        #expect(profile.pages[0].widgets[0].showsTitle)
        profile.pages[0].widgets[0].showsTitle = false
        #expect(try ProfileFile.decode(ProfileFile.encode(profile)) == profile)
        for theme in Theme.presets { #expect(try ProfileFile.decodeTheme(ProfileFile.encode(theme)) == theme) }
    }

    @Test func refusesForeignFiles() {
        func error(_ json: String) -> ProfileError? {
            do { _ = try ProfileFile.decode(Data(json.utf8)); return nil } catch { return error as? ProfileError }
        }
        #expect(error("[]") == .notAProfile)
        #expect(error(#"{"format": "touchscreendash.profile", "version": 2}"#) == .notAProfile)
        #expect(error(#"{"format": "glasdeck.profile", "version": 99}"#) == .newerVersion(99))
        #expect(error(#"{"format": "glasdeck.profile", "version": 3, "pages": []}"#) == .damaged("pages"))
        #expect(error(#"{"format": "glasdeck.profile", "version": 3, "pages": [{"widgets": [{"kind": "nonsense", "place": {"x":0,"y":0,"w":1,"h":1}}]}]}"#) == .damaged("pages.0.widgets.0.kind"))
        #expect(error(#"{"format": "glasdeck.profile", "version": 3, "theme": {"accent": "red"}, "pages": [{}]}"#) == .damaged("theme.accent"))
    }

    @Test func clampsAndMakesIdsUnique() throws {
        let id = UUID().uuidString
        let profile = try ProfileFile.decode(Data("""
        {"format": "glasdeck.profile", "version": 3, "cell": 1000, "theme": {"tint": 9, "radius": -1},
         "pages": [{"id": "\(id)", "widgets": [{"id": "\(id)", "kind": "clock", "rate": 0, "place": {"x": -5, "y": 0, "w": 0, "h": 1000}}]}]}
        """.utf8))
        #expect(profile.cell == 160 && profile.theme.tint == 1 && profile.theme.radius == 0)
        let widget = profile.pages[0].widgets[0]
        #expect(widget.id != profile.pages[0].id && widget.rate == 1 && widget.place == Placement(x: 0, y: 0, w: 1, h: 999))
    }
}

struct ProfileStorageTests {
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    let day = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func savesLoadsAndBacksUp() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let storage = ProfileStorage(folder: folder)
        #expect(try storage.load("a") == .missing)
        var profile = Profile(pages: [Page(name: "1")])
        try storage.save(profile, key: "a", now: day)
        #expect(try storage.backups("a").isEmpty)
        profile.pages[0].name = "2"
        try storage.save(profile, key: "a", now: day)
        profile.pages[0].name = "3"
        try storage.save(profile, key: "a", now: day)
        #expect(try storage.load("a") == .profile(profile))
        #expect(try ProfileFile.decode(Data(contentsOf: storage.backups("a")[0])).pages[0].name == "1")
        // The last version 3 file is kept, although this day already has a backup.
        try ProfileTests.version3.write(to: storage.file("a"))
        try storage.save(profile, key: "a", now: day)
        #expect(try storage.backups("a").contains { (try? Data(contentsOf: $0)) == ProfileTests.version3 })
        for n in 1...20 { try storage.save(profile, key: "a", now: day + Double(n) * 86400) }
        #expect(try storage.backups("a").count == ProfileStorage.keptBackups)
    }

    @Test func keepsNewerAndDamagedFiles() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let storage = ProfileStorage(folder: folder)
        try FileManager.default.createDirectory(at: storage.file("a").deletingLastPathComponent(), withIntermediateDirectories: true)
        let newer = Data(#"{"format": "glasdeck.profile", "version": 99}"#.utf8)
        try newer.write(to: storage.file("a"))
        #expect(try storage.load("a") == .newer(99))
        #expect(try Data(contentsOf: storage.file("a")) == newer)
        try Data("broken".utf8).write(to: storage.file("b"))
        guard case let .damaged(aside) = try storage.load("b") else { Issue.record("not damaged"); return }
        #expect(try Data(contentsOf: aside) == Data("broken".utf8))
        #expect(try storage.load("b") == .missing)
    }
}

struct HistoryTests {
    @Test func undoRedoAndCoalescing() {
        var history = History(0)
        history.change(1, key: "slider", at: 0)
        history.change(2, key: "slider", at: 0.5)
        history.change(3, key: "slider", at: 5)
        history.change(4, at: 5.1)
        history.undo(); #expect(history.value == 3)
        history.undo(); #expect(history.value == 2)
        history.undo(); #expect(history.value == 0 && !history.canUndo)
        history.redo(); #expect(history.value == 2)
        history.change(9)
        #expect(!history.canRedo)
    }
}

struct SystemSamplerTests {
    @Test func readsThisMac() async throws {
        let sampler = SystemSampler()
        let all: SystemTopics = [.cpu, .memory, .network, .disk, .processes]
        _ = await sampler.sample(all)
        try await Task.sleep(for: .milliseconds(300))
        let sample = await sampler.sample(all)
        #expect(sample.cores.count == ProcessInfo.processInfo.processorCount && sample.cores.allSatisfy { (0...1).contains($0) })
        let memory = try #require(sample.memory)
        #expect(memory.used > 0 && memory.used < memory.total)
        let pressure = try #require(memory.pressure)
        #expect(pressure.share > 0 && pressure.share < 1)
        #expect(sample.traffic != nil && !sample.volumes.isEmpty && sample.processCount > 10)
        #expect(await sampler.sample([]) == SystemSample())
    }

    /// Descriptions as macOS returns them. The one of the Mac follows the documentation of IOKit.
    @Test func readsBatteries() {
        let mac: [String: Any] = ["Type": "InternalBattery", "Name": "InternalBattery-0", "Is Present": true, "Current Capacity": 64, "Max Capacity": 100, "Is Charging": true, "Power Source ID": 1]
        let mouse: [String: Any] = ["Type": "Accessory Source", "Name": "MX Master 3S", "Accessory Category": "Mouse", "Current Capacity": 15, "Max Capacity": 100, "Low Warn Level": 20, "Power Source ID": 2]
        let pods: [String: Any] = ["Type": "Accessory Source", "Name": "AirPods", "Accessory Category": "Headset", "Current Capacity": 80, "Max Capacity": 100, "Power Source ID": 3,
                                   "Combined Parts": [["Part Identifier": "Left", "Current Capacity": 80, "Max Capacity": 100], ["Part Identifier": "Right", "Current Capacity": 90, "Max Capacity": 100]]]
        let empty: [String: Any] = ["Type": "InternalBattery", "Is Present": false, "Current Capacity": 0, "Max Capacity": 100]
        let list = SystemSampler.batteries([pods, empty, ["Name": "broken", "Max Capacity": 0, "Current Capacity": 5], mouse, mac])
        #expect(list == [.init(id: 1, name: "InternalBattery-0", kind: .mac, level: 0.64, isCharging: true),
                         .init(id: 2, name: "MX Master 3S", kind: .mouse, level: 0.15, isLow: true),
                         .init(id: 3, name: "AirPods", kind: .headphones, level: 0.8, parts: [.init(name: "Left", level: 0.8), .init(name: "Right", level: 0.9)])])
    }

    @Test func groupsProcesses() {
        let (list, count) = SystemSampler.parseProcesses(" 12.5 Orca Helper\n  0.0 launchd\n 10.0 Orca Helper\n broken\n")
        #expect(count == 3 && list.first == .init(name: "Orca Helper", cpu: 0.225))
    }
}

struct CalibrationTests {
    private let targets = [0.05, 0.5, 0.95].flatMap { x in [0.12, 0.88].map { CGPoint(x: x, y: $0) } }

    @Test func correctsOffsetAndScale() throws {
        // A panel that reports 2 % too far right and 3 % too small vertically.
        func panel(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x + 0.02, y: p.y * 0.97) }
        let first = try #require(Calibration().improved(by: targets.map { (panel($0), $0) }))
        for p in targets { #expect(hypot(first.apply(panel(p)).x - p.x, first.apply(panel(p)).y - p.y) < 1e-9) }
        // Calibrating again with the first one in place changes nothing.
        let second = try #require(first.improved(by: targets.map { (first.apply(panel($0)), $0) }))
        #expect(abs(second.x.offset - first.x.offset) < 1e-9 && abs(second.y.scale - first.y.scale) < 1e-9)
    }

    @Test func refusesNonsense() {
        #expect(Calibration().improved(by: targets.map { (CGPoint(x: 0.5, y: 0.5), $0) }) == nil)
        #expect(Calibration().improved(by: targets.map { (CGPoint(x: $0.x * 0.5, y: $0.y), $0) }) == nil)
    }
}
