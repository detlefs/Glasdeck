import GlasdeckKit
import SwiftUI

/// Title, cover and controls of the player. What does not fit is left out, the controls of the title last.
struct MediaWidget: View {
    let widget: Widget, title: String, feed: MediaFeed
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    private var state: MediaFeed.State { feed.state }
    private var isWide: Bool { Double(m.w) >= Double(m.h) * 1.3 || m.w > 5 }

    var body: some View {
        Group {
            switch widget.look {
            case .family: family
            case .orbit: orbit
            case .console: console
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if widget.options.showsBackdrop, let cover = feed.cover {
                // Reaches to the edge of the widget, which has this padding around its content.
                Color.clear.overlay { Image(nsImage: cover).resizable().scaledToFill().blur(radius: m.unit * 0.2) }
                    .overlay(style.surface.opacity(0.55))
                    .clipShape(.rect(cornerRadius: m.unit * style.radius))
                    .padding(-m.unit * 0.17)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    // MARK: - Looks

    /// What is left out when space is short, in this order.
    private enum Detail: Int, CaseIterable {
        case all, noModes, noVolume, noTimes, least

        static func < (a: Detail, b: Detail) -> Bool { a.rawValue < b.rawValue }
    }

    @ViewBuilder private var family: some View {
        if isWide {
            HStack(spacing: m.unit * 0.2) {
                if m.w > 3 { cover.frame(maxWidth: m.unit * Double(m.w) * 0.45) }
                fitting(column)
            }
        } else {
            fitting { detail in
                if detail < .noTimes { stacked { cover.frame(minHeight: m.unit * 0.9, idealHeight: m.unit * 0.9, maxHeight: .infinity) } below: { controls(detail) } }
            } last: {
                fitting(column)
            }
        }
    }

    @ViewBuilder private var orbit: some View {
        let dial = MediaDial(feed: feed)
        if isWide {
            HStack(spacing: m.unit * 0.2) {
                dial.frame(maxWidth: m.unit * Double(m.w) * 0.55)
                fitting { detail in
                    VStack(alignment: .leading, spacing: m.gap) {
                        texts
                        Spacer(minLength: 0)
                        if detail < .least { MediaProgress(state: state, showsBar: false) }
                        transport
                        if detail == .all { modes }
                    }
                }
            }
        } else {
            fitting { detail in
                if detail < .noVolume {
                    stacked { dial.frame(minHeight: m.unit * 1.2, idealHeight: m.unit * 1.2, maxHeight: .infinity) } below: { transport; if detail == .all { modes } }
                }
            } last: {
                fitting(column)
            }
        }
    }

    private var console: some View {
        fitting { detail in
            VStack(alignment: .leading, spacing: m.gap) {
                if m.title, detail < .least { status }
                HStack(spacing: m.unit * 0.15) {
                    if detail < .noTimes, m.w > 3 { cover.frame(maxHeight: m.unit * (m.h > 4 ? 1.8 : 0.9)) }
                    texts
                }
                Spacer(minLength: 0)
                controls(detail)
            }
        }
        .fontDesign(.monospaced)
    }

    private var status: some View {
        HStack(spacing: m.text * 0.6) {
            let color = state.isPlaying ? style.ok : style.muted
            Text(verbatim: title).font(.system(size: m.text * 1.15, weight: .bold)).layoutPriority(1)
            Line().stroke(style.line, style: StrokeStyle(lineWidth: 2, dash: [2, 4])).frame(height: 2)
            Circle().fill(color).frame(width: m.text * 0.6)
            Text(state.isPlaying ? "playing" : "paused").foregroundStyle(color).fixedSize()
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func column(_ detail: Detail) -> some View {
        VStack(alignment: .leading, spacing: m.gap) {
            texts
            Spacer(minLength: 0)
            controls(detail)
        }
    }

    private func stacked(@ViewBuilder picture: () -> some View, @ViewBuilder below: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: m.gap) {
            picture().frame(maxWidth: .infinity).layoutPriority(1)
            texts
            below()
        }
    }

    private func fitting(@ViewBuilder _ content: @escaping (Detail) -> some View) -> some View {
        ViewThatFits(in: .vertical) { ForEach(Detail.allCases, id: \.self) { content($0) } }
    }

    private func fitting(@ViewBuilder _ content: @escaping (Detail) -> some View, @ViewBuilder last: () -> some View) -> some View {
        ViewThatFits(in: .vertical) {
            ForEach(Detail.allCases, id: \.self) { content($0) }
            last()
        }
    }

    // MARK: - Parts

    private var texts: some View {
        VStack(alignment: .leading, spacing: m.unit * 0.03) {
            Text(verbatim: state.title.isEmpty ? title : state.title).font(.system(size: m.text * 1.5, weight: .bold))
            if state.title.isEmpty {
                Text("Nothing is playing").foregroundStyle(style.muted)
            } else if m.h > 2 || !feed.isRefused && !feed.needsPermission {
                Text(verbatim: state.artist).foregroundStyle(style.muted)
                let more = [state.album, state.channel ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
                if m.h > 2, !more.isEmpty { Text(verbatim: more).font(.system(size: m.text * 0.9)).foregroundStyle(style.muted) }
            }
            if feed.isRefused {
                Text("Allow the control in System Settings › Privacy › Automation.").foregroundStyle(style.muted).lineLimit(2)
            } else if feed.needsPermission {
                Button { Task { await feed.requestPermission() } } label: { Text("Allow cover").fixedSize().padding(.horizontal, m.text).frame(minHeight: m.unit * (m.h > 2 ? 0.42 : 0.28)) }
                    .buttonStyle(TouchButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var cover: some View { MediaCover(feed: feed).clipShape(.rect(cornerRadius: feed.cover == nil ? 0 : m.unit * style.radius * 0.55)) }

    @ViewBuilder private func controls(_ detail: Detail) -> some View {
        if detail < .least { MediaProgress(state: state, showsTimes: detail < .noTimes) }
        transport
        if detail == .all { modes }
        if detail < .noVolume { MediaVolumeBar(feed: feed) }
    }

    /// Narrow widgets keep the most useful buttons.
    private var transport: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: m.unit * 0.12) { previous; play; next }
            HStack(spacing: m.unit * 0.12) { play; next }
            play
        }
        .buttonStyle(TouchButtonStyle())
    }

    private var previous: some View { button("backward.fill", state.channel == nil ? "Previous title" : "Previous channel") { Task { await feed.send(.previous) } } }
    private var next: some View { button("forward.fill", state.channel == nil ? "Next title" : "Next channel") { Task { await feed.send(.next) } } }
    private var play: some View { button(state.isPlaying ? "pause.fill" : "play.fill", state.isPlaying ? "Pause" : "Play") { Task { await feed.send(.playPause) } }.probe("media play") }

    /// Only what the player offers.
    @ViewBuilder private var modes: some View {
        if state.isShuffled != nil || state.repeats != nil || state.isFavorite != nil {
            HStack(spacing: m.unit * 0.12) {
                if let isOn = state.isShuffled { button("shuffle", "Shuffle", isOn: isOn) { feed.toggleShuffle() }.probe("media shuffle") }
                if let repeats = state.repeats { button(repeats == .one ? "repeat.1" : "repeat", repeats == .one ? "Repeat one title" : "Repeat", isOn: repeats != .off) { feed.nextRepeat() } }
                if let isOn = state.isFavorite { button(isOn ? "star.fill" : "star", "Favorite", isOn: isOn) { feed.toggleFavorite() } }
            }
            .buttonStyle(TouchButtonStyle())
        }
    }

    /// - Parameter isOn: nil for commands, which have no state and are larger.
    private func button(_ symbol: String, _ label: LocalizedStringKey, isOn: Bool? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: m.unit * (isOn == nil ? 0.24 : 0.18)))
                .foregroundStyle(isOn == true ? AnyShapeStyle(style.accent) : AnyShapeStyle(.foreground))
                .frame(minWidth: m.unit * 0.45, maxWidth: .infinity, minHeight: m.unit * (isOn == nil ? 0.55 : 0.42))
        }
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn == true ? .isSelected : [])
    }
}

/// The cover as a square, or the icon of the player.
private struct MediaCover: View {
    let feed: MediaFeed

    var body: some View {
        Color.clear.aspectRatio(1, contentMode: .fit).overlay {
            if let cover = feed.cover {
                Image(nsImage: cover).resizable().scaledToFill()
            } else if let icon = feed.icon {
                Image(nsImage: icon).resizable().scaledToFit()
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

/// Times and a bar. Empty for radio stations and without the permission.
private struct MediaProgress: View {
    let state: MediaFeed.State
    var showsBar = true, showsTimes = true
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        if let duration = state.duration, state.position != nil {
            TimelineView(.periodic(from: state.measured, by: 1)) { context in
                let position = state.position(at: context.date) ?? 0
                VStack(spacing: m.text * 0.3) {
                    if showsBar { Cells(value: position / duration, count: m.w > 3 ? 32 : 20) }
                    if showsTimes { Foot(labels: [Self.text(position), "−" + Self.text(duration - position)]) }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Progress")
            .accessibilityValue(Text(verbatim: "\(Self.text(state.position(at: .now) ?? 0)) / \(Self.text(duration))"))
        }
    }

    private static func text(_ seconds: Double) -> String {
        // Duration stops the app when a player reports a length that does not fit.
        let seconds = seconds.isFinite ? min(max(seconds, 0), 359_999) : 0
        return Duration.seconds(seconds.rounded(.down)).formatted(.time(pattern: seconds < 3600 ? .minuteSecond : .hourMinuteSecond))
    }
}

/// Volume of the player as a bar. Only shown: a drag on the dashboard turns the page.
private struct MediaVolumeBar: View {
    let feed: MediaFeed
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style

    var body: some View {
        if let volume = feed.state.volume {
            HStack(spacing: m.text * 0.7) {
                Image(systemName: volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill").foregroundStyle(style.muted).frame(width: m.text * 1.6)
                Cells(value: volume, count: 20)
                Text(verbatim: volume.percent + " %").fontWeight(.semibold).frame(width: m.text * 3.2, alignment: .trailing)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Volume")
            .accessibilityValue(Text(verbatim: volume.percent + " %"))
        }
    }
}

/// Orbit look: the cover, around it the progress, and outside the volume.
private struct MediaDial: View {
    let feed: MediaFeed
    @Environment(\.style) private var style

    var body: some View {
        let state = feed.state
        MediaCover(feed: feed).clipShape(.circle).scaleEffect(0.66)
            .overlay {
                TimelineView(.periodic(from: state.measured, by: 1)) { context in
                    Orb { c in
                        if let duration = state.duration, let position = state.position(at: context.date) {
                            c.arc(radius: 72, width: 5, length: 1, color: style.track)
                            c.arc(radius: 72, width: 5, length: position / duration, color: style.ink, round: true)
                        }
                        if let volume = state.volume {
                            // Open at the bottom, where the symbol is.
                            c.arc(radius: 89, width: 13, from: 0.625, length: 0.75, color: style.track, round: true)
                            c.arc(radius: 89, width: 13, from: 0.625, length: 0.75 * volume, color: style.accent, round: true)
                            c.draw(Text(Image(systemName: volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")).font(.system(size: 12)).foregroundStyle(style.muted), at: CGPoint(x: 0, y: 89))
                        }
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Volume")
            .accessibilityValue(Text(verbatim: state.volume.map { $0.percent + " %" } ?? "–"))
            .probe("media dial")
    }
}
