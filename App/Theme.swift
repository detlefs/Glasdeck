import SwiftUI

/// Fixed theme until themes can be edited (milestone 4).
enum Theme {
    static let accent = Color(hex: 0xFF9350)
    static let ink = Color.white
    static let muted = Color.white.opacity(0.78)
    static let track = Color.white.opacity(0.17)
    static let line = Color.white.opacity(0.2)
    static let hero = Color.white.opacity(0.88)
    static let heroInk = Color(hex: 0x12141B)
    static let ok = Color(hex: 0x8DF0A5)
    static let glassTint = Color(hex: 0x0E1222).opacity(0.34)
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// Wallpapers are drawn, so the glass has real structure to refract.
struct Wallpaper {
    let sky: [UInt32]
    let waves: [UInt32]
    let sun: (x: Double, y: Double, color: UInt32)

    static let wave = Wallpaper(sky: [0x0A1F5C, 0x5CC3F2], waves: [0x8FE3FF, 0x2F86E0, 0x1B5CCC, 0x113F9E, 0x0A2770, 0x061748], sun: (1900, 150, 0xE9FBFF))
    static let sunset = Wallpaper(sky: [0x2A1050, 0xFF9A6B], waves: [0xFFC18A, 0xF0657A, 0xB83C86, 0x7A2A86, 0x481C6C, 0x240F46], sun: (620, 250, 0xFFF0D0))
    static let graphite = Wallpaper(sky: [0x16181D, 0x5B626E], waves: [0x7D8592, 0x4E5561, 0x383E48, 0x282D35, 0x1A1E24, 0x0E1115], sun: (2100, 170, 0xC9D2DE))
}

struct WallpaperView: View {
    let wallpaper: Wallpaper

    var body: some View {
        Canvas(opaque: true) { context, size in
            // Drawn for 2560 × 720 and scaled to fill.
            let scale = max(size.width / 2560, size.height / 720)
            context.translateBy(x: (size.width - 2560 * scale) / 2, y: (size.height - 720 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            let sky = Gradient(stops: [.init(color: Color(hex: wallpaper.sky[0]), location: 0), .init(color: Color(hex: wallpaper.sky[1]), location: 0.6)])
            context.fill(Path(CGRect(x: 0, y: 0, width: 2560, height: 720)), with: .linearGradient(sky, startPoint: .zero, endPoint: CGPoint(x: 0, y: 720)))
            let sun = CGPoint(x: wallpaper.sun.x, y: wallpaper.sun.y), light = Color(hex: wallpaper.sun.color)
            func disc(_ r: Double) -> Path { Path(ellipseIn: CGRect(x: sun.x - r, y: sun.y - r, width: 2 * r, height: 2 * r)) }
            context.fill(disc(420), with: .radialGradient(Gradient(colors: [light.opacity(0.8), light.opacity(0)]), center: sun, startRadius: 0, endRadius: 420))
            context.fill(disc(86), with: .color(light))
            for (i, hex) in wallpaper.waves.enumerated() {
                let y = 210 + Double(i) * 92, a = 150 - Double(i) * 12, s = Double(i * 430 % 900 - 500)
                var top = Path()
                top.move(to: CGPoint(x: s - 700, y: y + a))
                top.addCurve(to: CGPoint(x: s + 800, y: y + a * 0.3), control1: CGPoint(x: s - 200, y: y - a), control2: CGPoint(x: s + 300, y: y - a * 1.3))
                top.addCurve(to: CGPoint(x: s + 2200, y: y - a * 0.2), control1: CGPoint(x: s + 1300, y: y + a * 1.9), control2: CGPoint(x: s + 1700, y: y + a * 1.5))
                top.addCurve(to: CGPoint(x: s + 3900, y: y + a * 0.6), control1: CGPoint(x: s + 2700, y: y - a * 1.9), control2: CGPoint(x: s + 3200, y: y - a))
                var body = top
                body.addLine(to: CGPoint(x: s + 3900, y: 800))
                body.addLine(to: CGPoint(x: s - 700, y: 800))
                let next = wallpaper.waves[min(i + 1, wallpaper.waves.count - 1)]
                context.fill(body, with: .linearGradient(Gradient(colors: [Color(hex: hex), Color(hex: next)]), startPoint: CGPoint(x: 0, y: y - a), endPoint: CGPoint(x: 600, y: 760)))
                context.stroke(top, with: .color(.white.opacity(0.5 - Double(i) * 0.06)), lineWidth: 3)
            }
        }
    }
}

/// The system's glass button looks disabled in the dashboard, because its window is never key.
struct TouchButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.semibold)
            .foregroundStyle(configuration.isPressed ? Theme.heroInk : Theme.ink)
            .background(configuration.isPressed ? Theme.hero : Theme.track, in: .capsule)
            .contentShape(.capsule)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}
