import GlasdeckKit
import SwiftUI

/// A key like on a Stream Deck: picture in the middle, label below it.
struct KeyWidget: View {
    let widget: Widget
    let model: AppModel
    @Environment(\.metrics) private var m
    @Environment(\.style) private var style
    /// The second action has started; lifting the finger must not start the first one as well.
    @State private var held = false

    var body: some View {
        let key = widget.options.key, result = model.actions.results[widget.id]
        let hasLabel = !key.label.isEmpty && m.w > 1 && m.h > 1
        Button { if !held { model.actions.run(key.action, for: widget.id) } } label: {
            VStack(spacing: m.unit * 0.1) {
                KeyPicture(key: key)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(alignment: .topTrailing) { badge(result) }
                if case let .failed(message) = result, m.w > 1, m.h > 1 {
                    Text(verbatim: message).font(.system(size: m.text * 0.85)).lineLimit(3).multilineTextAlignment(.center).foregroundStyle(style.warning)
                } else if hasLabel {
                    Text(verbatim: key.label).font(.system(size: m.text * 1.15, weight: .semibold)).minimumScaleFactor(0.6)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(KeyStyle { held = false })
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.6, maximumDistance: 20).onEnded { _ in held = true; runHeld() },
            isEnabled: key.heldAction.kind != .none
        )
        .accessibilityActions {
            if key.heldAction.kind != .none { Button("Second action", action: runHeld) }
        }
        .accessibilityLabel(Text(verbatim: key.label.isEmpty ? widget.displayTitle : key.label))
    }

    private func runHeld() {
        model.actions.run(widget.options.key.heldAction, for: widget.id)
    }

    @ViewBuilder private func badge(_ result: ActionRunner.Result?) -> some View {
        let size = m.unit * 0.24
        switch result {
        case .running: ProgressView().controlSize(.small)
        case .done: Image(systemName: "checkmark.circle.fill").font(.system(size: size)).foregroundStyle(style.ok)
        case .failed: Image(systemName: "exclamationmark.triangle.fill").font(.system(size: size)).foregroundStyle(style.warning)
        case nil: EmptyView()
        }
    }
}

private struct KeyStyle: ButtonStyle {
    /// Comes after the action of the button. The press itself is reported only after a long press has been recognized.
    let onRelease: () -> Void

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.snappy(duration: 0.12), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in if !pressed { onRelease() } }
    }
}

/// Original icon of the app, a symbol or an own image, as large as the key allows.
struct KeyPicture: View {
    let key: Key
    @Environment(\.style) private var style

    var body: some View {
        if let image {
            Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
        } else {
            GeometryReader { geometry in
                Image(systemName: NSImage(systemSymbolName: key.symbol, accessibilityDescription: nil) == nil ? "questionmark.square.dashed" : key.symbol)
                    .resizable().scaledToFit().fontWeight(.medium)
                    .foregroundStyle(style.accent)
                    .frame(width: geometry.size.width * 0.8, height: geometry.size.height * 0.8)
                    .frame(width: geometry.size.width, height: geometry.size.height)
            }
        }
    }

    private var image: NSImage? {
        switch key.picture {
        case .image: return key.image.flatMap(NSImage.init(data:))
        case .symbol: return nil
        case .app:
            let path = switch key.action.kind {
            case .app: key.action.target
            case .shortcut: "/System/Applications/Shortcuts.app"
            case .media: "/System/Applications/Music.app"
            case .url: URL(string: key.action.target).flatMap { NSWorkspace.shared.urlForApplication(toOpen: $0)?.path } ?? ""
            default: ""
            }
            guard FileManager.default.fileExists(atPath: path) else { return nil }
            // Safari in the Applications folder is a link, whose icon has an arrow.
            let icon = NSWorkspace.shared.icon(forFile: URL(filePath: path).resolvingSymlinksInPath().path)
            icon.size = NSSize(width: 512, height: 512)
            return icon
        }
    }
}
