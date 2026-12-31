import GlasdeckKit
import SwiftUI
import UniformTypeIdentifiers

struct WidgetInspector: View {
    let model: AppModel
    let id: UUID
    @Binding var selection: UUID?

    var body: some View {
        if let widget = model.profile.pages[model.page].widgets.first(where: { $0.id == id }) {
            Form {
                Section {
                    TextField("Title", text: bind(\.title, ""), prompt: Text(verbatim: widget.kind.name))
                    // Keys have no title line, media only in the Console look.
                    if widget.kind != .key, widget.kind != .media || widget.look == .console {
                        // These show a title only if the user has entered one.
                        let needsText = widget.kind == .note || widget.kind == .web || widget.kind == .clock && widget.look != .console
                        Toggle("Show title", isOn: bind(\.showsTitle, true)).disabled(needsText && widget.title.isEmpty)
                    }
                    if widget.kind.hasLooks { LookPicker(model: model, widget: widget) }
                } header: {
                    Label { Text(verbatim: widget.kind.name) } icon: { Image(systemName: widget.kind.symbol) }.font(.headline)
                }
                options(widget)
                Section("Color") {
                    AccentPicker(color: bind(\.accent, nil))
                    let tint = widget.tint ?? model.profile.theme.tint
                    Slider(value: Binding(get: { tint }, set: { bind(\.tint, nil).wrappedValue = $0 }), in: 0...1) {
                        Text("Surface tint: \(tint.percent) %")
                    }
                    if widget.tint != nil { Button("Use tint of the theme") { bind(\.tint, nil).wrappedValue = nil } }
                }
                Section("Position and size") {
                    let least = model.grid.minimum(widget.kind)
                    Stepper("Column: \(widget.place.x + 1)", onIncrement: { nudge(widget) { $0.x += 1 } }, onDecrement: { nudge(widget) { $0.x -= 1 } })
                    Stepper("Row: \(widget.place.y + 1)", onIncrement: { nudge(widget) { $0.y += 1 } }, onDecrement: { nudge(widget) { $0.y -= 1 } })
                    Stepper("Width: \(widget.place.w)", onIncrement: { nudge(widget) { $0.w += 1 } }, onDecrement: { nudge(widget) { $0.w = max($0.w - 1, least.w) } })
                    Stepper("Height: \(widget.place.h)", onIncrement: { nudge(widget) { $0.h += 1 } }, onDecrement: { nudge(widget) { $0.h = max($0.h - 1, least.h) } })
                }
                Section {
                    if model.profile.pages.count > 1 {
                        Menu("Move to page") {
                            ForEach(Array(model.profile.pages.enumerated()), id: \.element.id) { index, page in
                                if index != model.page { Button { model.moveWidget(id, toPage: index) } label: { Text(verbatim: page.name) } }
                            }
                        }
                    }
                    Button("Delete widget", role: .destructive) {
                        model.deleteWidget(id)
                        selection = nil
                    }
                }
            }
            .formStyle(.grouped)
        }
    }

    private func bind<Value>(_ path: WritableKeyPath<Widget, Value>, _ fallback: Value) -> Binding<Value> { model.widget(id, path, default: fallback) }

    private func nudge(_ widget: Widget, _ change: (inout Placement) -> Void) {
        let grid = model.grid, widgets = model.profile.pages[model.page].widgets
        var places: [UUID: Placement] = [:]
        for (widget, place) in zip(widgets, grid.fit(widgets.map(\.place))) { places[widget.id] = place }
        guard var place = places[widget.id] else { return }
        change(&place)
        guard place == grid.clamp(place), !places.contains(where: { $0.key != widget.id && $0.value.overlaps(place) }) else { return }
        places[widget.id] = place
        model.place(places, key: "stepper \(widget.id)")
    }

    @ViewBuilder private func options(_ widget: Widget) -> some View {
        switch widget.kind {
        case .clock:
            Section("Options") {
                Toggle("Show date", isOn: bind(\.options.showsDate, true))
                Toggle("Show seconds", isOn: bind(\.options.showsSeconds, false))
                if widget.look == .orbit { Toggle("Show time as text", isOn: bind(\.options.showsDigital, true)) }
            }
        case .weather:
            Section("Options") { CityPicker(options: bind(\.options, Widget.Options())) }
        case .note:
            Section("Text") { TextEditor(text: bind(\.options.text, "")).font(.body).frame(minHeight: 90) }
        case .disk:
            Section("Options") {
                Picker("Volume", selection: bind(\.options.volume, "")) {
                    Text("Startup disk").tag("")
                    ForEach(model.system.data.sample.volumes) { Text(verbatim: $0.name).tag($0.name) }
                    let own = widget.options.volume
                    if !own.isEmpty, !model.system.data.sample.volumes.contains(where: { $0.name == own }) { Text("\(own) (not connected)").tag(own) }
                }
                rate
            }
        case .temperature:
            Section("Options") {
                Slider(value: bind(\.options.warning, 90), in: 40...110, step: 5) { Text("Warning at \(widget.options.warning.text()) °C") }
                rate
            }
        case .batteries:
            Section("Options") {
                Picker("Show level as", selection: bind(\.options.showsBars, false)) {
                    Text("Percent").tag(false)
                    Text("Bar").tag(true)
                }
                .pickerStyle(.segmented)
                Text("Shows the battery of the Mac and connected Bluetooth devices that report their level to macOS.").foregroundStyle(.secondary)
            }
        case .cpu, .gpu, .memory, .network, .processes:
            Section("Options") { rate }
        case .key: KeyInspector(model: model, id: id, key: bind(\.options.key, Key()))
        case .calendar:
            Section("Options") {
                AccessRow(title: "Calendar", type: .event, feed: model.calendar)
                ListPicker(all: model.calendar.lists[.event] ?? [], chosen: bind(\.options.lists, []))
            }
        case .reminders:
            Section("Options") {
                AccessRow(title: "Reminders", type: .reminder, feed: model.calendar)
                ListPicker(all: model.calendar.lists[.reminder] ?? [], chosen: bind(\.options.lists, []))
            }
        case .media:
            Section("Options") {
                Toggle("Cover as background", isOn: bind(\.options.showsBackdrop, false))
                Text("Shows what plays in Music, Spotify or Radio Paradise. Cover, progress and volume need the permission of macOS to control the player. Larger widgets show more controls.").foregroundStyle(.secondary)
            }
        case .claudeSessions:
            Section("Options") { Text("Shows the sessions of Claude Code on this Mac. No token is needed.").foregroundStyle(.secondary) }
        case .claudeLimits:
            Section("Options") { ClaudeLimitsSetup(feed: model.claude) }
        case .builder: PartsInspector(model: model, parts: bind(\.options.parts, []))
        case .web: WebWidgetInspector(model: model, id: bind(\.options.webWidget, ""), settings: bind(\.options.settings, [:]))
        case .homeAssistant, .proxmox, .github, .githubCalendar, .claude:
            Section("Options") {
                if let kind = widget.kind.connection { ConnectionPicker(store: model.connections, kind: kind, id: bind(\.options.connection, nil)) }
                if widget.kind == .homeAssistant { EntityPicker(store: model.connections, connection: widget.options.connection, chosen: bind(\.options.entities, []), names: bind(\.options.names, [:])) }
                if widget.kind == .githubCalendar { Text("Wider widgets show more weeks. GitHub leaves out private repositories unless private contributions are turned on in your GitHub profile.").foregroundStyle(.secondary) }
                if widget.kind == .github {
                    GitHubPicker(chosen: bind(\.options.entities, []), rows: rowCount(model.grid.metrics(widget.place, title: widget.showsTitle)))
                    Toggle("Hide entries with 0", isOn: bind(\.options.hidesZeros, false))
                }
            }
        }
    }

    private var rate: some View {
        Picker("Update", selection: bind(\.rate, 1)) {
            ForEach([1, 2, 5, 10, 30], id: \.self) { Text("every \($0) s").tag($0) }
        }
    }
}

/// Calendars or lists to show; none chosen means all.
private struct ListPicker: View {
    let all: [String]
    @Binding var chosen: [String]

    var body: some View {
        ForEach(Array(Set(all + chosen)).sorted(), id: \.self) { name in
            Toggle(isOn: Binding(get: { chosen.isEmpty || chosen.contains(name) }, set: { on in
                var new = Set(chosen.isEmpty ? all : chosen)
                if on { new.insert(name) } else { new.remove(name) }
                chosen = new == Set(all) ? [] : new.sorted()
            })) { Text(verbatim: name) }
                .disabled(chosen == [name])
        }
    }
}

/// Entries of the GitHub widget. The choice is stored as an empty list while it is the standard one.
private struct GitHubPicker: View {
    @Binding var chosen: [String]
    /// Lines that fit into the widget.
    let rows: Int

    var body: some View {
        let entries = GitHubEntry.chosen(chosen)
        ForEach(GitHubEntry.allCases) { entry in
            Toggle(isOn: Binding(get: { entries.contains(entry) }, set: { on in
                let new = GitHubEntry.allCases.filter { $0 == entry ? on : entries.contains($0) }
                chosen = new == GitHubEntry.standard ? [] : new.map(\.rawValue)
            })) { Text(verbatim: entry.name) }
                .disabled(entries == [entry])
        }
        if entries.count > rows { Text("Only the first \(rows) entries fit. Make the widget higher to see all.").foregroundStyle(.orange) }
    }
}

/// The three looks with the real widget and its current values.
private struct LookPicker: View {
    let model: AppModel
    let widget: Widget

    var body: some View {
        HStack(spacing: 10) {
            ForEach(Widget.Look.allCases, id: \.self) { look in
                let selected = widget.look == look
                Button { model.widget(widget.id, \.look, default: .family).wrappedValue = look } label: {
                    VStack(spacing: 6) {
                        sample(look)
                        Text(verbatim: look.rawValue.capitalized).fontWeight(selected ? .semibold : .regular).foregroundStyle(selected ? Color.accentColor : .primary)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: look.rawValue.capitalized))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private func sample(_ look: Widget.Look) -> some View {
        let grid = model.grid, size = grid.card(widget.place).size, scale = min(120 / size.width, 120 / size.height)
        var copy = widget
        copy.look = look
        // An overlay, because the text lines of the unscaled widget would otherwise stretch the row.
        return Color.clear.frame(height: 130).overlay {
            BackgroundView(background: model.profile.pages[model.page].background)
            WidgetView(widget: copy, metrics: grid.metrics(widget.place), theme: model.profile.theme, model: model)
                .frame(width: size.width, height: size.height)
                .dashboardStyle(model.profile.theme)
                .scaleEffect(scale)
                .frame(width: size.width * scale, height: size.height * scale)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .clipShape(.rect(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.accentColor, lineWidth: widget.look == look ? 3 : 0) }
    }
}

struct AccentPicker: View {
    /// nil is the color of the theme.
    @Binding var color: HexColor?
    var allowsStandard = true

    private static let palette: [(UInt32, LocalizedStringKey)] = [
        (0xFF9350, "Orange"), (0xFFC861, "Yellow"), (0xC9F27B, "Lime"), (0x5FE0D0, "Turquoise"),
        (0x7DBEFF, "Blue"), (0xB9ADFF, "Violet"), (0xFF9EC0, "Pink"), (0xFFFFFF, "White"),
    ]

    var body: some View {
        HStack(spacing: 8) {
            if allowsStandard {
                Button("Standard") { color = nil }.buttonStyle(.bordered).tint(color == nil ? .accentColor : nil)
            }
            ForEach(Self.palette, id: \.0) { value, name in
                Button { color = HexColor(value) } label: {
                    Circle().fill(Color(hex: value)).frame(width: 22, height: 22)
                        .overlay { Circle().strokeBorder(.primary.opacity(0.3)) }
                        .padding(3)
                        .overlay { Circle().strokeBorder(Color.accentColor, lineWidth: color == HexColor(value) ? 2 : 0) }
                }
                .buttonStyle(.plain).accessibilityLabel(name)
            }
            ColorWell(color: Binding(get: { color ?? HexColor(0xFF9350) }, set: { color = $0 }), label: "Own color").labelsHidden()
        }
    }
}

struct ColorWell: View {
    @Binding var color: HexColor
    let label: LocalizedStringKey

    var body: some View {
        ColorPicker(label, selection: Binding(get: { Color(hex: color.rgb) }, set: { color = HexColor($0) }), supportsOpacity: false)
    }
}

extension HexColor {
    init(_ color: Color) {
        let rgb = NSColor(color).usingColorSpace(.sRGB) ?? .orange
        func byte(_ value: CGFloat) -> UInt32 { UInt32((min(max(value, 0), 1) * 255).rounded()) }
        self.init(byte(rgb.redComponent) << 16 | byte(rgb.greenComponent) << 8 | byte(rgb.blueComponent))
    }
}

private struct CityPicker: View {
    @Binding var options: Widget.Options
    @State private var name = ""
    @State private var results: [City]?
    @State private var failed = false

    var body: some View {
        LabeledContent("Place") { Text(verbatim: options.city?.name ?? "–") }
        if let city = options.city { TextField("Shown name", text: $options.cityName, prompt: Text(verbatim: city.shortName)) }
        TextField("Search place", text: $name).onSubmit(search)
        if failed { Text("The search failed. Check the connection.").foregroundStyle(.orange) }
        if let results {
            if results.isEmpty { Text("Nothing found.").foregroundStyle(.secondary) }
            ForEach(results, id: \.self) { found in
                Button {
                    var new = options
                    (new.city, new.cityName) = (found, "")
                    options = new
                    self.results = nil
                    name = ""
                } label: { Text(verbatim: found.name) }
            }
        }
        // The license of the data asks for this line.
        Text("Weather data by [Open-Meteo.com](https://open-meteo.com/), air quality by [CAMS](https://atmosphere.copernicus.eu/). Only the approximate place is sent.").font(.callout).foregroundStyle(.secondary)
    }

    private func search() {
        let query = name.trimmingCharacters(in: .whitespaces)
        guard query.count > 1 else { return }
        Task {
            do {
                results = try await OpenMeteo().search(query, language: Locale.current.language.languageCode?.identifier ?? "en")
                failed = false
            } catch {
                results = nil
                failed = true
            }
        }
    }
}

struct PageInspector: View {
    let model: AppModel
    @State private var importsImage = false
    @State private var imageFailed = false
    @State private var importsApp = false

    var body: some View {
        let index = model.page, page = model.profile.pages[index]
        Form {
            Section {
                TextField("Name", text: bind(\.name))
                Picker("Look for all widgets", selection: Binding(get: { commonLook(page) }, set: setLooks)) {
                    if commonLook(page) == nil { Text("Mixed").tag(Widget.Look?.none) }
                    ForEach(Widget.Look.allCases, id: \.self) { Text(verbatim: $0.rawValue.capitalized).tag(Optional($0)) }
                }
            } header: {
                Text("Page").font(.headline)
            }
            Section("Apps") {
                ForEach(page.apps, id: \.self) { app in
                    let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app)
                    LabeledContent {
                        Button("Remove", systemImage: "minus.circle") { bind(\.apps).wrappedValue.removeAll { $0 == app } }
                            .labelStyle(.iconOnly).buttonStyle(.borderless)
                    } label: {
                        Label { Text(verbatim: url?.deletingPathExtension().lastPathComponent ?? app) } icon: {
                            if let url { Image(nsImage: NSWorkspace.shared.icon(forFile: url.resolvingSymlinksInPath().path)).resizable().frame(width: 20, height: 20) } else { Image(systemName: "app.dashed") }
                        }
                    }
                }
                Menu("Add app") {
                    ForEach(runningApps(without: page.apps), id: \.id) { app in Button { add(app.id) } label: { Text(verbatim: app.name) } }
                    Divider()
                    Button("Choose …") { importsApp = true }
                }
                .fileImporter(isPresented: $importsApp, allowedContentTypes: [.application]) { result in
                    if case let .success(url) = result, let app = Bundle(url: url)?.bundleIdentifier { add(app) }
                }
                .fileDialogDefaultDirectory(.applicationDirectory)
                Text("This page appears by itself while one of these apps is in front. Afterwards the previous page returns.").foregroundStyle(.secondary)
            }
            Section("Background") {
                Picker("Kind", selection: bind(\.background.kind)) {
                    Text("Motif").tag(Background.Kind.motif)
                    Text("Color").tag(Background.Kind.color)
                    Text("Gradient").tag(Background.Kind.gradient)
                    Text("Own image").tag(Background.Kind.image)
                }
                .pickerStyle(.segmented)
                switch page.background.kind {
                case .motif:
                    HStack(spacing: 8) {
                        ForEach(Background.Motif.allCases, id: \.self) { motif in
                            Button { bind(\.background.motif).wrappedValue = motif } label: {
                                BackgroundView(background: Background(motif: motif)).frame(height: 34).clipShape(.rect(cornerRadius: 6))
                                    .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor, lineWidth: page.background.motif == motif ? 3 : 0) }
                            }
                            .buttonStyle(.plain).accessibilityLabel(motif.name)
                        }
                    }
                case .color:
                    ColorWell(color: bind(\.background.top), label: "Color")
                case .gradient:
                    ColorWell(color: bind(\.background.top), label: "Top")
                    ColorWell(color: bind(\.background.bottom), label: "Bottom")
                case .image:
                    Button(page.background.image == nil ? "Choose image …" : "Choose another image …") { importsImage = true }
                    if imageFailed { Text("This file could not be read as an image.").foregroundStyle(.orange) }
                }
                Slider(value: bind(\.background.dim), in: 0...0.8) { Text("Dimming: \(page.background.dim.percent) %") }
                Button("Use this background for all pages") {
                    model.edit { profile in for i in profile.pages.indices { profile.pages[i].background = page.background } }
                }
            }
            Section {
                Button("Duplicate page") { model.duplicatePage(index) }
                Button("Delete page", role: .destructive) { model.deletePage(index) }.disabled(model.profile.pages.count == 1)
            }
        }
        .formStyle(.grouped)
        .fileImporter(isPresented: $importsImage, allowedContentTypes: [.image]) { result in
            guard case let .success(url) = result else { return }
            let pixels = Int(max(model.canvas.size.width, model.canvas.size.height))
            guard let data = ImageFile.scaled(url, to: pixels, as: .jpeg) else { imageFailed = true; return }
            imageFailed = false
            bind(\.background.image).wrappedValue = data
        }
    }

    private func runningApps(without chosen: [String]) -> [(id: String, name: String)] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app in app.bundleIdentifier.map { ($0, app.localizedName ?? $0) } }
            .filter { !chosen.contains($0.0) }
            .sorted { $0.1.localizedStandardCompare($1.1) == .orderedAscending }
    }

    /// An app belongs to one page only.
    private func add(_ app: String) {
        let index = model.page
        model.edit { profile in
            for i in profile.pages.indices { profile.pages[i].apps.removeAll { $0 == app } }
            profile.pages[index].apps.append(app)
        }
    }

    private func bind<Value>(_ path: WritableKeyPath<Page, Value>) -> Binding<Value> {
        let index = model.page
        return Binding { model.profile.pages[min(index, model.profile.pages.count - 1)][keyPath: path] } set: { value in
            model.edit("page \(index) \(path)") { $0.pages[index][keyPath: path] = value }
        }
    }

    private func commonLook(_ page: Page) -> Widget.Look? {
        let looks = Set(page.widgets.filter(\.kind.hasLooks).map(\.look))
        return looks.count == 1 ? looks.first : nil
    }

    private func setLooks(_ look: Widget.Look?) {
        guard let look else { return }
        model.edit { profile in
            for i in profile.pages[model.page].widgets.indices { profile.pages[model.page].widgets[i].look = look }
        }
    }
}

extension Background.Motif {
    var name: LocalizedStringKey {
        switch self {
        case .wave: "Wave"
        case .sunset: "Sunset"
        case .coast: "Coast"
        case .graphite: "Graphite"
        case .morning: "Morning"
        }
    }
}

enum ImageFile {
    /// Reads an image and scales it down, so that the profile stays small.
    static func scaled(_ url: URL, to pixels: Int, as type: UTType, limit: Int = 3_000_000) -> Data? {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let source = CGImageSourceCreateWithURL(url as CFURL, nil)
        var size = pixels
        while size >= 64 {
            let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: size] as CFDictionary
            let data = NSMutableData()
            guard let image = source.flatMap({ CGImageSourceCreateThumbnailAtIndex($0, 0, options) }) ?? drawn(url, to: size),
                  let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { return nil }
            CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
            guard CGImageDestinationFinalize(destination) else { return nil }
            if data.length <= limit { return data as Data }
            size = size * 3 / 4
        }
        return nil
    }

    /// Image I/O does not read SVG, AppKit does. Its longer side gets the full size, because it has no pixels of its own.
    private static func drawn(_ url: URL, to pixels: Int) -> CGImage? {
        guard let image = NSImage(contentsOf: url), image.isValid, image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = CGFloat(pixels) / max(image.size.width, image.size.height)
        let size = CGSize(width: max(1, (image.size.width * scale).rounded()), height: max(1, (image.size.height * scale).rounded()))
        guard let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        image.draw(in: CGRect(origin: .zero, size: size))
        return context.makeImage()
    }
}
