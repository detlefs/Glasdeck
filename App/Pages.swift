import GlasdeckKit

struct ClockWidget: Identifiable {
    enum Look { case family, orbit, console }

    let id: Int
    var place: Placement
    var look: Look
    var date = true
    var seconds = false
    /// Time as text next to the dial of the Orbit look.
    var digital = true
}

struct Page: Identifiable {
    enum Content {
        case widgets([ClockWidget])
        case touchTest
    }

    let id: Int
    var wallpaper: Wallpaper
    var content: Content

    /// Fixed pages until the settings can edit them (milestone 3).
    static let demo = [
        Page(id: 0, wallpaper: .wave, content: .widgets([
            ClockWidget(id: 0, place: Placement(x: 0, y: 0, w: 6, h: 5), look: .family),
            ClockWidget(id: 1, place: Placement(x: 6, y: 0, w: 6, h: 5), look: .orbit, seconds: true),
            ClockWidget(id: 2, place: Placement(x: 12, y: 0, w: 6, h: 5), look: .console, seconds: true),
        ])),
        Page(id: 1, wallpaper: .sunset, content: .widgets([
            ClockWidget(id: 0, place: Placement(x: 0, y: 0, w: 4, h: 2), look: .family),
            ClockWidget(id: 1, place: Placement(x: 0, y: 2, w: 4, h: 3), look: .family, seconds: true),
            ClockWidget(id: 2, place: Placement(x: 4, y: 0, w: 2, h: 2), look: .orbit, date: false, digital: false),
            ClockWidget(id: 3, place: Placement(x: 4, y: 2, w: 3, h: 3), look: .orbit, date: false, digital: false),
            ClockWidget(id: 4, place: Placement(x: 7, y: 0, w: 4, h: 5), look: .orbit),
            ClockWidget(id: 5, place: Placement(x: 11, y: 0, w: 4, h: 1), look: .family),
            ClockWidget(id: 6, place: Placement(x: 11, y: 1, w: 4, h: 2), look: .console),
            ClockWidget(id: 7, place: Placement(x: 11, y: 3, w: 4, h: 2), look: .console, date: false, seconds: true),
            ClockWidget(id: 8, place: Placement(x: 15, y: 0, w: 3, h: 2), look: .family, date: false),
            ClockWidget(id: 9, place: Placement(x: 15, y: 2, w: 2, h: 1), look: .family),
            ClockWidget(id: 10, place: Placement(x: 15, y: 3, w: 3, h: 2), look: .orbit),
        ])),
        Page(id: 2, wallpaper: .graphite, content: .touchTest),
    ]
}
