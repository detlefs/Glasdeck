import GlasdeckKit
import SwiftUI

struct DashboardView: View {
    let model: AppModel
    @State private var drag = 0.0

    var body: some View {
        if let display = model.target {
            let size = display.frame.size, grid = model.grid(of: display)
            ZStack(alignment: .bottom) {
                HStack(spacing: 0) {
                    ForEach(model.pages) { page in
                        PageView(page: page, grid: grid, model: model)
                            .frame(width: size.width, height: size.height)
                            .clipped()
                            .accessibilityHidden(page.id != model.page)
                    }
                }
                .offset(x: -Double(model.page) * size.width + drag)
                .frame(width: size.width, alignment: .leading)
                .contentShape(.rect)
                .highPriorityGesture(swipe(width: size.width))

                NavigationBar(model: model, grid: grid)
            }
            .frame(width: size.width, height: size.height)
            .clipped()
            .foregroundStyle(Theme.ink)
            .environment(\.colorScheme, .dark)
        }
    }

    private func swipe(width: Double) -> some Gesture {
        DragGesture(minimumDistance: 20, coordinateSpace: .global)
            .onChanged { value in
                guard value.location.x > -1000 else { return } // finger lost, see TouchController
                let atEdge = (model.page == 0 && value.translation.width > 0) || (model.page == model.pages.count - 1 && value.translation.width < 0)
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

private struct PageView: View {
    let page: Page
    let grid: CellGrid
    let model: AppModel

    var body: some View {
        ZStack(alignment: .topLeading) {
            WallpaperView(wallpaper: page.wallpaper)
            switch page.content {
            case let .widgets(widgets):
                GlassEffectContainer(spacing: 0) {
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(zip(widgets, grid.fit(widgets.map(\.place)))), id: \.0.id) { widget, place in
                            if let place { card(widget, place) }
                        }
                    }
                }
            case .touchTest:
                TouchTestView(touch: model.touch, unit: grid.unit)
                    .padding(.bottom, grid.navHeight)
            }
        }
    }

    private func card(_ widget: ClockWidget, _ place: Placement) -> some View {
        let frame = grid.frame(x: place.x, y: place.y, w: place.w, h: place.h).insetBy(dx: grid.unit * 0.05, dy: grid.unit * 0.05)
        return ClockView(widget: widget, w: place.w, h: place.h, unit: grid.unit)
            .padding(grid.unit * 0.17)
            .frame(width: frame.width, height: frame.height)
            .glassEffect(.clear.tint(Theme.glassTint), in: .rect(cornerRadius: grid.unit * 0.25))
            .offset(x: frame.minX, y: frame.minY)
    }
}

/// Page dots in the middle, clock on the right. Holding the dots opens the settings.
private struct NavigationBar: View {
    let model: AppModel
    let grid: CellGrid
    @State private var pressing = false

    var body: some View {
        let height = grid.navHeight * 0.8
        ZStack {
            HStack(spacing: 0) {
                ForEach(model.pages) { page in
                    let active = page.id == model.page
                    Capsule()
                        .fill(Theme.ink.opacity(active ? 1 : 0.55))
                        .frame(width: height * (active ? 0.62 : 0.22), height: height * 0.22)
                        .frame(width: height * 1.1, height: height)
                        .contentShape(.rect)
                        .onTapGesture { withAnimation(.snappy(duration: 0.35)) { model.go(to: page.id) } }
                        .accessibilityElement()
                        .accessibilityLabel("Page \(page.id + 1)")
                        .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { model.go(to: page.id) }
                        .probe("dot\(page.id)")
                }
            }
            .padding(.horizontal, height * 0.2)
            .glassEffect(.clear.tint(Theme.glassTint).interactive(), in: .capsule)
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

            TimelineView(.everyMinute) { context in
                Text(context.date, format: .dateTime.hour().minute())
                    .font(.system(size: height * 0.42, weight: .semibold).monospacedDigit())
                    .padding(.horizontal, height * 0.45)
                    .frame(height: height)
                    .glassEffect(.clear.tint(Theme.glassTint), in: .capsule)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, grid.unit * 0.12)
        }
        .frame(height: grid.navHeight)
    }
}
