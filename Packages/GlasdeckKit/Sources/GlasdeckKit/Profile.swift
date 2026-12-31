import Foundation

// The stored format of a dashboard. Rules for changes, because updates must never change an
// existing configuration:
// - New fields are optional in the file. Their default keeps the previous behavior.
// - New enum cases (for example widget kinds) need a new `Profile.currentVersion`, so that an
//   older app recognizes the file as newer and leaves it alone.
// - Every released version keeps a sample file in the tests.

public struct Profile: Codable, Equatable, Sendable {
    public static let format = "glasdeck.profile"
    /// Versions 1 and 2 belonged to the HTML prototype and are not read.
    public static let currentVersion = 8

    /// Wanted size of a grid cell in pixels.
    public var cell = CellGrid.defaultCell
    /// Only set in profiles from before version 4, until `migrateGrid` has converted them.
    public var cellMM: Double?
    public var navigation = Navigation()
    public var theme = Theme()
    public var night = Night()
    public var pages: [Page] = []

    public init(pages: [Page]) { self.pages = pages }
}

public struct Navigation: Codable, Equatable, Sendable {
    public enum Size: String, Codable, Sendable, CaseIterable { case small, large }
    public enum Side: String, Codable, Sendable, CaseIterable { case left, right }
    public enum Gauge: String, Codable, Sendable, CaseIterable, Identifiable {
        case cpu, memory, temperature, network, clock
        public var id: Self { self }
    }

    public struct Item: Codable, Equatable, Sendable {
        public var gauge: Gauge
        public var side: Side

        public init(gauge: Gauge, side: Side) {
            self.gauge = gauge
            self.side = side
        }
    }

    public var size = Size.small
    /// Seconds until the next page is shown automatically; 0 turns it off.
    public var rotation = 0
    public var items = [Item(gauge: .cpu, side: .left), Item(gauge: .memory, side: .left), Item(gauge: .clock, side: .right)]
}

/// Darkens the dashboard every day between two times.
public struct Night: Codable, Equatable, Sendable {
    public static let strengthRange = 0.1...0.9

    public var isOn = false
    /// Minutes since midnight. The end can be on the next day.
    public var start = 22 * 60
    public var end = 7 * 60
    public var strength = 0.6

    public init() {}

    /// - Parameter minute: minutes since midnight.
    public func isDark(at minute: Int) -> Bool {
        guard isOn else { return false }
        return start <= end ? minute >= start && minute < end : minute >= start || minute < end
    }

    public func isDark(at date: Date, calendar: Calendar = .autoupdatingCurrent) -> Bool {
        let time = calendar.dateComponents([.hour, .minute], from: date)
        return isDark(at: (time.hour ?? 0) * 60 + (time.minute ?? 0))
    }
}

public struct Theme: Codable, Equatable, Sendable {
    public static let format = "glasdeck.theme"
    public enum Mode: String, Codable, Sendable, CaseIterable { case dark, light }
    public enum Glass: String, Codable, Sendable, CaseIterable { case clear, regular, off }

    public var name = "Clear"
    public var mode = Mode.dark
    public var accent = HexColor(0xFF9350)
    public var glass = Glass.clear
    /// Strength of the surface color, 0...1. Without glass it is the opacity of the surface.
    public var tint = 0.34
    /// Corner radius as a share of a cell, 0...0.5.
    public var radius = 0.25

    public init() {}

    public static let presets: [Theme] = {
        var tinted = Theme(), light = Theme(), flat = Theme()
        tinted.name = "Tinted"; tinted.glass = .regular; tinted.tint = 0.6
        light.name = "Light"; light.mode = .light; light.accent = HexColor(0xD9480F); light.tint = 0.52
        flat.name = "No glass"; flat.glass = .off; flat.tint = 1; flat.radius = 0.2
        return [Theme(), tinted, light, flat]
    }()
}

/// `#RRGGBB`
public struct HexColor: Codable, Equatable, Hashable, Sendable {
    public var rgb: UInt32

    public init(_ rgb: UInt32) { self.rgb = rgb & 0xFFFFFF }

    public init(from decoder: any Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard text.count == 7, text.first == "#", let value = UInt32(text.dropFirst(), radix: 16) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "expected #RRGGBB"))
        }
        self.init(value)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(String(format: "#%06X", rgb))
    }
}

public struct Page: Codable, Equatable, Sendable, Identifiable {
    public var id = UUID()
    public var name: String
    public var background = Background()
    public var widgets: [Widget] = []
    /// Bundle identifiers of the apps that bring up this page when they are in front.
    public var apps: [String] = []

    public init(name: String, background: Background = Background(), widgets: [Widget] = []) {
        self.name = name
        self.background = background
        self.widgets = widgets
    }
}

/// Chooses the page when another app comes to the front.
public struct AppPages: Sendable {
    /// Page opened for an app, and the one to go back to.
    private var opened: (page: UUID, before: UUID)?

    public init() {}

    /// Returns nil when the current page stays.
    public mutating func page(for app: String, in pages: [Page], current: UUID) -> UUID? {
        if pages.contains(where: { $0.id == current && $0.apps.contains(app) }) { return nil }
        // Someone who has turned the page in the meantime is not sent back.
        let before = opened?.page == current ? opened?.before : nil
        opened = nil
        guard let own = pages.first(where: { $0.apps.contains(app) }) else { return before }
        opened = (own.id, before ?? current)
        return own.id
    }
}

public struct Background: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable, CaseIterable { case motif, color, gradient, image }
    public enum Motif: String, Codable, Sendable, CaseIterable { case wave, sunset, coast, graphite, morning }

    public var kind = Kind.motif
    public var motif = Motif.wave
    public var top = HexColor(0x1B4F9C)
    public var bottom = HexColor(0x0A1638)
    public var image: Data?
    /// Darkens the background, 0...0.8.
    public var dim = 0.0

    public init(motif: Motif = .wave) { self.motif = motif }
}

public struct Widget: Codable, Equatable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable, CaseIterable, Identifiable {
        case cpu, gpu, memory, disk, network, temperature, processes, batteries
        case clock, weather, calendar, reminders, media, note, key
        case homeAssistant, proxmox, github, githubCalendar, claude, claudeSessions, claudeLimits
        case builder, web
        public var id: Self { self }
    }

    public enum Look: String, Codable, Sendable, CaseIterable { case family, orbit, console }

    public var id = UUID()
    public var kind: Kind
    public var place: Placement
    /// Empty: the name of the widget kind.
    public var title = ""
    public var showsTitle = true
    public var look = Look.family
    /// Seconds between two updates of the view.
    public var rate = 1
    /// nil: from the theme.
    public var accent: HexColor?
    public var tint: Double?
    public var options = Options()

    public init(_ kind: Kind, _ place: Placement, look: Look = .family, accent: HexColor? = nil, options: Options = Options()) {
        self.kind = kind
        self.place = place
        self.look = look
        self.accent = accent
        self.options = options
    }

    /// Settings of all widget kinds in one flat structure; each kind uses its own few.
    public struct Options: Codable, Equatable, Sendable {
        // Clock
        public var showsDate = true
        public var showsSeconds = false
        /// Time as text next to the dial of the Orbit look.
        public var showsDigital = true
        /// Disk: name of the volume; empty is the startup disk.
        public var volume = ""
        /// Temperature: warning threshold in °C.
        public var warning = 90.0
        /// Batteries: bars instead of numbers.
        public var showsBars = false
        /// Music: blurred cover behind the content.
        public var showsBackdrop = false
        /// Weather
        public var city: City?
        /// Own name of the place; empty shows `City.shortName`.
        public var cityName = ""
        /// Note
        public var text = ""
        /// Calendar and reminders: names of the lists to show; empty shows all.
        public var lists: [String] = []
        /// Widgets of third-party systems: the connection, and what to show from it.
        public var connection: UUID?
        public var entities: [String] = []
        /// GitHub: leaves out entries without hits.
        public var hidesZeros = false
        /// Own names by entity ID; without one, the name from Home Assistant is shown.
        public var names: [String: String] = [:]
        /// Key
        public var key = Key()
        /// Builder
        public var parts: [BuilderPart] = []
        /// Web widget: its ID, and the settings its manifest offers.
        public var webWidget = ""
        public var settings: [String: SettingValue] = [:]

        public init() {}
    }
}

public struct City: Codable, Equatable, Sendable, Hashable {
    /// Without region and country.
    public var shortName: String { String(name.prefix { $0 != "," }) }
    public var name: String
    public var latitude: Double
    public var longitude: Double

    public init(name: String, latitude: Double, longitude: Double) {
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
    }
}

public struct Key: Codable, Equatable, Sendable {
    public enum Picture: String, Codable, Sendable, CaseIterable { case app, symbol, image }

    public var label = ""
    public var picture = Picture.symbol
    /// Name of an SF Symbol.
    public var symbol = "star.fill"
    /// PNG, at most 256 pixels wide.
    public var image: Data?
    public var action = Action()
    /// Runs when the key is held.
    public var heldAction = Action()

    public init() {}
}

/// What a key does. `kind` decides which fields count.
public struct Action: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case none, url, app, shortcut, hotkey, shell, http, homeAssistant, media, page
    }

    public enum Media: String, Codable, Sendable, CaseIterable { case playPause, next, previous, volumeUp, volumeDown, mute }

    public var kind = Kind.none
    /// URL, path of the app, name of the shortcut, shell command, Home Assistant entity.
    public var target = ""
    public var hotkey: Hotkey?
    public var media = Media.playPause
    public var page: UUID?
    public var connection: UUID?
    /// HTTP method, or Home Assistant service such as `light.toggle`.
    public var method = ""
    /// Body of an HTTP request.
    public var body = ""

    public init() {}
}

public struct Hotkey: Codable, Equatable, Sendable {
    public var keyCode: UInt16
    /// `NSEvent.ModifierFlags`, device independent part.
    public var modifiers: UInt
    /// Text for the editor, for example "⌘⇧M".
    public var label: String

    public init(keyCode: UInt16, modifiers: UInt, label: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.label = label
    }
}

// MARK: - Reading files with missing fields

extension KeyedDecodingContainer {
    /// Missing fields keep the default; wrong ones are an error.
    func read<T: Decodable>(_ key: Key, into value: inout T) throws {
        if let found = try decodeIfPresent(T.self, forKey: key) { value = found }
    }
}

extension Profile {
    private enum CodingKeys: String, CodingKey { case format, version, cell, cellMM, navigation, theme, night, pages }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(pages: [])
        try c.read(.cell, into: &cell)
        if try c.decodeIfPresent(Int.self, forKey: .version) == 3 { cellMM = try c.decodeIfPresent(Double.self, forKey: .cellMM) ?? 20 }
        try c.read(.navigation, into: &navigation)
        try c.read(.theme, into: &theme)
        try c.read(.night, into: &night)
        try c.read(.pages, into: &pages)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(Self.format, forKey: .format)
        // Not converted yet: the placements still belong to the old grid.
        try c.encode(cellMM == nil ? Self.currentVersion : 3, forKey: .version)
        try c.encodeIfPresent(cellMM, forKey: .cellMM)
        try c.encode(cell, forKey: .cell)
        try c.encode(navigation, forKey: .navigation)
        try c.encode(theme, forKey: .theme)
        try c.encode(night, forKey: .night)
        try c.encode(pages, forKey: .pages)
    }
}

extension Navigation {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        try c.read(.size, into: &size)
        try c.read(.rotation, into: &rotation)
        try c.read(.items, into: &items)
    }
}

extension Theme {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        try c.read(.name, into: &name)
        try c.read(.mode, into: &mode)
        try c.read(.accent, into: &accent)
        try c.read(.glass, into: &glass)
        try c.read(.tint, into: &tint)
        try c.read(.radius, into: &radius)
    }
}

extension Night {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        try c.read(.isOn, into: &isOn)
        try c.read(.start, into: &start)
        try c.read(.end, into: &end)
        try c.read(.strength, into: &strength)
    }
}

extension Page {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(name: "")
        try c.read(.id, into: &id)
        try c.read(.name, into: &name)
        try c.read(.background, into: &background)
        try c.read(.widgets, into: &widgets)
        try c.read(.apps, into: &apps)
    }
}

extension Background {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        try c.read(.kind, into: &kind)
        try c.read(.motif, into: &motif)
        try c.read(.top, into: &top)
        try c.read(.bottom, into: &bottom)
        try c.read(.image, into: &image)
        try c.read(.dim, into: &dim)
    }
}

extension Widget {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(try c.decode(Kind.self, forKey: .kind), try c.decode(Placement.self, forKey: .place))
        try c.read(.id, into: &id)
        try c.read(.title, into: &title)
        try c.read(.showsTitle, into: &showsTitle)
        try c.read(.look, into: &look)
        try c.read(.rate, into: &rate)
        try c.read(.accent, into: &accent)
        try c.read(.tint, into: &tint)
        try c.read(.options, into: &options)
    }
}

extension Widget.Options {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        try c.read(.showsDate, into: &showsDate)
        try c.read(.showsSeconds, into: &showsSeconds)
        try c.read(.showsDigital, into: &showsDigital)
        try c.read(.volume, into: &volume)
        try c.read(.warning, into: &warning)
        try c.read(.showsBars, into: &showsBars)
        try c.read(.showsBackdrop, into: &showsBackdrop)
        try c.read(.hidesZeros, into: &hidesZeros)
        try c.read(.city, into: &city)
        try c.read(.cityName, into: &cityName)
        try c.read(.text, into: &text)
        try c.read(.lists, into: &lists)
        try c.read(.connection, into: &connection)
        try c.read(.entities, into: &entities)
        try c.read(.names, into: &names)
        try c.read(.key, into: &key)
        try c.read(.parts, into: &parts)
        try c.read(.webWidget, into: &webWidget)
        try c.read(.settings, into: &settings)
    }
}

extension Key {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        try c.read(.label, into: &label)
        try c.read(.picture, into: &picture)
        try c.read(.symbol, into: &symbol)
        try c.read(.image, into: &image)
        try c.read(.action, into: &action)
        try c.read(.heldAction, into: &heldAction)
    }
}

extension Action {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        try c.read(.kind, into: &kind)
        try c.read(.target, into: &target)
        try c.read(.hotkey, into: &hotkey)
        try c.read(.media, into: &media)
        try c.read(.page, into: &page)
        try c.read(.connection, into: &connection)
        try c.read(.method, into: &method)
        try c.read(.body, into: &body)
    }
}
