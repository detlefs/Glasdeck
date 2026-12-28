import GlasdeckKit
import SwiftUI

struct DashboardView: View {
    let model: AppModel
    @State private var drag = 0.0

    var body: some View {
        if let display = model.target {
            let size = display.frame.size, grid = model.grid, profile = model.profile
            ZStack(alignment: .bottom) {
                if model.showsTouchTest {
                    TouchTestView(touch: model.touch, unit: grid.unit) { model.showsTouchTest = false }
                        .frame(width: size.width, height: size.height)
                        .background { BackgroundView(background: Background(motif: .graphite)) }
                } else {
                    HStack(spacing: 0) {
                        ForEach(Array(profile.pages.enumerated()), id: \.element.id) { index, page in
                            PageView(page: page, grid: grid, model: model)
                                .frame(width: size.width, height: size.height)
                                .clipped()
                                .accessibilityHidden(index != model.page)
                                .environment(\.isNearby, abs(index - model.page) <= 1)
                        }
                    }
                    .offset(x: -Double(model.page) * size.width + drag)
                    .frame(width: size.width, alignment: .leading)
                    .contentShape(.rect)
                    .highPriorityGesture(swipe(width: size.width))

                    NavigationBar(model: model, grid: grid)
                }
                // ponytail: darkens the picture, not the backlight; that needs DDC, which macOS offers no public way to.
                TimelineView(.everyMinute) { context in
                    let dark = model.showsNight || profile.night.isDark(at: context.date)
                    Color.black.opacity(dark ? profile.night.strength : 0).animation(.easeInOut(duration: 1), value: dark)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .frame(width: size.width, height: size.height)
            .clipped()
            .dashboardStyle(profile.theme)
        }
    }

    private func swipe(width: Double) -> some Gesture {
        DragGesture(minimumDistance: 20, coordinateSpace: .global)
            .onChanged { value in
                guard value.location.x > -1000 else { return } // finger lost, see TouchController
                let atEdge = (model.page == 0 && value.translation.width > 0) || (model.page == model.profile.pages.count - 1 && value.translation.width < 0)
                drag = value.translation.width * (atEdge ? 0.25 : 1)
            }
            .onEnded { value in
                let moved = value.location.x > -1000 ? value.predictedEndTranslation.width : 0
                withAnimation(.snappy(duration: 0.35)) {
                    if abs(moved) > width / 5 { model.go(to: model.page + (moved < 0 ? 1 : -1)) }
                    drag = 0
                }
            }
    }
}

extension View {
    func dashboardStyle(_ theme: Theme) -> some View {
        let style = Style(theme)
        return foregroundStyle(style.ink)
            .environment(\.style, style)
            .environment(\.colorScheme, style.dark ? .dark : .light)
    }
}

/// Background and widgets of a page, in the size of the display. Used by the dashboard and by the
/// preview in the settings.
struct PageView: View {
    let page: Page
    let grid: CellGrid
    let model: AppModel

    var body: some View {
        ZStack(alignment: .topLeading) {
            BackgroundView(background: page.background)
            GlassEffectContainer(spacing: 0) {
                ZStack(alignment: .topLeading) {
                    Color.clear
                    ForEach(Array(zip(page.widgets, grid.fit(page.widgets.map(\.place)))), id: \.0.id) { widget, place in
                        if let place {
                            let frame = grid.card(place)
                            WidgetView(widget: widget, metrics: grid.metrics(place), theme: model.profile.theme, model: model)
                                .frame(width: frame.width, height: frame.height)
                                .offset(x: frame.minX, y: frame.minY)
                        }
                    }
                }
            }
        }
    }
}

extension CellGrid {
    /// Visible part of a widget: its cells without the gap to the neighbors.
    func card(_ place: Placement) -> CGRect {
        frame(x: place.x, y: place.y, w: place.w, h: place.h).insetBy(dx: unit * 0.05, dy: unit * 0.05)
    }

    func metrics(_ place: Placement, title: Bool = true) -> Metrics {
        let units = units(place)
        return Metrics(w: units.w, h: units.h, height: card(place).height / unit, unit: unit, title: title)
    }

    /// Smallest size of a widget in cells.
    func minimum(_ kind: Widget.Kind) -> (w: Int, h: Int) { cells(w: kind.minimum.w, h: kind.minimum.h) }
}

/// Gauges at the sides, page dots in the middle. Holding the dots opens the settings.
struct NavigationBar: View {
    let model: AppModel
    let grid: CellGrid
    @Environment(\.style) private var style
    @State private var pressing = false

    private var height: Double { grid.navHeight * 0.9 }

    var body: some View {
        ZStack {
            dots
            HStack {
                gauges(.left)
                Spacer(minLength: 0)
                gauges(.right)
            }
            .padding(.horizontal, grid.unit * 0.12)
        }
        .frame(height: grid.navHeight)
    }

    private var dots: some View {
        HStack(spacing: 0) {
            ForEach(Array(model.profile.pages.enumerated()), id: \.element.id) { index, page in
                let active = index == model.page
                Capsule()
                    .fill(style.ink.opacity(active ? 1 : 0.55))
                    .frame(width: height * (active ? 0.62 : 0.22), height: height * 0.22)
                    .frame(width: height * 1.4, height: height)
                    .contentShape(.rect)
                    .onTapGesture { withAnimation(.snappy(duration: 0.35)) { model.go(to: index) } }
                    .accessibilityElement()
                    .accessibilityLabel(Text(verbatim: page.name))
                    .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { model.go(to: index) }
                    .probe("dot\(index)")
            }
        }
        .padding(.horizontal, height * 0.2)
        .surface(style, in: .capsule, interactive: true)
        .scaleEffect(pressing ? 1.08 : 1)
        .animation(.snappy, value: pressing)
        .contentShape(.capsule)
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.6, maximumDistance: 20)
                .onChanged { _ in pressing = true }
                .onEnded { _ in pressing = false; model.openSettings() }
        )
        .simultaneousGesture(DragGesture(minimumDistance: 0).onEnded { _ in pressing = false })
        .accessibilityAction(named: "Open settings") { model.openSettings() }
    }

    @ViewBuilder private func gauges(_ side: Navigation.Side) -> some View {
        let items = model.profile.navigation.items.filter { $0.side == side }
        if !items.isEmpty {
            HStack(spacing: height * 0.45) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in gauge(item.gauge) }
            }
            .font(.system(size: height * 0.48, weight: .semibold).monospacedDigit())
            .padding(.horizontal, height * 0.42)
            .frame(height: height)
            .surface(style, in: .capsule)
        }
    }

    @ViewBuilder private func gauge(_ gauge: Navigation.Gauge) -> some View {
        let sample = model.system.data.sample
        switch gauge {
        case .cpu: reading("CPU", sample.cpu.map { $0.percent + " %" }, sample.cpu)
        case .memory: reading("RAM", sample.memory.map { ($0.used / max($0.total, 1)).percent + " %" }, sample.memory.map { $0.used / max($0.total, 1) })
        case .temperature: reading("Temp", sample.temperatures[.cpu].map { $0.text() + "°" }, sample.temperatures[.cpu].map { ($0 - 20) / 90 })
        case .network:
            let rate = amount(sample.traffic?.received ?? 0, perSecond: true)
            reading("↓", rate.value + " " + rate.unit, nil)
        case .clock:
            TimelineView(.everyMinute) { Text($0.date, format: .dateTime.hour().minute()) }
        }
    }

    private func reading(_ label: String, _ value: String?, _ share: Double?) -> some View {
        HStack(spacing: height * 0.18) {
            Text(verbatim: label).foregroundStyle(style.muted)
            Text(verbatim: value ?? "–")
            if let share {
                Capsule().fill(style.track).frame(width: height * 1.1, height: height * 0.13)
                    .overlay(alignment: .leading) { Capsule().fill(style.accent).frame(width: height * 1.1 * min(max(share, 0), 1)) }
            }
        }
    }
}
