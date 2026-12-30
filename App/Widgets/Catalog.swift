import GlasdeckKit
import SwiftUI

/// SwiftUI has a type of the same name; a declaration of the own module wins.
typealias Widget = GlasdeckKit.Widget

extension Widget.Kind {
    enum Category: CaseIterable { case system, daily, actions, connections, own }

    var name: String {
        switch self {
        case .cpu: "CPU"
        case .gpu: "GPU"
        case .memory: String(localized: "Memory")
        case .disk: String(localized: "Disk")
        case .network: String(localized: "Network")
        case .temperature: String(localized: "Temperature")
        case .processes: String(localized: "Processes")
        case .batteries: String(localized: "Batteries")
        case .clock: String(localized: "Clock")
        case .weather: String(localized: "Weather")
        case .calendar: String(localized: "Calendar")
        case .reminders: String(localized: "Reminders")
        case .media: String(localized: "Music")
        case .note: String(localized: "Note")
        case .key: String(localized: "Key")
        case .homeAssistant: "Home Assistant"
        case .proxmox: "Proxmox"
        case .github: "GitHub"
        case .githubCalendar: String(localized: "GitHub Contributions")
        case .claude: "Claude API"
        case .claudeSessions: "Claude Sessions"
        case .claudeLimits: "Claude Limits"
        case .builder: String(localized: "Own Widget")
        case .web: String(localized: "Web Widget")
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .cpu: "Load per core"
        case .gpu: "Load with history"
        case .memory: "Usage and swap"
        case .disk: "Free space per volume"
        case .network: "Download and upload"
        case .temperature: "Sensors with warning limit"
        case .processes: "Top consumers"
        case .batteries: "Mac and Bluetooth devices"
        case .clock: "Time and date"
        case .weather: "Now, times of day, rain and air quality"
        case .calendar: "Next events"
        case .reminders: "Open tasks"
        case .media: "Cover, progress and controls"
        case .note: "Free text"
        case .key: "Action like on a Stream Deck"
        case .homeAssistant: "Values and switches"
        case .proxmox: "Nodes and guests"
        case .github: "Pull requests and issues"
        case .githubCalendar: "Calendar of the last 12 months"
        case .claude: "Usage and cost"
        case .claudeSessions: "Running Claude Code sessions"
        case .claudeLimits: "Usage of the subscription"
        case .builder: "Put together from any values"
        case .web: "Made with HTML and JavaScript"
        }
    }

    var symbol: String {
        switch self {
        case .cpu: "cpu"
        case .gpu: "square.stack.3d.up"
        case .memory: "memorychip"
        case .disk: "internaldrive"
        case .network: "arrow.up.arrow.down"
        case .temperature: "thermometer.medium"
        case .processes: "list.bullet"
        case .batteries: "battery.75percent"
        case .clock: "clock"
        case .weather: "cloud.sun"
        case .calendar: "calendar"
        case .reminders: "checklist"
        case .media: "music.note"
        case .note: "note.text"
        case .key: "square.grid.2x2"
        case .homeAssistant: "house"
        case .proxmox: "server.rack"
        case .github: "arrow.triangle.pull"
        case .githubCalendar: "square.grid.4x3.fill"
        case .claude: "sparkle"
        case .claudeSessions: "terminal"
        case .claudeLimits: "gauge.with.needle"
        case .builder: "rectangle.3.group"
        case .web: "chevron.left.forwardslash.chevron.right"
        }
    }

    var category: Category {
        switch self {
        case .cpu, .gpu, .memory, .disk, .network, .temperature, .processes, .batteries: .system
        case .clock, .weather, .calendar, .reminders, .media, .note: .daily
        case .key: .actions
        case .homeAssistant, .proxmox, .github, .githubCalendar, .claude, .claudeSessions, .claudeLimits: .connections
        case .builder, .web: .own
        }
    }

    /// In units, see `CellGrid.unit`.
    var size: (w: Int, h: Int) {
        switch self {
        case .cpu, .gpu, .memory, .processes: (4, 5)
        case .disk, .network: (3, 5)
        case .temperature: (3, 3)
        case .clock, .note: (4, 2)
        case .batteries, .weather, .reminders, .homeAssistant, .proxmox, .github, .claude, .claudeSessions, .claudeLimits, .builder, .web: (4, 3)
        case .calendar, .githubCalendar: (5, 3)
        case .media: (5, 2)
        case .key: (2, 2)
        }
    }

    /// In units.
    var minimum: (w: Int, h: Int) {
        switch self {
        case .cpu, .gpu, .memory, .disk, .network, .temperature, .clock, .weather, .note, .claudeLimits, .builder: (2, 1)
        case .processes, .calendar, .reminders, .media, .homeAssistant, .proxmox, .github, .githubCalendar, .claude, .claudeSessions: (3, 2)
        case .batteries: (2, 2)
        case .key, .web: (1, 1)
        }
    }

    var hasLooks: Bool { category == .system && self != .batteries || self == .clock || self == .weather || self == .media || self == .claudeLimits }

    var topics: SystemTopics {
        switch self {
        case .cpu: .cpu
        case .gpu: .gpu
        case .memory: .memory
        case .disk: .disk
        case .network: .network
        case .temperature: .temperature
        case .processes: .processes
        case .batteries: .batteries
        default: []
        }
    }
}

extension Widget.Kind.Category {
    var name: LocalizedStringKey {
        switch self {
        case .system: "System"
        case .daily: "Everyday"
        case .actions: "Actions"
        case .connections: "Connections"
        case .own: "Own"
        }
    }
}

extension Widget {
    var displayTitle: String { title.isEmpty ? kind.name : title }
}

extension Navigation.Gauge {
    var name: String {
        switch self {
        case .cpu: "CPU"
        case .memory: String(localized: "Memory")
        case .temperature: String(localized: "Temperature")
        case .network: String(localized: "Network")
        case .clock: String(localized: "Clock")
        }
    }

    var topics: SystemTopics {
        switch self {
        case .cpu: .cpu
        case .memory: .memory
        case .temperature: .temperature
        case .network: .network
        case .clock: []
        }
    }
}

extension Profile {
    /// Shown until the user changes something.
    static var initial: Profile {
        func row(_ look: Widget.Look, _ kinds: [(Widget.Kind, Int, UInt32?)]) -> [Widget] {
            var x = 0
            return kinds.map { kind, w, color in
                defer { x += w }
                return Widget(kind, Placement(x: x, y: 0, w: w, h: 5), look: look, accent: color.map(HexColor.init))
            }
        }
        var seconds = Widget.Options()
        seconds.showsSeconds = true
        var profile = Profile(pages: [
            Page(name: "System", widgets: row(.family, [(.cpu, 4, nil), (.gpu, 4, nil), (.memory, 4, nil), (.disk, 3, nil), (.network, 3, nil)])),
            Page(name: "Orbit", background: Background(motif: .sunset), widgets: row(.orbit, [(.cpu, 4, 0xC9F27B), (.gpu, 4, 0xB9ADFF), (.memory, 4, 0xFF9EC0), (.disk, 3, 0xFFC861), (.network, 3, 0x5FE0D0)])),
            Page(name: "Console", background: Background(motif: .graphite), widgets: row(.console, [(.cpu, 4, nil), (.gpu, 4, nil), (.memory, 4, nil), (.processes, 3, nil), (.network, 3, nil)])),
            Page(name: String(localized: "Desk"), background: Background(motif: .coast), widgets: [
                Widget(.clock, Placement(x: 0, y: 0, w: 4, h: 2)),
                Widget(.weather, Placement(x: 0, y: 2, w: 4, h: 3)),
                Widget(.clock, Placement(x: 4, y: 0, w: 5, h: 5), look: .orbit, options: seconds),
                Widget(.processes, Placement(x: 9, y: 0, w: 5, h: 3), look: .orbit),
                Widget(.temperature, Placement(x: 9, y: 3, w: 5, h: 2), look: .console),
                Widget(.temperature, Placement(x: 14, y: 0, w: 4, h: 4), look: .orbit),
                Widget(.disk, Placement(x: 14, y: 4, w: 4, h: 1)),
            ]),
        ])
        // Laid out on cells of 20 mm; `migrateGrid` fits them to the display.
        profile.cellMM = 20
        return profile
    }
}
