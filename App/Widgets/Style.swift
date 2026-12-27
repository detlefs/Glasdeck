import AppKit
import GlasdeckKit
import SwiftUI

/// Colors of the dashboard, derived from the theme and the overrides of a widget.
struct Style {
    let dark: Bool
    let accent: Color
    let glass: Theme.Glass
    let surface: Color
    let tint: Double
    let radius: Double

    init(_ theme: Theme, accent own: HexColor? = nil, tint ownTint: Double? = nil) {
        dark = theme.mode == .dark
        accent = Self.readable(own ?? theme.accent, dark: dark)
        glass = theme.glass
        surface = switch (theme.glass, dark) {
        case (.off, true): Color(hex: 0x1B1E26)
        case (.off, false): Color(hex: 0xF8F8FA)
        case (_, true): Color(hex: 0x0E1222)
        case (_, false): .white
        }
        tint = ownTint ?? theme.tint
        radius = theme.radius
    }

    var ink: Color { dark ? .white : Color(hex: 0x10131C) }
    var muted: Color { ink.opacity(dark ? 0.78 : 0.74) }
    var track: Color { ink.opacity(dark ? 0.17 : 0.13) }
    var line: Color { ink.opacity(dark ? 0.2 : 0.16) }
    var hero: Color { ink.opacity(dark ? 0.88 : 0.86) }
    var heroInk: Color { dark ? Color(hex: 0x12141B) : .white }
    var ok: Color { dark ? Color(hex: 0x8DF0A5) : Color(hex: 0x0B7A34) }
    var warning: Color { Color(hex: 0xFF5D52) }
    /// Traffic light of the memory pressure; the solid panel needs the colors of the other mode.
    func color(_ level: SystemSample.Memory.Pressure.Level, onHero: Bool = false) -> Color {
        let dark = dark != onHero
        return switch level {
        case .normal: Color(hex: dark ? 0x8DF0A5 : 0x0B7A34)
        case .warning: Color(hex: dark ? 0xFFD54A : 0x9A6A00)
        case .critical: Color(hex: dark ? 0xFF5D52 : 0xC4231A)
        }
    }
    /// Lighter accent for the second value of a chart.
    var soft: Color { accent.opacity(0.55) }

    /// Keeps the hue, but limits the brightness, so that the color stays readable.
    private static func readable(_ color: HexColor, dark: Bool) -> Color {
        guard let rgb = NSColor(Color(hex: color.rgb)).usingColorSpace(.sRGB) else { return Color(hex: color.rgb) }
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        rgb.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return dark ? Color(hue: h, saturation: min(s, 0.85), brightness: max(b, 0.75)) : Color(hue: h, saturation: s, brightness: min(b, 0.85))
    }
}

extension EnvironmentValues {
    @Entry var style = Style(Theme())
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

extension View {
    /// Liquid Glass, or an opaque surface in the style without glass.
    @ViewBuilder func surface(_ style: Style, in shape: some InsettableShape, interactive: Bool = false) -> some View {
        switch style.glass {
        case .off:
            background(style.surface.opacity(style.tint), in: shape).overlay(shape.strokeBorder(style.line, lineWidth: 1.5))
        case .clear, .regular:
            glassEffect((style.glass == .clear ? Glass.clear : .regular).tint(style.surface.opacity(style.tint)).interactive(interactive), in: shape)
        }
    }
}

/// Wallpapers are drawn, so the glass has real structure to refract.
struct Wallpaper {
    let sky: [UInt32]
    let waves: [UInt32]
    let sun: (x: Double, y: Double, color: UInt32)

    static let wave = Wallpaper(sky: [0x0A1F5C, 0x5CC3F2], waves: [0x8FE3FF, 0x2F86E0, 0x1B5CCC, 0x113F9E, 0x0A2770, 0x061748], sun: (1900, 150, 0xE9FBFF))
    static let sunset = Wallpaper(sky: [0x2A1050, 0xFF9A6B], waves: [0xFFC18A, 0xF0657A, 0xB83C86, 0x7A2A86, 0x481C6C, 0x240F46], sun: (620, 250, 0xFFF0D0))
    static let coast = Wallpaper(sky: [0x0F5A73, 0xFFE0AD], waves: [0xC9F0DF, 0x4FC3B8, 0x1F97A5, 0x127088, 0x0C4C68, 0x072F47], sun: (1500, 190, 0xFFFBE6))
    static let morning = Wallpaper(sky: [0xB9D8FF, 0xFFF1F3], waves: [0xFFFFFF, 0xFFD3DC, 0xF5B9D6, 0xCFB4EE, 0xA9B6F3, 0x8FB0EE], sun: (900, 210, 0xFFFFFF))
    static let graphite = Wallpaper(sky: [0x16181D, 0x5B626E], waves: [0x7D8592, 0x4E5561, 0x383E48, 0x282D35, 0x1A1E24, 0x0E1115], sun: (2100, 170, 0xC9D2DE))
}

extension Wallpaper {
    init(_ motif: Background.Motif) {
        self = switch motif {
        case .wave: .wave
        case .sunset: .sunset
        case .coast: .coast
        case .graphite: .graphite
        case .morning: .morning
        }
    }
}

struct BackgroundView: View {
    let background: Background

    var body: some View {
        Group {
            switch background.kind {
            case .motif: WallpaperView(wallpaper: Wallpaper(background.motif))
            case .color: Color(hex: background.top.rgb)
            case .gradient: LinearGradient(colors: [Color(hex: background.top.rgb), Color(hex: background.bottom.rgb)], startPoint: .top, endPoint: .bottom)
            case .image:
                if let image = background.image.flatMap(NSImage.init(data:)) {
                    Color.clear.overlay { Image(nsImage: image).resizable().scaledToFill() }.clipped()
                } else {
                    Color.black
                }
            }
        }
        .overlay(.black.opacity(background.dim))
    }
}

private struct WallpaperView: View {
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
    @Environment(\.style) private var style

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.semibold)
            .foregroundStyle(configuration.isPressed ? style.heroInk : style.ink)
            .background(configuration.isPressed ? style.hero : style.track, in: .capsule)
            .contentShape(.capsule)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}
