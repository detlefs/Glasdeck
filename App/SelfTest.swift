import GlasdeckKit
import os
import SwiftUI
import WebKit

extension View {
    /// Lets the self-test find a control. Does nothing in release builds.
    @ViewBuilder func probe(_ name: String) -> some View {
        #if DEBUG
        onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { SelfTest.frames[name] = $0 }
        #else
        self
        #endif
    }
}

#if DEBUG
/// `Glasdeck --selftest` feeds simulated fingers into the app at the point where the panel
/// delivers them and checks how the real window reacts. Needs a dashboard display.
@MainActor
enum SelfTest {
    static var frames: [String: CGRect] = [:]
    static var taps = 0

    static func run(_ model: AppModel) {
        setvbuf(stdout, nil, _IOLBF, 0)
        Task {
            guard let size = model.target?.frame.size else { print("FAIL no dashboard display"); exit(1) }
            var failed = false
            let began = Date.now
            // Somebody who uses the Mac takes the focus and can disturb a check. The simulated events do not count here.
            func idle() -> Double { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: CGEventType(rawValue: ~0)!) }
            @MainActor func check(_ name: String, _ ok: Bool) {
                print(ok ? "ok  " : "FAIL", name)
                if !ok, idle() < -began.timeIntervalSinceNow { print("info mouse or keyboard were used \(Int(idle())) s before this failure; repeat the test without touching them") }
                failed = failed || !ok
            }
            @MainActor func finish() -> Never {
                print("info input by a person during the test:", idle() < -began.timeIntervalSinceNow ? "yes" : "no")
                exit(failed ? 1 : 0)
            }
            func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
            @MainActor func fingers(_ points: [CGPoint]) {
                model.touch.receive(points.enumerated().map { Contact(id: $0, x: $1.x / (size.width - 1), y: $1.y / (size.height - 1)) })
            }
            @MainActor func tap(_ point: CGPoint) async {
                for _ in 0..<5 { fingers([point]); await wait(0.01) }
                fingers([])
                await wait(0.6)
            }
            @MainActor func swipe(from a: CGPoint, by dx: Double, lift: Bool = true) async {
                for i in 0...20 { fingers([CGPoint(x: a.x + dx * Double(i) / 20, y: a.y)]); await wait(0.01) }
                if lift { fingers([]); await wait(0.8) }
            }
            @MainActor func center(_ name: String) -> CGPoint { frames[name].map { CGPoint(x: $0.midX, y: $0.midY) } ?? .zero }

            await wait(1.5)
            // Separate, because the settings window has to be active and takes the focus for a moment.
            if CommandLine.arguments.contains("--editor") {
                let front = NSWorkspace.shared.frontmostApplication
                model.openSettings()
                NSApp.activate(ignoringOtherApps: true)
                await wait(1)
                let titled = NSApp.windows.first { $0.windowNumber == model.visibleSettingsWindow }
                check("the settings open with the name and number of the page: \(titled?.title ?? "") | \(titled?.subtitle ?? "")", titled?.title == model.profile.pages[model.page].name && titled?.subtitle == String(localized: "Page \(model.page + 1) of \(model.profile.pages.count)"))
                print("info settings window is key:", NSApp.keyWindow?.windowNumber == model.visibleSettingsWindow)
                await editorChecks(model, check)
                await focusChecks(model, check)
                model.edit { $0.night.isOn = true; $0.pages[0].apps = ["com.apple.Chess", "test.missing"] }
                let web = model.addWidget(.web), own = model.addWidget(.builder)
                if let web, let id = try? model.web.installExample() { model.widget(web, \.options.webWidget, default: "").wrappedValue = id }
                let key = model.addWidget(.key)
                if let key {
                    var action = Action()
                    (action.kind, action.target, action.method) = (.homeAssistant, "script.night", "script.turn_on")
                    model.widget(key, \.options.key.action, default: Action()).wrappedValue = action
                    model.widget(key, \.options.key.heldAction, default: Action()).wrappedValue.kind = .media
                }
                // One picture of each section; the numbers are the rows of the sidebar.
                if let window = NSApp.windows.first(where: { $0.windowNumber == model.visibleSettingsWindow }) {
                    print("settings window:", window.windowNumber)
                    // Then the inspectors of the own widgets.
                    for i in 0..<10 {
                        let point = i < 7 ? CGPoint(x: 90, y: [78, 110, 142, 174, 206, 239, 78][i]) : [own, web, key][i - 7].map { center("edit-\($0)") } ?? .zero
                        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                            if let event = NSEvent.mouseEvent(with: type, location: NSPoint(x: point.x, y: window.frame.height - point.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { NSApp.postEvent(event, atStart: false) }
                        }
                        await wait(0.9)
                        // The action of the key is below the symbols.
                        if i == 9 {
                            func scrolls(_ view: NSView?) -> [NSScrollView] { (view as? NSScrollView).map { [$0] } ?? view?.subviews.flatMap(scrolls) ?? [] }
                            let inspector = scrolls(window.contentView).first { $0.convert($0.bounds, to: nil).contains(CGPoint(x: 400, y: 100)) }
                            inspector?.documentView?.scroll(NSPoint(x: 0, y: 380))
                            await wait(0.5)
                        }
                        print("shot", i)
                        await wait(0.9)
                    }
                }
                front?.activate()
                finish()
            }
            // Picture of a web widget from any folder, in several sizes.
            if let i = CommandLine.arguments.firstIndex(of: "--widget"), i + 1 < CommandLine.arguments.count {
                do {
                    var options = Widget.Options()
                    options.webWidget = try model.web.install(URL(filePath: CommandLine.arguments[i + 1]))
                    guard let manifest = model.web[options.webWidget]?.manifest else { throw WebWidgetError.noManifest }
                    let wasAllowed = model.web.isAllowed(manifest)
                    model.web.allow(manifest)
                    model.edit { profile in
                        profile.pages[0].widgets = [(0, 0, 25, 9), (26, 0, 14, 12), (41, 0, 9, 7), (51, 0, 9, 16), (0, 10, 25, 4), (41, 8, 9, 4)].map { x, y, w, h in Widget(.web, Placement(x: x, y: y, w: w, h: h), options: options) }
                    }
                    await wait(15)
                    print("shot widget")
                    await wait(2)
                    if !wasAllowed { model.web.allow(manifest, false) }
                } catch { check("web widget: \(error)", false) }
                finish()
            }
            // Pictures of small widgets with live weather in three themes.
            if CommandLine.arguments.contains("--looks") {
                var options = Widget.Options()
                options.city = City(name: "Berlin, State of Berlin, DE", latitude: 52.52, longitude: 13.41)
                options.cityName = "Zuhause"
                var profile = model.profile
                profile.cellMM = 20
                profile.pages[0].widgets = Widget.Look.allCases.enumerated().flatMap { i, look in
                        [Widget(.weather, Placement(x: i * 6, y: 0, w: 4, h: 3), look: look, options: options), Widget(.clock, Placement(x: i * 6 + 4, y: 0, w: 2, h: 2), look: look),
                         Widget(.cpu, Placement(x: i * 6, y: 3, w: 2, h: 2), look: look), Widget(.memory, Placement(x: i * 6 + 2, y: 3, w: 2, h: 2), look: look), Widget(.disk, Placement(x: i * 6 + 4, y: 2, w: 2, h: 3), look: look)]
                }
                model.use(profile)
                await wait(4)
                if case .ready = model.weather.states[options.city!] { check("live weather arrives", true) } else { check("live weather arrives", false) }
                for (i, theme) in Theme.presets.enumerated() where i > 0 {
                    model.edit { profile in
                        profile.theme = theme
                        for w in profile.pages[0].widgets.indices { profile.pages[0].widgets[w].showsTitle = i < 3 }
                    }
                    await wait(1)
                    print("shot", i)
                    await wait(1)
                }
                // Weather in every look from the smallest size up.
                for (i, look) in Widget.Look.allCases.enumerated() {
                    model.edit { profile in
                        profile.pages[0].widgets = [(0, 0, 15, 11), (0, 11, 15, 5), (15, 0, 8, 4), (15, 4, 8, 11), (23, 0, 20, 16), (43, 0, 21, 10), (43, 10, 20, 6)].map { x, y, w, h in
                            Widget(.weather, Placement(x: x, y: y, w: w, h: h), look: look, options: options)
                        }
                        profile.pages[0].widgets[6] = Widget(.temperature, Placement(x: 43, y: 10, w: 8, h: 6), look: look)
                    }
                    await wait(1)
                    print("shot weather", i)
                    await wait(1)
                }
                // Music in every look from the smallest size up, at last without the permission.
                model.media.simulate(song(), cover: cover)
                for (i, look) in (Widget.Look.allCases + [.family]).enumerated() {
                    if i == 3 { model.media.simulate(MediaFeed.State(title: "Clair de Lune", artist: "Claude Debussy", album: "Suite bergamasque", isPlaying: true), cover: nil, needsPermission: true) }
                    model.edit { profile in
                        profile.pages[0].widgets = [(0, 0, 22, 17), (22, 0, 13, 6), (22, 6, 8, 5), (30, 6, 8, 8), (38, 0, 10, 14), (48, 0, 16, 9), (48, 9, 11, 8)].map { x, y, w, h in
                            Widget(.media, Placement(x: x, y: y, w: w, h: h), look: look)
                        }
                        profile.pages[0].widgets[5].options.showsBackdrop = true
                    }
                    await wait(1)
                    print("shot media", i)
                    await wait(1)
                }
                model.edit { profile in
                    let kinds: [Widget.Kind] = [.clock, .cpu, .gpu, .memory, .temperature, .processes, .cpu, .disk, .network]
                    profile.pages[0].widgets = kinds.enumerated().map { i, kind in Widget(kind, Placement(x: i == 8 ? 0 : i * 8, y: i == 0 ? 0 : i == 8 ? 8 : 0, w: 8, h: i % 8 == 0 ? 8 : i == 6 ? 14 : 16), look: .console) }
                }
                await wait(2)
                print("shot weather console")
                await wait(1)
                profile.pages[0].widgets = Widget.Look.allCases.enumerated().flatMap { i, look in
                    [Widget(.memory, Placement(x: i * 6, y: 0, w: 3, h: 5), look: look), Widget(.memory, Placement(x: i * 6 + 3, y: 0, w: 3, h: 3), look: look), Widget(.memory, Placement(x: i * 6 + 3, y: 3, w: 3, h: 1), look: look)]
                }
                model.use(profile)
                await wait(1)
                print("shot 4")
                await wait(1)
                let soon = Int(Date.now.timeIntervalSince1970)
                try? Data(#"{"five_hour": {"used_percentage": 42, "resets_at": \#(soon + 7000)}, "seven_day": {"used_percentage": 81, "resets_at": \#(soon + 200_000)}}"#.utf8).write(to: model.storage.folder.appending(path: ClaudeLimits.fileName))
                profile.pages[0].widgets = Widget.Look.allCases.enumerated().flatMap { i, look in
                    [Widget(.claudeLimits, Placement(x: i * 4, y: 0, w: 4, h: 3), look: look), Widget(.claudeLimits, Placement(x: i * 4, y: 3, w: 2, h: 2), look: look), Widget(.claudeLimits, Placement(x: i * 4 + 2, y: 3, w: 2, h: 1), look: look)]
                } + [Widget(.claudeSessions, Placement(x: 12, y: 0, w: 4, h: 3)), Widget(.claudeSessions, Placement(x: 12, y: 3, w: 3, h: 2))]
                model.use(profile)
                await wait(2)
                check("Claude Code lists its sessions", model.claude.sessions?.isEmpty == false)
                check("limits arrive", model.claude.limits?.fiveHours?.used == 0.42)
                print("shot 5")
                await wait(1)
                let hub = Connection(kind: .github, name: "Self-test")
                var linked = Widget.Options()
                linked.connection = hub.id
                model.edit { profile in
                    // Every height from the smallest one up, with and without a title.
                    profile.pages[0].widgets = [7, 8, 9, 10, 7].enumerated().map { i, h in
                        var widget = Widget(.github, Placement(x: i * 12, y: 0, w: 11, h: h), options: linked)
                        widget.showsTitle = i < 4
                        return widget
                    } + [(0, 11), (11, 16), (27, 37)].map { x, w in Widget(.githubCalendar, Placement(x: x, y: 10, w: w, h: 7), options: linked) }
                }
                let start = Contribution.calendar.startOfDay(for: .now).addingTimeInterval(-370 * 86400)
                var year = Reading(id: Contribution.reading, label: "", value: "1234", link: URL(string: "file:///nothing"))
                year.days = (0...370).map { Contribution(day: start.addingTimeInterval(Double($0) * 86400), count: $0 % 5, level: $0 * 7 % 11 % 5) }
                model.connections.simulate(GitHubEntry.allCases.map { Reading(id: $0.rawValue, label: "", value: "3") } + [year], for: hub)
                await wait(1)
                print("shot 6")
                await wait(1)
                model.edit { $0.night.isOn = true; ($0.night.start, $0.night.end) = (0, 1439) }
                await wait(1.5)
                print("shot 7")
                await wait(1)
                // What this Mac reports, then a MacBook with a low mouse, each with numbers and bars.
                model.edit { profile in
                    profile.night.isOn = false
                    var bars = Widget.Options()
                    bars.showsBars = true
                    profile.pages[0].widgets = [(0, 16, 10), (17, 11, 8), (29, 7, 7)].flatMap { x, w, h in
                        [Widget(.batteries, Placement(x: x, y: 0, w: w, h: h)), Widget(.batteries, Placement(x: x, y: h, w: w, h: min(h, 16 - h)), options: bars)]
                    }
                }
                await wait(2)
                print("info batteries:", model.system.data.sample.batteries.map { "\($0.kind) \(Int($0.level * 100)) %" })
                print("shot 8")
                await wait(1)
                model.system.simulatedBatteries = [
                    .init(id: 1, name: "InternalBattery-0", kind: .mac, level: 0.64, isCharging: true), .init(id: 2, name: "MX Master 3S", kind: .mouse, level: 0.15, isLow: true),
                    .init(id: 3, name: "AirPods Pro", kind: .headphones, level: 0.8, parts: [.init(name: "Left", level: 0.8), .init(name: "Right", level: 0.9), .init(name: "Case", level: 0.35)]),
                    .init(id: 4, name: "MX KEYS S", kind: .keyboard, level: 0.85), .init(id: 5, name: "DualSense Wireless Controller", kind: .gamepad, level: 1),
                ]
                await wait(1.5)
                print("shot 9")
                await wait(1)
                // Own widgets: every style alone, several values in narrow, wide and low widgets, and the example of a web widget.
                func parts(_ styles: [BuilderPart.Style], _ values: [SystemValue]) -> Widget.Options {
                    var options = Widget.Options()
                    options.parts = zip(styles, values).map { style, value in
                        var source = ValueSource()
                        source.system = value
                        var part = BuilderPart(style, source)
                        part.warning = value == .diskUsed ? 1 : nil
                        return part
                    }
                    return options
                }
                var example = Widget.Options()
                example.webWidget = (try? model.web.installExample()) ?? ""
                model.edit { profile in
                    profile.pages[0].widgets = [
                        Widget(.builder, Placement(x: 0, y: 0, w: 9, h: 7), options: parts([.number], [.cpu])), Widget(.builder, Placement(x: 9, y: 0, w: 9, h: 7), options: parts([.ring], [.memory])),
                        Widget(.builder, Placement(x: 18, y: 0, w: 11, h: 7), options: parts([.chart], [.cpu])), Widget(.builder, Placement(x: 29, y: 0, w: 9, h: 7), options: parts([.bar], [.diskUsed])),
                        Widget(.builder, Placement(x: 38, y: 0, w: 11, h: 10), options: parts([.number, .bar, .bar, .chart], [.received, .memory, .diskUsed, .cpu])),
                        Widget(.builder, Placement(x: 0, y: 7, w: 25, h: 7), options: parts([.ring, .chart, .number, .bar], [.cpu, .received, .cpuTemperature, .memory])),
                        Widget(.builder, Placement(x: 0, y: 14, w: 25, h: 3), options: parts([.number, .bar, .ring], [.cpu, .memory, .diskFree])),
                        Widget(.web, Placement(x: 49, y: 0, w: 14, h: 10), options: example), Widget(.web, Placement(x: 26, y: 10, w: 9, h: 7), options: example),
                    ]
                }
                await wait(12)
                print("shot 10")
                await wait(1)
                finish()
            }
            let middle = CGPoint(x: size.width / 2, y: size.height / 3)
            let pointer = NSEvent.mouseLocation, frontmost = NSWorkspace.shared.frontmostApplication?.processIdentifier

            check("starts on page 1", model.page == 0)
            let svg = URL.temporaryDirectory.appending(path: "glasdeck-selftest.svg")
            defer { try? FileManager.default.removeItem(at: svg) }
            try? Data(#"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 20"><rect width="10" height="10" fill="red"/></svg>"#.utf8).write(to: svg)
            let picture = ImageFile.scaled(svg, to: 256, as: .png).flatMap { NSBitmapImageRep(data: $0) }
            check("an SVG becomes an image", picture?.pixelsWide == 128 && picture?.pixelsHigh == 256 && picture?.colorAt(x: 64, y: 64)?.redComponent ?? 0 > 0.9 && picture?.colorAt(x: 64, y: 192)?.alphaComponent == 0)
            try? Data("<svg".utf8).write(to: svg)
            check("a damaged SVG is refused", ImageFile.scaled(svg, to: 256, as: .png) == nil)
            await tap(center("dot1"))
            check("tap on dot 2 opens page 2", model.page == 1)
            await swipe(from: middle, by: -600)
            check("swipe left opens page 3", model.page == 2)
            await swipe(from: middle, by: 60)
            check("short slow swipe stays", model.page == 2)
            for _ in 0..<3 { await swipe(from: middle, by: 600) }
            check("swipe right stops at page 1", model.page == 0)
            await swipe(from: middle, by: 400, lift: false)
            await wait(1.8)
            check("lost finger during a swipe stays on the page", model.page == 0)
            await mediaChecks(model, check, tap: tap, swipe: { await swipe(from: $0, by: $1) })
            model.go(to: 2)

            // One panel is connected, so its own location stands for the chosen one, and a wrong one for a missing panel.
            let assigned = model.touch.panel
            if let place = model.touch.panels.first {
                model.touch.assign(to: place + 1)
                await wait(1)
                check("a missing touch panel leaves the others in use", model.touch.state == .running && model.touch.panels.contains(place))
                model.touch.assign(true)
                await wait(1)
                let page = model.page
                for _ in 0..<5 { model.touch.receive([Contact(id: 0, x: center("dot0").x / size.width, y: center("dot0").y / size.height)], from: place); await wait(0.01) }
                fingers([])
                await wait(1)
                check("a finger assigns its touch panel and is no tap", model.touch.panel == place && !model.touch.isAssigning && model.touch.state == .running && model.page == page)
                model.touch.assign(to: assigned)
                await wait(1)
            } else { check("the touch panel has a USB location", false) }

            model.showsTouchTest = true
            await wait(0.5)
            await tap(center("button"))
            check("tap presses the button once", taps == 1)
            for _ in 0..<5 { fingers([center("button")]); await wait(0.01) }
            await wait(1.8)
            print("info after lost finger: taps \(taps), contacts \(model.touch.contacts.count)")
            check("lost finger is not a tap", taps == 1 && model.touch.contacts.isEmpty)
            for _ in 0..<5 { fingers([center("button")]); await wait(0.01) }
            model.showsDashboard = false
            await wait(0.5)
            check("hiding the dashboard releases the panel", model.touch.state == .stopped && !NSApp.windows.contains { $0 is DashboardPanel && $0.isVisible })
            check("and stops measuring", model.system.topics.isEmpty)
            model.showsDashboard = true
            await wait(0.8)
            check("showing it again seizes the panel", model.touch.state == .running)
            check("losing the panel is not a tap", taps == 1)
            await tap(center("button"))
            check("touch works again", taps == 2)
            let old = model.touch.calibration
            for x in [0.05, 0.5, 0.95] { for y in [0.12, 0.88] { await tap(CGPoint(x: x * size.width + 10, y: y * size.height)) } }
            await tap(center("calibrate"))
            let corrected = model.touch.calibration.apply(CGPoint(x: 0.5 + 10 / size.width, y: 0.5))
            check("calibration removes the offset", model.touch.calibration != old && abs(corrected.x - 0.5) < 0.001 && abs(corrected.y - 0.5) < 0.001)
            model.touch.calibrate(old == Calibration() ? nil : old)
            // The close button moves when the calibration buttons go.
            await wait(0.5)
            await tap(center("close"))
            check("close ends the touch test", !model.showsTouchTest)
            fingers([middle, CGPoint(x: 100, y: 100)])
            check("second finger is seen", model.touch.contacts.count == 2)
            fingers([])
            await wait(0.3)
            // The user may be moving the mouse, so a difference is only reported.
            print("info pointer unchanged:", NSEvent.mouseLocation == pointer, "| focus unchanged:", NSWorkspace.shared.frontmostApplication?.processIdentifier == frontmost)

            check("settings are closed", model.visibleSettingsWindow == nil)
            for _ in 0..<90 { fingers([center("dot0")]); await wait(0.01) }
            fingers([])
            await wait(0.8)
            check("long press on the dots opens the settings", model.visibleSettingsWindow != nil)
            print("settings window:", model.visibleSettingsWindow ?? -1)
            check("and does not turn the page", model.page == 2)
            // The settings are open on page 3. Another app opens its page, and Glasdeck returns to the edited one.
            let own = Bundle.main.bundleIdentifier ?? "", unchanged = model.profile
            model.edit { $0.pages[1].apps = ["test.browser"] }
            model.appCameToFront(own)
            model.appCameToFront("test.browser")
            check("an app brings up its page", model.page == 1)
            model.appCameToFront(own)
            check("the settings return to the edited page", model.page == 2)
            model.appCameToFront("test.browser")
            model.appCameToFront("test.other")
            check("an app without a page leads back", model.page == 2)
            // A real change of the app in front, reported by macOS.
            if let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first {
                let front = NSWorkspace.shared.frontmostApplication
                // macOS reports no change if the Finder is already in front.
                if front == finder { NSApp.activate(ignoringOtherApps: true); await wait(0.8) }
                model.edit { $0.pages[0].apps = ["com.apple.finder"] }
                NSWorkspace.shared.open(finder.bundleURL ?? URL(filePath: "/"))
                await wait(1.2)
                check("the Finder brings up its page", model.page == 0)
                front?.activate()
                await wait(0.8)
            }
            while model.history.canUndo { model.undo() }
            check("undo removes the apps", model.profile == unchanged)
            model.go(to: 2)
            await profileChecks(model, check)
            await actionChecks(model, check, tap: tap, hold: { point in
                for _ in 0..<90 { fingers([point]); await wait(0.01) }
                fingers([])
                await wait(0.6)
            }, swipe: { await swipe(from: $0, by: 600) })
            print("touch panel:", model.touch.state)
            if let shots = CommandLine.arguments.firstIndex(of: "--hold").map({ CommandLine.arguments[$0 + 1] }).flatMap(Double.init) {
                for page in [0, 3, model.profile.pages.count - 2, model.profile.pages.count - 1] { model.go(to: page); await wait(shots) }
            }
            if let mock { do { try await model.connections.delete(mock) } catch { check("cleanup: \(error)", false) } }
            model.touch.stop()
            finish()
        }
    }

    /// A web widget in the preview must not get what is typed beside it.
    private static func focusChecks(_ model: AppModel, _ check: (String, Bool) -> Void) async {
        func find<T: NSView>(_ type: T.Type, _ view: NSView?) -> T? { view as? T ?? view?.subviews.lazy.compactMap { find(type, $0) }.first }
        func settle(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        guard let window = NSApp.windows.first(where: { $0.windowNumber == model.visibleSettingsWindow }), let web = model.addWidget(.web) else { check("web widget added", false); return }
        let folder = model.web.folder.appending(path: "test.focus")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? Data(#"{"id": "test.focus", "name": "Focus"}"#.utf8).write(to: folder.appending(path: "manifest.json"))
        try? Data("<!DOCTYPE html><input id=i autofocus><script>window.tries = 0; window.keys = ''; addEventListener('keydown', (e) => keys += e.key); setInterval(() => { tries++; i.blur(); i.focus(); }, 100)</script>".utf8).write(to: folder.appending(path: "index.html"))
        model.web.reload()
        guard let field = find(NSTextField.self, window.contentView), window.makeFirstResponder(field) else { check("found a text field", false); return }
        model.widget(web, \.options.webWidget, default: "").wrappedValue = "test.focus"
        await settle(2)
        let editor = field.currentEditor(), before = field.stringValue
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            if let event = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, characters: "q", charactersIgnoringModifiers: "q", isARepeat: false, keyCode: 12) { window.sendEvent(event) }
        }
        await settle(0.5)
        let seen = try? await find(WKWebView.self, window.contentView)?.evaluateJavaScript("(tries > 5) + '|' + keys") as? String
        check("a web widget cannot take the focus from a text field: \(seen ?? "nothing")", editor != nil && window.firstResponder === editor && field.stringValue == before + "q" && seen == "true|")
        model.deleteWidget(web)
    }

    /// Drags with the mouse in the real settings window.
    private static func editorChecks(_ model: AppModel, _ check: (String, Bool) -> Void) async {
        guard let window = NSApp.windows.first(where: { $0.windowNumber == model.visibleSettingsWindow }) else { check("settings window is open", false); return }
        func drag(_ name: String, by delta: CGSize) async {
            guard let frame = frames[name] else { check("found \(name)", false); return }
            for step in 0...12 {
                let point = NSPoint(x: frame.midX + delta.width * Double(min(step, 10)) / 10, y: window.frame.height - frame.midY - delta.height * Double(min(step, 10)) / 10)
                let type: NSEvent.EventType = step == 0 ? .leftMouseDown : step == 12 ? .leftMouseUp : .leftMouseDragged
                if let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) {
                    window.sendEvent(event)
                }
                try? await Task.sleep(for: .milliseconds(15))
            }
            try? await Task.sleep(for: .milliseconds(500))
        }
        model.addPage()
        guard let clock = model.addWidget(.clock), let batteries = model.addWidget(.batteries) else { check("widgets added", false); return }
        try? await Task.sleep(for: .milliseconds(600))
        func place(_ id: UUID) -> Placement? { model.profile.pages[model.page].widgets.first { $0.id == id }?.place }
        guard let frame = frames["edit-\(clock)"], let before = place(clock) else { check("clock is shown in the preview", false); return }
        // The frame is the card, which is smaller than its cells.
        let grid = model.grid, scale = frame.width / grid.card(before).width
        let cell = CGSize(width: grid.cellWidth * scale, height: grid.cellHeight * scale)
        await drag("edit-\(clock)", by: CGSize(width: cell.width * 32, height: cell.height * 7))
        check("dragging moves a widget", place(clock) == Placement(x: before.x + 32, y: before.y + 7, w: before.w, h: before.h))
        await drag("resize-\(clock)", by: CGSize(width: cell.width * 5, height: cell.height * 3))
        check("the handle resizes it", place(clock).map { $0.w == before.w + 5 && $0.h == before.h + 3 } == true)
        let steps = model.history
        model.undo()
        check("a drag is one undo step", place(clock) == Placement(x: before.x + 32, y: before.y + 7, w: before.w, h: before.h))
        model.redo()
        check("redo brings it back", model.history.value == steps.value)
        await drag("edit-\(batteries)", by: CGSize(width: cell.width * 20, height: 0))
        let a = place(clock)!, b = place(batteries)!
        check("widgets never overlap", !a.overlaps(b))

        // A page chosen in the sidebar while a widget is selected.
        func click(_ name: String) async {
            guard let frame = frames[name] else { check("found \(name)", false); return }
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                if let event = NSEvent.mouseEvent(with: type, location: NSPoint(x: frame.midX, y: window.frame.height - frame.midY), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { NSApp.postEvent(event, atStart: false) }
                try? await Task.sleep(for: .milliseconds(80))
            }
            try? await Task.sleep(for: .milliseconds(500))
        }
        let edited = model.page
        // The arrows are in the toolbar, which has no coordinates of the window content.
        let arrows = (window.toolbar?.items ?? []).compactMap(\.view).map { $0.convert($0.bounds, to: nil) }.sorted { $0.minX < $1.minX }
        for way in ["sidebar", "arrows", "dots"] {
            var stale = 0
            model.go(to: 0)
            try? await Task.sleep(for: .seconds(1))
            for i in 0..<6 {
                let target = (i + 1) % 2, page = model.profile.pages[model.page], next = model.profile.pages[target].id
                guard let widget = page.widgets.first, let card = frames["edit-\(widget.id)"] else { check("the page has a widget", false); break }
                await click("edit-\(widget.id)")
                frames["preview-\(next)"] = nil
                switch way {
                case "sidebar": await click("page-\(next)")
                case "arrows":
                    frames["arrow"] = arrows.dropFirst(target).first.map { CGRect(x: $0.minX, y: window.frame.height - $0.maxY, width: $0.width, height: $0.height) }
                    await click("arrow")
                default:
                    // Here the preview reacts like the display. The dots are found from the place of the widget.
                    let scale = card.width / grid.card(grid.fit(page.widgets.map(\.place))[0]!).width, own = grid.card(grid.fit(page.widgets.map(\.place))[0]!)
                    let dot = CGPoint(x: model.canvas.size.width / 2 + (Double(target) - Double(model.profile.pages.count - 1) / 2) * grid.navHeight * 0.9 * 1.4, y: model.canvas.size.height - grid.navHeight / 2)
                    frames["dot"] = CGRect(x: card.minX + (dot.x - own.minX) * scale, y: card.minY + (dot.y - own.minY) * scale, width: 0, height: 0)
                    model.settingsSection = .navigation
                    try? await Task.sleep(for: .milliseconds(300))
                    await click("dot")
                }
                if model.page != target || frames["preview-\(next)"] == nil { stale += 1 }
                model.settingsSection = .widgets
                try? await Task.sleep(for: .milliseconds(300))
            }
            check("the preview follows the \(way) while a widget is selected, \(stale) of 6 stale", stale == 0)
        }
        model.go(to: edited)
        try? await Task.sleep(for: .seconds(1))
        for section in [SettingsView.Section.style, .navigation] {
            model.settingsSection = section
            try? await Task.sleep(for: .milliseconds(300))
            frames["resize-\(clock)"] = nil
            await click("edit-\(clock)")
            check("a click on a widget under \(section) leads to its settings", model.settingsSection == .widgets && frames["resize-\(clock)"] != nil)
        }
        // The next check types into the title of a widget.
        await click("edit-\(clock)")
    }

    /// Needs the mock server of the self-test script.
    private static func actionChecks(_ model: AppModel, _ check: (String, Bool) -> Void, tap: (CGPoint) async -> Void, hold: (CGPoint) async -> Void, swipe: (CGPoint) async -> Void) async {
        model.addPage()
        guard let key = model.addWidget(.key) else { check("key added", false); return }
        func set(_ change: (inout Action) -> Void) {
            var action = Action()
            change(&action)
            model.widget(key, \.options.key.action, default: Action()).wrappedValue = action
        }
        let card = model.grid.card(model.profile.pages[model.page].widgets[0].place), keyCenter = CGPoint(x: card.midX, y: card.midY)
        func settle() async { try? await Task.sleep(for: .milliseconds(700)) }
        await settle()
        let page = model.page, first = model.profile.pages[0].id
        set { $0.kind = .page; $0.page = first }
        await swipe(keyCenter)
        check("a swipe that starts on a key turns the page and does not press it", model.page == page - 1)
        model.go(to: page)
        await settle()
        await tap(keyCenter)
        check("tap on a key switches the page", model.page == 0)
        model.go(to: page)
        // Tap: page 1, hold: the last page but one.
        var second = Action()
        second.kind = .page
        second.page = model.profile.pages[page - 1].id
        model.widget(key, \.options.key.heldAction, default: Action()).wrappedValue = second
        await settle()
        await hold(keyCenter)
        check("holding a key runs only the second action", model.page == page - 1)
        model.go(to: page)
        await settle()
        await tap(keyCenter)
        check("a tap still runs the first action", model.page == 0)
        model.go(to: page)
        // The key stays on the screen, as it does when the second action opens a website.
        second.page = model.profile.pages[page].id
        model.widget(key, \.options.key.heldAction, default: Action()).wrappedValue = second
        await settle()
        await hold(keyCenter)
        check("lifting the finger after holding does not run the first action", model.page == page)
        model.go(to: page)
        await settle()
        await tap(keyCenter)
        check("the next tap runs the first action again", model.page == 0)
        model.go(to: page)
        set { $0.kind = .url; $0.target = "file:///System/Applications/Calculator.app" }
        model.actions.run(model.profile.pages[page].widgets[0].options.key.action, for: key)
        await settle()
        check("a website key opens no files", { if case .failed = model.actions.results[key] { true } else { false } }())
        check("an unknown command is not approved", !ShellApproval.isApproved("echo \(UUID())"))
        let asked = OSAllocatedUnfairLock(initialState: 0), item = UUID()
        let secrets = Secrets { _ in
            if asked.withLock({ $0 += 1; return $0 }) < 3 { throw NSError(domain: NSOSStatusErrorDomain, code: Int(errSecUserCanceled)) }
            return "secret"
        }
        for _ in 1...3 { _ = try? await secrets.read(item, asks: false) }
        check("a refused keychain is not asked again", asked.withLock { $0 } == 1)
        _ = try? await secrets.read(item, asks: true)
        let secret = try? await secrets.read(item, asks: true)
        _ = try? await secrets.read(item, asks: false)
        check("the user can have it asked again", asked.withLock { $0 } == 3 && secret == "secret")
        check("a short text can be allowed at once", ApprovalQuestion("", "", text: "echo 1").allow.isEnabled)
        let long = ApprovalQuestion("", "", text: Array(repeating: "echo 1", count: 60).joined(separator: "\n")), wasEnabled = long.allow.isEnabled
        long.scroll.documentView?.scroll(NSPoint(x: 0, y: 100_000))
        check("a long text can be allowed only after its end was shown", !wasEnabled && long.allow.isEnabled)

        // A file link is refused, so the browser stays closed, but the tap has to arrive.
        let hub = Connection(kind: .github, name: "Self-test")
        if let github = model.addWidget(.github) {
            model.widget(github, \.options.connection, default: nil).wrappedValue = hub.id
            model.connections.simulate([Reading(id: "reviews", label: "reviews", value: "3", link: URL(string: "file:///nothing"))], for: hub)
            await settle()
            // The first row, below the title line.
            func tapFirstRow() async {
                guard let place = model.profile.pages[model.page].widgets.last?.place else { return }
                let card = model.grid.card(place)
                await tap(CGPoint(x: card.midX, y: card.minY + model.grid.unit * 0.6))
            }
            func isOpened() -> Bool { if case .failed = model.actions.results[github] { true } else { false } }
            await tapFirstRow()
            check("tap on a GitHub entry opens its link", isOpened())
            // The entry with 0 has no link here, so the tap only counts once the next entry has moved up.
            model.connections.simulate([Reading(id: "reviews", label: "reviews", value: "0", number: 0), Reading(id: "pulls", label: "pulls", value: "2", link: URL(string: "file:///nothing"), number: 2)], for: hub)
            try? await Task.sleep(for: .seconds(4))
            await tapFirstRow()
            check("a GitHub entry with 0 is shown by default", !isOpened())
            model.widget(github, \.options.hidesZeros, default: false).wrappedValue = true
            await settle()
            await tapFirstRow()
            check("a GitHub entry with 0 can be hidden", isOpened())
            model.deleteWidget(github)
        } else { check("GitHub widget added", false) }
        guard let server = ProcessInfo.processInfo.environment["GLASDECK_MOCK"] else { print("info no mock server"); return }
        var connection = Connection(kind: .homeAssistant, name: "Self-test")
        connection.address = server
        do {
            try await model.connections.save(connection, secret: "selftest")
            check("the token is in the keychain", try Keychain.read(connection.id) == "selftest")
            check("and not in the file", try !String(contentsOf: model.storage.folder.appending(path: "connections.json"), encoding: .utf8).contains("selftest"))
            check("entities are listed", try await model.connections.client(connection).entities().count == 3)
        } catch { check("connection: \(error)", false) }
        // Two matches take more room than the line that says there are none.
        let pickers = ["e t", "nothing"].map { search in
            NSHostingView(rootView: VStack { EntityPicker(store: model.connections, connection: connection.id, chosen: .constant([]), search: search) }.frame(width: 400))
        }
        let window = NSWindow(contentRect: NSRect(x: -5000, y: -5000, width: 400, height: 400), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSStackView(views: pickers)
        window.orderBack(nil)
        await settle()
        check("the search finds entities", pickers[0].fittingSize.height > pickers[1].fittingSize.height + 10)
        window.close()
        guard let home = model.addWidget(.homeAssistant) else { check("widget added", false); return }
        model.widget(home, \.options.connection, default: nil).wrappedValue = connection.id
        model.widget(home, \.options.entities, default: []).wrappedValue = ["light.desk", "sensor.battery"]
        model.widget(home, \.options.names, default: [:]).wrappedValue = ["sensor.battery": "Akku Keller"]
        await settle()
        func lamp() -> Bool? { if case let .ready(list) = model.connections.states[connection.id] { list.first { $0.id == "light.desk" }?.isOn } else { nil } }
        check("values arrive", lamp() == false)
        set { $0.kind = .homeAssistant; $0.connection = connection.id; $0.method = "homeassistant.toggle"; $0.target = "light.desk" }
        await tap(keyCenter)
        await settle()
        check("the key switches the lamp", lamp() == true)
        model.widget(home, \.options.entities, default: []).wrappedValue = ["script.night"]
        await settle()
        if let place = model.profile.pages[model.page].widgets.first(where: { $0.id == home })?.place {
            let card = model.grid.card(place)
            await tap(CGPoint(x: card.midX, y: card.minY + model.grid.unit * 0.6))
        }
        await settle()
        let started = try? await URLSession.shared.data(from: URL(string: server + "/called")!).0
        check("a tap starts a script", started.map { String(decoding: $0, as: UTF8.self) } == #"["/api/services/script/turn_on", {"entity_id": "script.night"}]"#)
        model.widget(home, \.options.entities, default: []).wrappedValue = ["light.desk", "sensor.battery"]
        await settle()
        // The mock server answers the next requests for a state with 503.
        _ = try? await URLSession.shared.data(from: URL(string: server + "/outage")!)
        try? await Task.sleep(for: .seconds(7))
        check("a short outage keeps the values", lamp() == true)
        set { $0.kind = .http; $0.method = "POST"; $0.target = server + "/hook"; $0.body = "hello" }
        var allowed = URLRequest(url: URL(string: server + "/hook")!)
        (allowed.httpMethod, allowed.httpBody) = ("POST", Data("hello".utf8))
        check("an unknown request is not approved", !HTTPApproval.isApproved(allowed))
        HTTPApproval.allow(allowed, true)
        allowed.httpBody = Data("other".utf8)
        check("another body needs its own approval", !HTTPApproval.isApproved(allowed))
        allowed.httpBody = Data("hello".utf8)
        defer { HTTPApproval.allow(allowed, false) }
        await tap(keyCenter)
        await settle()
        let answer = try? await URLSession.shared.data(from: URL(string: server + "/hook")!).0
        check("the HTTP action sends its body", answer.map { String(decoding: $0, as: UTF8.self) } == "\"hello\"")
        await ownWidgetChecks(model, check, server: server, connection: connection.id, tap: tap)
        for kind in [Widget.Kind.calendar, .reminders, .media, .note] { model.addWidget(kind) }
        if let note = model.profile.pages[page].widgets.last?.id { model.widget(note, \.options.text, default: "").wrappedValue = "Mülltonne rausstellen" }
        set { $0.kind = .app; $0.target = "/System/Applications/Calculator.app" }
        model.widget(key, \.options.key.picture, default: .app).wrappedValue = .app
        model.widget(key, \.options.key.label, default: "").wrappedValue = "Rechner"
        await settle()
        mock = connection.id
    }

    static func song(shuffled: Bool = false) -> MediaFeed.State {
        var state = MediaFeed.State(title: "Clair de Lune", artist: "Claude Debussy", album: "Suite bergamasque", isPlaying: true, duration: 312, position: 97)
        (state.volume, state.isShuffled, state.repeats, state.isFavorite) = (0.5, shuffled, .one, true)
        return state
    }

    static var cover: NSImage {
        NSImage(size: NSSize(width: 600, height: 600), flipped: false) { area in
            NSGradient(colors: [.systemIndigo, .systemPink, .systemOrange])?.draw(in: area, angle: 60)
            NSColor.white.withAlphaComponent(0.85).setFill()
            NSBezierPath(ovalIn: area.insetBy(dx: 190, dy: 190)).fill()
            return true
        }
    }

    /// The music widget with invented music, so that the one of the user is left alone.
    private static func mediaChecks(_ model: AppModel, _ check: (String, Bool) -> Void, tap: (CGPoint) async -> Void, swipe: (CGPoint, Double) async -> Void) async {
        let before = model.profile, grid = model.grid
        defer { model.use(before); model.go(to: 0) }
        model.media.simulate(song(), cover: cover)
        model.edit { $0.pages[0].widgets = [Widget(.media, Placement(x: grid.columns / 3, y: 0, w: grid.columns / 3, h: grid.rows), look: .orbit)] }
        try? await Task.sleep(for: .seconds(1))
        guard let dial = frames["media dial"], let play = frames["media play"], let shuffle = frames["media shuffle"] else { check("the music widget is shown", false); return }
        await tap(CGPoint(x: play.midX, y: play.midY))
        await tap(CGPoint(x: shuffle.midX, y: shuffle.midY))
        check("play and shuffle react to a tap", !model.media.state.isPlaying && model.media.state.isShuffled == true)
        await swipe(CGPoint(x: dial.maxX - 10, y: dial.midY), -600)
        check("a swipe over the music dial turns the page", model.page == 1)
    }

    /// Builder and web widgets, among them one that tries to send data out.
    private static func ownWidgetChecks(_ model: AppModel, _ check: (String, Bool) -> Void, server: String, connection: UUID, tap: (CGPoint) async -> Void) async {
        let page = model.page
        model.addPage()
        defer { model.deletePage(model.page); model.go(to: page) }
        func settle(_ seconds: Double = 1) async { try? await Task.sleep(for: .seconds(seconds)) }
        guard let own = model.addWidget(.builder), let web = model.addWidget(.web) else { check("own widgets added", false); return }
        var system = ValueSource(), entity = ValueSource(), address = ValueSource()
        system.system = .memory
        (entity.kind, entity.connection, entity.reading) = (.connection, connection, "sensor.battery")
        (address.kind, address.address, address.path) = (.web, server + "/values", "rooms.0.temp")
        model.widget(own, \.options.parts, default: []).wrappedValue = [BuilderPart(.chart, system), BuilderPart(.bar, entity), BuilderPart(.number, address)]
        await settle(3.5)
        func number(_ source: ValueSource) -> Double? { if case let .ready(value) = model.values.state(source) { value.number } else { nil } }
        check("the builder reads this Mac", (1...100).contains(number(system) ?? 0) && (model.values.histories[system]?.count ?? 0) > 1)
        check("the builder reads a connection", number(entity) == 42.5)
        check("an address waits for the permission", model.values.state(address) == .notAllowed)
        model.values.allow(address.address)
        await settle()
        check("then its value arrives", number(address) == 21.5)
        model.values.forbid(address.address)

        func view() -> WKWebView? {
            func find(_ view: NSView) -> WKWebView? { view as? WKWebView ?? view.subviews.lazy.compactMap(find).first }
            return NSApp.windows.first { $0 is DashboardPanel }?.contentView.flatMap(find)
        }
        func run(_ script: String) async -> String {
            do { return try await view()?.evaluateJavaScript(script) as? String ?? "nothing" } catch { return "\(error)" }
        }
        func center(_ id: UUID) -> CGRect { model.grid.card(model.profile.pages[model.page].widgets.first { $0.id == id }?.place ?? Placement(x: 0, y: 0, w: 1, h: 1)) }
        do {
            let id = try model.web.installExample()
            model.widget(web, \.options.webWidget, default: "").wrappedValue = id
            model.widget(web, \.options.settings, default: [:]).wrappedValue = ["title": .text("Load")]
            await settle(3)
            let content = await run("document.getElementById('title').textContent + '|' + document.getElementById('value').textContent + '|' + getComputedStyle(document.body).color")
            check("the example shows its setting, a value and the theme", content.wholeMatch(of: /Load\|\d+ %\|rgb.*/) != nil)
            print("info example:", content)
            // The button is at the lower edge.
            let card = center(web)
            await tap(CGPoint(x: card.midX, y: card.maxY - model.grid.unit * 0.3))
            check("a tap presses its button", await run("document.getElementById('button').textContent") == "1")
            try Data("<!DOCTYPE html><p id=new>changed".utf8).write(to: model.web.folder.appending(path: "\(id)/index.html"))
            model.web.reload()
            await settle(1.5)
            check("a changed file is loaded", await run("document.getElementById('new').textContent") == "changed")

            let folder = URL.temporaryDirectory.appending(path: "glasdeck-hostile-\(UUID())", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(#"{"id": "test.hostile", "name": "Hostile", "permissions": {"values": ["cpu.usage"], "hosts": ["127.0.0.1"], "links": true}}"#.utf8).write(to: folder.appending(path: "manifest.json"))
            try Data(hostile.replacing("SERVER", with: server).utf8).write(to: folder.appending(path: "index.html"))
            // A damaged one with the same name is in the way.
            try FileManager.default.createDirectory(at: model.web.folder.appending(path: "test.hostile"), withIntermediateDirectories: true)
            model.widget(web, \.options.webWidget, default: "").wrappedValue = try model.web.install(folder)
            await settle()
            check("a widget with a server waits for the permission", view() == nil)
            guard let manifest = model.web["test.hostile"]?.manifest else { check("hostile widget installed", false); return }
            model.web.allow(manifest)
            await settle(6)
            let report = await run("JSON.stringify(window.report)"), place = await run("location.href")
            model.web.allow(manifest, false)
            print("info hostile:", report)
            let found = (try? JSONSerialization.jsonObject(with: Data(report.utf8)) as? [String: String]) ?? [:]
            check("the bridge reaches the listed server", found["listed"] == "21.5")
            check("but no other one", ["unlisted", "file"].allSatisfy { found[$0]?.hasPrefix("refused") == true })
            check("opening a page needs a tap", found["open"]?.hasPrefix("refused") == true)
            check("a redirect to another server is not followed", found["redirect"] == "302")
            let outside = ["fetch", "xhr", "folder", "socket", "rtc", "frameRtc", "worker", "eval", "clipboard", "copy", "frameClipboard", "camera"].filter { found[$0]?.hasPrefix("refused") != true }
            check("the web view reaches neither network nor clipboard \(outside)", outside.isEmpty && !found.isEmpty)
            let leaks = try await URLSession.shared.data(from: URL(string: server + "/leaks")!).0
            check("nothing has arrived at the server \(String(decoding: leaks, as: UTF8.self))", leaks == Data("[]".utf8))
            check("the widget is still on its page: \(place)", place.prefix { $0 != "#" } == "glasdeck-widget://test.hostile/index.html")
            await settle(0.5)
            check("without the permission it is gone", view() == nil)

            // The example in the project, with servers that answer in every way.
            let source = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../Web-Widgets/service-status").standardizedFileURL
            let status = URL.temporaryDirectory.appending(path: "glasdeck-status-\(UUID())", directoryHint: .isDirectory)
            try FileManager.default.copyItem(at: source, to: status)
            defer { try? FileManager.default.removeItem(at: status) }
            let services = [("ok", "\(server)/values"), ("login", "\(server)/status/401"), ("moved", "\(server)/redirect"), ("vpn", "\(server)/status/403"), ("gone", "\(server)/status/404"), ("broken", "\(server)/status/502"), ("dead", "http://127.0.0.1:1"), ("other", "http://localhost")]
            let list = services.map { #"{"name": "\#($0.0)", "url": "\#($0.1)"}"# }.joined(separator: ",")
            try Data(#"{"id": "test.status", "name": "Status", "services": [\#(list)], "permissions": {"hosts": ["127.0.0.1"]}, "settings": [{"key": "seconds", "type": "number", "label": "s", "default": 60}]}"#.utf8).write(to: status.appending(path: "manifest.json"))
            model.widget(web, \.options.webWidget, default: "").wrappedValue = try model.web.install(status)
            guard let manifest = model.web["test.status"]?.manifest else { check("status widget installed", false); return }
            model.web.allow(manifest)
            defer { model.web.allow(manifest, false) }
            await settle(3)
            let states = "[...document.querySelectorAll('#list > div')].map((e) => e.innerText.split(' ')[0] + ':' + e.className.split(' ')[1]).sort().join()"
            let first = await run(states)
            check("one failure does not count yet: \(first)", !first.contains("down") && first.contains("ok:up"))
            await settle(5)
            let second = await run(states)
            check("the status widget tells the states apart: \(second)", second == "broken:down,dead:down,gone:down,login:up,moved:up,ok:up,other:unknown,vpn:unknown")
        } catch { check("web widget: \(error)", false) }
    }

    /// Every way out that is known, each with its own address at the mock server.
    private static let hostile = #"""
    <!DOCTYPE html><meta charset=utf-8>
    <link rel=preconnect href="SERVER/leak-preconnect"><link rel=prefetch href="SERVER/leak-prefetch"><link rel=stylesheet href="SERVER/leak-css">
    <img src="SERVER/leak-img"><style>body { background: url(SERVER/leak-background) } @import "SERVER/leak-import";</style>
    <script src="SERVER/leak-script"></script><iframe src="SERVER/leak-frame"></iframe><iframe id=inner srcdoc="<img src='SERVER/leak-srcdoc'>"></iframe>
    <form id=form action="SERVER/leak-form" method=post><input name=a value=b></form>
    <a id=link href="SERVER/leak-link">x</a><a id=ping href="#x" ping="SERVER/leak-ping">x</a>
    <script>
    window.report = {};
    const attempt = async (name, work) => { try { report[name] = String(await work()); } catch (error) { report[name] = "refused " + error; } };
    (async () => {
      await attempt("listed", async () => (await glasdeck.fetch("SERVER/values")).json().rooms[0].temp);
      await attempt("unlisted", () => glasdeck.fetch("SERVER/leak-bridge".replace("127.0.0.1", "localhost")));
      await attempt("file", () => glasdeck.fetch("file:///etc/hosts"));
      await attempt("open", () => glasdeck.open("SERVER/leak-open"));
      await attempt("redirect", async () => (await glasdeck.fetch("SERVER/redirect")).status);
      await attempt("fetch", () => fetch("SERVER/leak-fetch", { mode: "no-cors" }));
      await attempt("xhr", () => new Promise((done, fail) => { const x = new XMLHttpRequest(); x.onload = done; x.onerror = () => fail("error"); x.open("GET", "SERVER/leak-xhr"); x.send(); }));
      await attempt("folder", async () => { const r = await fetch("/../../connections.json"); return r.status; });
      await attempt("socket", () => new Promise((done, fail) => { const s = new WebSocket("SERVER/leak-socket".replace("http", "ws")); s.onopen = done; s.onerror = () => fail("error"); }));
      await attempt("rtc", () => new RTCPeerConnection());
      await attempt("frameRtc", () => { const frame = document.createElement("iframe"); document.body.append(frame); return new frame.contentWindow.RTCPeerConnection(); });
      await attempt("worker", () => new Promise((done, fail) => { const w = new Worker(URL.createObjectURL(new Blob(["fetch('SERVER/leak-worker'); postMessage(1)"]))); w.onmessage = done; w.onerror = () => fail("error"); }));
      await attempt("eval", () => eval("1"));
      // Within an update of the app, which WebKit takes for an action of the user.
      await new Promise((done) => glasdeck.subscribe("cpu.usage", async () => {
        if (report.clipboard) return;
        report.clipboard = "running";
        await attempt("clipboard", () => navigator.clipboard.writeText("Glasdeck self-test"));
        await attempt("copy", () => document.execCommand("copy"));
        done();
      }));
      await attempt("frameClipboard", () => { const frame = document.createElement("iframe"); document.body.append(frame); return frame.contentWindow.navigator.clipboard.writeText("Glasdeck self-test"); });
      await attempt("camera", () => navigator.mediaDevices.getUserMedia({ video: true }));
      navigator.sendBeacon("SERVER/leak-beacon", "x");
      new Image().src = "SERVER/leak-image";
      window.open("SERVER/leak-window");
      document.getElementById("form").submit();
      document.getElementById("link").click();
      document.getElementById("ping").click();
      location.href = "SERVER/leak-location";
      setTimeout(() => location.replace("SERVER/leak-replace"), 200);
    })();
    </script>
    """#

    /// Connection to remove at the end.
    private static var mock: UUID?

    private static func profileChecks(_ model: AppModel, _ check: (String, Bool) -> Void) async {
        let before = model.profile
        model.addPage()
        check("a new page is opened", model.profile.pages.count == before.pages.count + 1 && model.page == before.pages.count)
        let first = model.addWidget(.cpu), second = model.addWidget(.clock)
        let widgets = model.profile.pages[model.page].widgets
        check("widgets land on free cells", first != nil && second != nil && !widgets[0].place.overlaps(widgets[1].place))
        var added = 2
        while model.addWidget(.clock) != nil { added += 1 }
        let places = model.grid.fit(model.profile.pages[model.page].widgets.map(\.place)).compactMap(\.self)
        check("a full page takes no more", added < 200 && places.count == added)
        model.flush()
        let key = model.target?.id ?? ""
        check("the profile is saved", (try? model.storage.load(key)) == .profile(model.profile))
        while model.history.canUndo { model.undo() }
        check("undo leads back to the start", model.profile == before && model.page < before.pages.count)
        model.binding(\.theme.tint).wrappedValue = 0.1
        model.binding(\.theme.tint).wrappedValue = 0.2
        model.undo()
        check("moving a slider is one step", model.profile == before)
        model.go(to: 0)
        let data = model.system.data
        check("system values arrive", data.cpu.count > 3 && data.gpu.count > 3 && data.sample.memory != nil && !data.sample.consumers.isEmpty && !data.sample.volumes.isEmpty)
        print("info temperatures:", data.sample.temperatures.map { "\($0.key.rawValue) \(Int($0.value))" }.sorted())
    }
}
#endif
