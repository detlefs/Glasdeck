import GlasdeckKit
import SwiftUI

/// A widget on its surface. The size comes from the grid, not from the content.
struct WidgetView: View {
    let widget: Widget
    let metrics: Metrics
    let theme: Theme
    let model: AppModel

    var body: some View {
        let style = Style(theme, accent: widget.accent, tint: widget.tint)
        let unit = metrics.unit
        let metrics = Metrics(w: metrics.w, h: metrics.h, height: metrics.height, unit: unit, title: widget.showsTitle)
        content
            .font(.system(size: metrics.text).monospacedDigit())
            .lineLimit(1)
            .padding(unit * 0.17)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .surface(style, in: .rect(cornerRadius: unit * style.radius))
            .foregroundStyle(style.ink)
            .environment(\.style, style)
            .environment(\.metrics, metrics)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: widget.displayTitle))
    }

    @ViewBuilder private var content: some View {
        let title = widget.displayTitle
        switch widget.kind {
        case .clock: ClockView(widget: widget)
        case .note: NoteWidget(widget: widget)
        case .weather: WeatherWidget(widget: widget, title: title, feed: model.weather)
        case .cpu, .gpu, .memory, .disk, .network, .temperature, .processes: SystemWidget(widget: widget, title: title, feed: model.system)
        case .batteries: BatteriesWidget(widget: widget, title: title, batteries: model.system.data.sample.batteries)
        case .calendar: CalendarWidget(widget: widget, title: title, feed: model.calendar)
        case .reminders: RemindersWidget(widget: widget, title: title, feed: model.calendar)
        case .media: MediaWidget(widget: widget, title: title, feed: model.media)
        case .key: KeyWidget(widget: widget, model: model)
        case .claudeSessions: ClaudeSessionsWidget(title: title, feed: model.claude)
        case .claudeLimits: ClaudeLimitsWidget(widget: widget, title: title, feed: model.claude)
        case .builder: BuilderWidget(widget: widget, title: title, feed: model.values)
        case .web: WebWidgetView(widget: widget, title: title, model: model)
        case .homeAssistant, .proxmox, .github, .githubCalendar, .claude: ConnectionWidget(widget: widget, title: title, store: model.connections, actions: model.actions)
        }
    }
}

/// Passes on every n-th measurement only, for widgets with a slower rate.
private struct SystemWidget: View {
    let widget: Widget
    let title: String
    let feed: SystemFeed
    @State private var held: SystemData?

    var body: some View {
        let data = widget.rate == 1 ? feed.data : held ?? feed.data
        Group {
            switch widget.kind {
            case .cpu: CPUWidget(widget: widget, title: title, feed: data)
            case .gpu: GPUWidget(widget: widget, title: title, feed: data)
            case .memory: MemoryWidget(widget: widget, title: title, feed: data)
            case .disk: DiskWidget(widget: widget, title: title, feed: data)
            case .network: NetworkWidget(widget: widget, title: title, feed: data)
            case .temperature: TemperatureWidget(widget: widget, title: title, feed: data)
            default: ProcessesWidget(widget: widget, title: title, feed: data)
            }
        }
        .onChange(of: feed.data.tick, initial: true) { _, tick in
            if widget.rate > 1, held == nil || tick % widget.rate == 0 { held = feed.data }
        }
    }
}

private struct NoteWidget: View {
    let widget: Widget
    @Environment(\.metrics) private var m

    var body: some View {
        VStack(alignment: .leading, spacing: m.gap) {
            if m.h > 1, !widget.title.isEmpty { Header(title: widget.title, symbol: widget.kind.symbol) }
            Text(verbatim: widget.options.text)
                .font(.system(size: m.text * 1.2))
                .lineLimit(nil)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
