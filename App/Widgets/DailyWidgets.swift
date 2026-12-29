import EventKit
import GlasdeckKit
import SwiftUI

struct CalendarWidget: View {
    let widget: Widget, title: String, feed: CalendarFeed
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        if feed.access[.event] != .fullAccess {
            Unavailable(title: title, symbol: "calendar", message: "Allow access in the settings.")
        } else {
            TimelineView(.everyMinute) { context in
                let lists = widget.options.lists
                let events = feed.events.filter { $0.end > context.date && (lists.isEmpty || lists.contains($0.list)) }
                VStack(alignment: .leading, spacing: m.gap) {
                    Header(title: title, symbol: "calendar", trailing: context.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                    if events.isEmpty { Empty(text: "No events") } else {
                        ForEach(events.prefix(rowCount(m))) { event in row(event, now: context.date) }
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
    }

    private func row(_ event: CalendarFeed.Event, now: Date) -> some View {
        let isNow = !event.allDay && event.start <= now
        return Row(color: Color(hex: event.color.rgb), isActive: isNow, title: event.title, lead: lead(event), trailing: isNow ? String(localized: "now") : m.w > 3 && !event.allDay ? Duration.seconds(event.end.timeIntervalSince(event.start)).formatted(.units(allowed: [.days, .hours, .minutes], width: .abbreviated)) : "")
    }

    private func lead(_ event: CalendarFeed.Event) -> String {
        let calendar = Calendar.autoupdatingCurrent
        if calendar.isDateInToday(event.start) || event.start < .now { return event.allDay ? String(localized: "Today") : event.start.formatted(date: .omitted, time: .shortened) }
        return event.start.formatted(.dateTime.weekday(.abbreviated)) + (event.allDay ? "" : " " + event.start.formatted(date: .omitted, time: .shortened))
    }
}

/// Rows of a list that fit: each takes 0.33 units with a gap of 0.09 between them, the edges 0.34, the title line 0.29.
func rowCount(_ m: Metrics) -> Int { max(Int((m.height + 0.09 - (m.title ? 0.63 : 0.34)) / 0.42), 1) }

private struct Row: View {
    let color: Color, isActive: Bool, title: String, lead: String, trailing: String
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        HStack(spacing: m.text * 0.7) {
            Capsule().fill(color).frame(width: 5)
            Text(verbatim: lead).fontWeight(.semibold).frame(width: m.text * 5.2, alignment: .leading).minimumScaleFactor(0.7)
            Text(verbatim: title)
            Spacer(minLength: 0)
            Text(verbatim: trailing).font(.system(size: m.text * 0.88)).opacity(0.75)
        }
        .foregroundStyle(isActive ? style.heroInk : style.ink)
        .padding(.horizontal, m.text * 0.5).padding(.vertical, m.text * 0.3)
        .frame(height: m.unit * 0.33)
        .background(isActive ? style.hero : style.track.opacity(0.6), in: .rect(cornerRadius: m.unit * style.radius * 0.4))
    }
}

struct Empty: View {
    let text: LocalizedStringKey
    @Environment(\.style) private var style

    var body: some View { Text(text).foregroundStyle(style.muted).frame(maxWidth: .infinity, maxHeight: .infinity) }
}

struct RemindersWidget: View {
    let widget: Widget, title: String, feed: CalendarFeed
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        if feed.access[.reminder] != .fullAccess {
            Unavailable(title: title, symbol: "checklist", message: "Allow access in the settings.")
        } else {
            let lists = widget.options.lists, tasks = feed.tasks.filter { lists.isEmpty || lists.contains($0.list) }
            VStack(alignment: .leading, spacing: m.gap) {
                Header(title: title, symbol: "checklist", trailing: tasks.count.formatted())
                if tasks.isEmpty { Empty(text: "Nothing to do") } else {
                    ForEach(tasks.prefix(rowCount(m))) { task in
                        HStack(spacing: m.text * 0.7) {
                            Button { withAnimation { feed.complete(task) } } label: {
                                Circle().strokeBorder(Color(hex: task.color.rgb), lineWidth: 2.5).frame(width: m.unit * 0.24, height: m.unit * 0.24)
                                    .frame(width: m.unit * 0.45, height: m.unit * 0.33).contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Complete \(task.title)")
                            Text(verbatim: task.title)
                            Spacer(minLength: 0)
                            if let due = task.due {
                                Text(due, format: .dateTime.day().month(.abbreviated)).font(.system(size: m.text * 0.88)).foregroundStyle(due < .now ? style.warning : style.muted)
                            }
                        }
                        .frame(height: m.unit * 0.33)
                    }
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }
}

struct MediaWidget: View {
    let title: String, feed: MediaFeed
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        HStack(spacing: m.unit * 0.2) {
            if m.w > 3, let icon = feed.icon {
                Image(nsImage: icon).resizable().scaledToFit().frame(maxWidth: m.unit * 1.5)
            }
            VStack(alignment: .leading, spacing: m.unit * 0.05) {
                Text(verbatim: feed.title.isEmpty ? title : feed.title).font(.system(size: m.text * 1.5, weight: .bold))
                Text(verbatim: feed.isRefused ? String(localized: "Allow the control in System Settings › Privacy › Automation.") : feed.title.isEmpty ? String(localized: "Nothing is playing") : feed.artist)
                    .foregroundStyle(style.muted).lineLimit(feed.isRefused ? 2 : 1)
                Spacer(minLength: 0)
                HStack(spacing: m.unit * 0.12) {
                    button("backward.fill", "Previous title", .previous)
                    button(feed.isPlaying ? "pause.fill" : "play.fill", feed.isPlaying ? "Pause" : "Play", .playPause)
                    button("forward.fill", "Next title", .next)
                }
                .buttonStyle(TouchButtonStyle())
            }
        }
    }

    private func button(_ symbol: String, _ label: LocalizedStringKey, _ command: MediaFeed.Command) -> some View {
        Button { Task { await feed.send(command) } } label: {
            Image(systemName: symbol).font(.system(size: m.unit * 0.24)).frame(maxWidth: .infinity, minHeight: m.unit * 0.55)
        }
        .accessibilityLabel(label)
    }
}

extension GitHubEntry {
    var name: String {
        switch self {
        case .reviews: String(localized: "Reviews for me")
        case .pulls: String(localized: "My pull requests")
        case .failing: String(localized: "My PRs: checks failed")
        case .changes: String(localized: "My PRs: changes requested")
        case .approved: String(localized: "My PRs: approved")
        case .others: String(localized: "PRs from others")
        case .issues: String(localized: "Issues for me")
        case .ownIssues: String(localized: "Issues in my repositories")
        }
    }
}

extension Reading {
    /// Name for the user.
    func name(in kind: Connection.Kind) -> String {
        switch (kind, id) {
        case (.github, _): GitHubEntry(rawValue: id)?.name ?? label
        case (.claude, "today"): String(localized: "Today")
        case (.claude, "month"): String(localized: "This month")
        default: label
        }
    }
}

/// Values of Home Assistant, Proxmox, GitHub or Claude.
struct ConnectionWidget: View {
    let widget: Widget, title: String, store: ConnectionStore, actions: ActionRunner
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style
    /// Entity of the last tap; its line shows how it went.
    @State private var tapped: String?

    var body: some View {
        let symbol = widget.kind.symbol
        if let connection = store[widget.options.connection], connection.kind == widget.kind.connection {
            if !connection.isOn {
                Unavailable(title: title, symbol: symbol, message: "The connection is switched off.")
            } else {
                switch store.states[connection.id] ?? .loading {
                case .loading: Unavailable(title: title, symbol: symbol, message: "Loading …")
                case let .failed(error): Unavailable(title: title, symbol: symbol, message: "\(error.map { describe($0) } ?? String(localized: "No connection. Trying again."))")
                case let .ready(readings) where widget.kind == .githubCalendar: calendar(readings.first { $0.id == Contribution.reading }, symbol: symbol)
                case let .ready(readings): content(shown(readings), connection: connection, symbol: symbol)
                }
            }
        } else {
            Unavailable(title: title, symbol: symbol, message: "Choose a connection in the settings.")
        }
    }

    /// Home Assistant and GitHub deliver what all widgets of the connection need; this one shows its own choice.
    private func shown(_ readings: [Reading]) -> [Reading] {
        switch widget.kind {
        case .homeAssistant: widget.options.entities.compactMap { id in readings.first { $0.id == id } }
        // An entry that was just chosen has no value yet.
        case .github: GitHubEntry.chosen(widget.options.entities).map { entry in readings.first { $0.id == entry.rawValue } ?? Reading(id: entry.rawValue, label: entry.rawValue, value: "…") }
        default: readings
        }
    }

    @ViewBuilder private func calendar(_ reading: Reading?, symbol: String) -> some View {
        if let reading, let link = reading.link {
            Button { open(link) } label: { ContributionsWidget(title: title, symbol: symbol, reading: reading) }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the page in the browser")
        } else {
            Unavailable(title: title, symbol: symbol, message: reading == nil ? "Loading …" : "GitHub sends no calendar for this token.")
        }
    }

    @ViewBuilder private func content(_ readings: [Reading], connection: Connection, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: m.gap) {
            Header(title: title, symbol: symbol)
            if readings.isEmpty {
                Empty(text: widget.kind == .homeAssistant ? "Choose entities in the settings." : "No values")
            } else {
                ForEach(readings.prefix(rowCount(m))) { reading in
                    if let isOn = reading.isOn {
                        Button { call("homeassistant.toggle", reading, connection) } label: {
                            row(reading, value: outcome(reading) ?? (isOn ? String(localized: "On") : String(localized: "Off")), isOn: isOn)
                        }
                        .buttonStyle(.plain)
                    } else if widget.kind == .homeAssistant, ConnectionClient.isStartable(reading.id), reading.value != "unavailable", !reading.isMissing, reading.value != "?" {
                        // Scenes and buttons report the time of the last start as their state.
                        let isRunning = reading.id.hasPrefix("script.") && reading.value == "on"
                        Button { call(ConnectionClient.services(for: reading.id)[0], reading, connection) } label: {
                            row(reading, value: outcome(reading) ?? (isRunning ? String(localized: "Running") : String(localized: "Start")), isOn: isRunning)
                        }
                        .buttonStyle(.plain)
                    } else if let link = reading.link {
                        Button { open(link) } label: { row(reading, value: reading.value, isOn: false) }
                            .buttonStyle(.plain)
                            .accessibilityHint("Opens the page in the browser")
                    } else {
                        row(reading, value: value(reading), isOn: false)
                    }
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func row(_ reading: Reading, value: String, isOn: Bool) -> some View {
        HStack(spacing: m.text * 0.7) {
            Text(verbatim: label(reading)).truncationMode(.middle)
            if let share = reading.share, m.w > 3 { Cells(value: share, count: 16) } else { Spacer(minLength: 0) }
            Text(verbatim: value).fontWeight(.bold).fixedSize()
        }
        .foregroundStyle(isOn ? style.heroInk : style.ink)
        .padding(.horizontal, m.text * 0.6)
        .frame(height: m.unit * 0.33)
        .background(isOn ? style.hero : style.track.opacity(0.6), in: .rect(cornerRadius: m.unit * style.radius * 0.4))
        .contentShape(.rect)
    }

    private func value(_ reading: Reading) -> String {
        switch (widget.kind, reading.value) {
        case (.homeAssistant, "unavailable"): String(localized: "Not available")
        case (.homeAssistant, "unknown"): String(localized: "Unknown")
        default: reading.value
        }
    }

    private func label(_ reading: Reading) -> String {
        widget.options.names[reading.id].flatMap { $0.isEmpty ? nil : $0 } ?? widget.kind.connection.map { reading.name(in: $0) } ?? reading.label
    }

    private func open(_ link: URL) {
        var action = Action()
        action.kind = .url
        action.target = link.absoluteString
        actions.run(action, for: widget.id)
    }

    /// Only for a failure, and for what has no state that would change.
    private func outcome(_ reading: Reading) -> String? {
        guard tapped == reading.id else { return nil }
        return switch actions.results[widget.id] {
        case .failed: String(localized: "Failed")
        case .done where reading.isOn == nil: String(localized: "Started")
        default: nil
        }
    }

    private func call(_ service: String, _ reading: Reading, _ connection: Connection) {
        tapped = reading.id
        var action = Action()
        action.kind = .homeAssistant
        action.connection = connection.id
        action.method = service
        action.target = reading.id
        actions.run(action, for: widget.id)
    }
}
