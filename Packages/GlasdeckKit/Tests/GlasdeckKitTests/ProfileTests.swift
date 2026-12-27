import Foundation
import Testing
@testable import GlasdeckKit

struct ProfileTests {
    /// Sample of the first released format. Never change it: later versions have to read it as is.
    static let version3 = Data("""
    {"format": "glasdeck.profile", "version": 3, "cellMM": 18,
     "navigation": {"size": "large", "rotation": 30, "items": [{"gauge": "network", "side": "right"}]},
     "theme": {"name": "Mine", "mode": "light", "accent": "#112233", "glass": "off", "tint": 0.5, "radius": 0.1},
     "pages": [{"id": "6F9619FF-8B86-D011-B42D-00C04FC964FF", "name": "Desk", "background": {"kind": "gradient", "top": "#000000", "bottom": "#FFFFFF", "dim": 0.2},
       "widgets": [
         {"id": "6F9619FF-8B86-D011-B42D-00C04FC964F0", "kind": "clock", "place": {"x": 1, "y": 2, "w": 3, "h": 2}, "look": "orbit", "accent": "#ABCDEF", "options": {"showsDate": false}},
         {"kind": "key", "place": {"x": 0, "y": 0, "w": 1, "h": 1}, "options": {"key": {"label": "Go", "action": {"kind": "shell", "target": "true"}}}}]}]}
    """.utf8)

    @Test func readsVersion3() throws {
        let profile = try ProfileFile.decode(Self.version3)
        #expect(profile.cellMM == 18 && profile.navigation.size == .large && profile.navigation.rotation == 30)
        #expect(profile.theme.accent == HexColor(0x112233) && profile.theme.glass == .off)
        let clock = profile.pages[0].widgets[0], key = profile.pages[0].widgets[1]
        #expect(clock.look == .orbit && !clock.options.showsDate && clock.options.showsDigital && clock.rate == 1)
        #expect(key.options.key.action.kind == .shell && key.options.key.action.target == "true")
    }

    @Test func roundTrip() throws {
        let profile = try ProfileFile.decode(Self.version3)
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
        {"format": "glasdeck.profile", "version": 3, "cellMM": 1000, "theme": {"tint": 9, "radius": -1},
         "pages": [{"id": "\(id)", "widgets": [{"id": "\(id)", "kind": "clock", "rate": 0, "place": {"x": -5, "y": 0, "w": 0, "h": 1000}}]}]}
        """.utf8))
        #expect(profile.cellMM == 30 && profile.theme.tint == 1 && profile.theme.radius == 0)
        let widget = profile.pages[0].widgets[0]
        #expect(widget.id != profile.pages[0].id && widget.rate == 1 && widget.place == Placement(x: 0, y: 0, w: 1, h: 99))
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
        for n in 1...20 { try storage.save(profile, key: "a", now: day + Double(n) * 86400) }
        #expect(try storage.backups("a").count == ProfileStorage.keptBackups)
    }

    @Test func keepsNewerAndDamagedFiles() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let storage = ProfileStorage(folder: folder)
        try FileManager.default.createDirectory(at: storage.file("a").deletingLastPathComponent(), withIntermediateDirectories: true)
        let newer = Data(#"{"format": "glasdeck.profile", "version": 4}"#.utf8)
        try newer.write(to: storage.file("a"))
        #expect(try storage.load("a") == .newer(4))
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
        #expect(sample.traffic != nil && !sample.volumes.isEmpty && sample.processCount > 10)
        #expect(await sampler.sample([]) == SystemSample())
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
