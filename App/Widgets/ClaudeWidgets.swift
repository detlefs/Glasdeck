import GlasdeckKit
import SwiftUI

struct ClaudeSessionsWidget: View {
    let title: String, feed: ClaudeFeed
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        let symbol = Widget.Kind.claudeSessions.symbol
        if let sessions = feed.sessions {
            let busy = sessions.count { $0.status == .busy }
            VStack(alignment: .leading, spacing: m.gap) {
                Header(title: title, symbol: symbol, trailing: sessions.isEmpty ? nil : String(localized: "\(busy) of \(sessions.count) working"))
                if sessions.isEmpty { Empty(text: "No sessions") } else {
                    ForEach(sessions.prefix(rowCount(m))) { row($0) }
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        } else {
            switch feed.problem {
            case nil: Unavailable(title: title, symbol: symbol, message: "Loading …")
            case .notInstalled: Unavailable(title: title, symbol: symbol, message: "Claude Code is not installed.")
            case .failed: Unavailable(title: title, symbol: symbol, message: "Claude Code does not list its sessions. It may need an update.")
            }
        }
    }

    private func row(_ session: ClaudeSession) -> some View {
        let (color, state): (Color, String) = switch session.status {
        case .waiting: (style.color(.warning, onHero: true), String(localized: "Waiting for you"))
        case .busy: (style.accent, String(localized: "Working"))
        case .idle: (style.muted, String(localized: "Idle"))
        }
        return HStack(spacing: m.text * 0.6) {
            Circle().fill(color).frame(width: m.text * 0.75)
            let name = Text(verbatim: session.name).fontWeight(.semibold).truncationMode(.middle)
            ViewThatFits(in: .horizontal) {
                if session.folder != session.name { HStack(spacing: m.text * 0.6) { name; Text(verbatim: session.folder).opacity(0.75) } }
                name
            }
            Spacer(minLength: 0)
            Text(verbatim: state).font(.system(size: m.text * 0.88)).opacity(session.status == .idle ? 0.6 : 1).fixedSize()
        }
        .foregroundStyle(session.status == .waiting ? style.heroInk : style.ink)
        .padding(.horizontal, m.text * 0.6)
        .frame(height: m.unit * 0.33)
        .background(session.status == .waiting ? style.hero : style.track.opacity(0.6), in: .rect(cornerRadius: m.unit * style.radius * 0.4))
    }
}

struct ClaudeLimitsWidget: View {
    let widget: Widget, title: String, feed: ClaudeFeed
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        if let limits = feed.limits {
            TimelineView(.everyMinute) { context in content(limits.current(at: context.date)) }
        } else {
            Unavailable(title: title, symbol: widget.kind.symbol, message: "No values yet. The settings of this widget show how to connect the status line of Claude Code.")
        }
    }

    private func content(_ limits: ClaudeLimits) -> some View {
        let short = limits.fiveHours, long = limits.sevenDays
        let hours = String(localized: "5 hours"), days = String(localized: "7 days")
        let value = short?.used.percent ?? "–", unit = short == nil ? "" : "%"
        let highest = max(short?.used ?? 0, long?.used ?? 0)
        // One value has room in low widgets: the limit that is reached first.
        let tight = (long?.used ?? 0) > (short?.used ?? 0) ? (days, long) : (hours, short)
        return LookView(widget: widget, title: title, symbol: widget.kind.symbol, strip: (tight.0, tight.1?.used.percent ?? "–", tight.1 == nil ? "" : "%", tight.1?.used ?? 0), status: (highest < 0.75 ? "ok" : percent(highest), color(highest) ?? style.ok)) {
            Hero(label: hours, value: value, unit: unit, notes: reset(short).map { [String(localized: "Reset"), $0] } ?? [], status: m.mid ? nil : color(highest, onHero: true))
            Cells(value: short?.used ?? 0, color: color(short?.used ?? 0))
            if m.mid {
                Caption(left: days + "  " + (long.map { percent($0.used) } ?? "–"), right: reset(long).map { String(localized: "Reset \($0)") } ?? "")
                Cells(value: long?.used ?? 0, color: color(long?.used ?? 0))
                Spacer(minLength: 0)
            }
        } chart: {
            Orb { c in
                for (radius, window) in [(84.0, short), (62.0, long)] {
                    c.arc(radius: radius, width: 15, length: 1, color: style.track)
                    c.arc(radius: radius, width: 15, length: window?.used ?? 0, color: color(window?.used ?? 0) ?? (radius > 70 ? style.accent : style.ink), round: true)
                }
                c.center(value, unit: unit, note: hours, size: 34, style: style)
            }
        } side: {
            Legend(items: [
                (color(short?.used ?? 0) ?? style.accent, hours, short.map { percent($0.used) } ?? "–"),
                (color(long?.used ?? 0) ?? style.ink, days, long.map { percent($0.used) } ?? "–"),
            ])
        } console: {
            ConsoleFigure(value: value, unit: unit + " " + hours.lowercased())
            if m.mid {
                Cells(value: short?.used ?? 0, color: color(short?.used ?? 0))
                KeyValues(items: [(String(localized: "Reset").lowercased(), reset(short) ?? "–"), (days.lowercased(), long.map { percent($0.used) } ?? "–")])
                Cells(value: long?.used ?? 0, color: color(long?.used ?? 0) ?? style.ink)
                KeyValues(items: [(String(localized: "Reset").lowercased(), reset(long) ?? "–")])
                Spacer(minLength: 0)
            } else {
                Meters(items: [
                    (String(localized: "5 h"), short?.used ?? 0, short.map { percent($0.used) } ?? "–", color(short?.used ?? 0)),
                    (String(localized: "7 d"), long?.used ?? 0, long.map { percent($0.used) } ?? "–", color(long?.used ?? 0) ?? style.ink),
                ], labelWidth: 2.2)
            }
        }
    }

    private func percent(_ share: Double) -> String { share.percent + " %" }

    /// nil: the usual color of the look.
    private func color(_ used: Double, onHero: Bool = false) -> Color? {
        used >= 0.9 ? style.color(.critical, onHero: onHero) : used >= 0.75 ? style.color(.warning, onHero: onHero) : onHero ? style.color(.normal, onHero: true) : nil
    }

    private func reset(_ window: ClaudeLimits.Window?) -> String? {
        guard let date = window?.resets else { return nil }
        let time = date.formatted(date: .omitted, time: .shortened)
        return Calendar.autoupdatingCurrent.isDateInToday(date) ? time : date.formatted(.dateTime.weekday(.abbreviated)) + " " + time
    }
}

/// Shows how the values get from Claude Code to the widget.
struct ClaudeLimitsSetup: View {
    let feed: ClaudeFeed
    @State private var entry: String?

    var body: some View {
        Group {
            if let entry {
                Text("Claude Code hands the limits of Pro, Max and Ultra plans only to its status line. Put this entry into ~/.claude/settings.json in place of the current one. Your status line stays as it is.").foregroundStyle(.secondary)
                Text(verbatim: entry).font(.caption.monospaced()).textSelection(.enabled)
                Button("Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(entry, forType: .string)
                }
            } else {
                Text(feed.limits == nil ? "The status line is connected. The values appear after the next answer of Claude Code." : "The status line is connected.").foregroundStyle(.secondary)
            }
        }
        .task {
            while !Task.isCancelled {
                entry = feed.statusLineEntry()
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }
}
