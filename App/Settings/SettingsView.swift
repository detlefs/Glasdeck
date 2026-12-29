import GlasdeckKit
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    enum Section: Hashable, CaseIterable {
        case widgets, style, display, navigation, connections, profile
    }

    let model: AppModel
    @State private var selection: UUID?
    @State private var testing = false

    var body: some View {
        NavigationSplitView {
            Sidebar(model: model, section: Bindable(model).settingsSection, selection: $selection)
                .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 300)
        } detail: {
            VStack(spacing: 0) {
                if let notice = model.notice { NoticeBar(notice: notice) }
                switch model.settingsSection {
                case .display: DisplaySettings(model: model)
                case .connections: ConnectionSettings(model: model)
                case .profile: ProfileSettings(model: model)
                case .widgets, .style, .navigation: editor
                }
            }
            .toolbar { toolbar }
            .navigationTitle(Text(verbatim: model.profile.pages[model.page].name))
            // As a string, because SwiftUI shows the first subtitle of a window untranslated.
            .navigationSubtitle(Text(verbatim: String(localized: "Page \(model.page + 1) of \(model.profile.pages.count)")))
        }
    }

    private var editor: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                PreviewEditor(model: model, selection: $selection, testing: testing || model.settingsSection != .widgets)
                    .frame(height: previewHeight(geometry.size))
                    .padding([.horizontal, .top], 16)
                let grid = model.grid
                Text(testing ? "Test mode: the preview behaves like the display." : "Grid \(grid.columns) × \(grid.rows). Drag to move, use the handles to resize.")
                    .font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20).padding(.vertical, 6)
                    .opacity(model.settingsSection == .widgets ? 1 : 0)
                switch model.settingsSection {
                case .style: StyleSettings(model: model)
                case .navigation: NavigationSettings(model: model)
                default:
                    HStack(spacing: 0) {
                        Group {
                            if let selection, model.profile.pages[model.page].widgets.contains(where: { $0.id == selection }) {
                                WidgetInspector(model: model, id: selection, selection: $selection).id(selection)
                            } else {
                                PageInspector(model: model).id(model.profile.pages[model.page].id)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        Divider()
                        Library(model: model, selection: $selection).frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    /// As large as the display's shape allows, but the controls keep at least half of the window.
    private func previewHeight(_ size: CGSize) -> Double {
        let canvas = model.canvas.size
        return min((size.width - 32) * canvas.height / canvas.width, size.height * 0.5)
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button("Previous page", systemImage: "chevron.left") { model.go(to: model.page - 1) }
                .disabled(model.page == 0)
            Button("Next page", systemImage: "chevron.right") { model.go(to: model.page + 1) }
                .disabled(model.page == model.profile.pages.count - 1)
        }
        ToolbarItemGroup {
            Button("Undo", systemImage: "arrow.uturn.backward") { model.undo() }
                .keyboardShortcut("z").disabled(!model.history.canUndo)
            Button("Redo", systemImage: "arrow.uturn.forward") { model.redo() }
                .keyboardShortcut("z", modifiers: [.command, .shift]).disabled(!model.history.canRedo)
        }
        ToolbarSpacer(.fixed)
        ToolbarItem { Toggle("Test", systemImage: "hand.tap", isOn: $testing).help("Use the preview like the display") }
        ToolbarSpacer(.fixed)
        ToolbarItemGroup {
            Button("Customize page", systemImage: "slider.horizontal.3") { model.settingsSection = .widgets; selection = nil }
            Button("Add page", systemImage: "plus") {
                model.settingsSection = .widgets
                model.addPage()
            }
        }
    }
}

private struct NoticeBar: View {
    let notice: AppModel.Notice

    var body: some View {
        Label {
            switch notice {
            case .newerProfile: Text("The profile was written by a newer version of Glasdeck. Changes made here are not saved, and the file stays as it is.")
            case let .damagedProfile(url): Text("The profile could not be read. It was kept as \(url.lastPathComponent), and Glasdeck started with the default. Backups are under Profile.")
            case let .notSaved(reason): Text("The profile could not be read or saved: \(reason)")
            }
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.orange.opacity(0.15))
    }
}

private struct Sidebar: View {
    let model: AppModel
    @Binding var section: SettingsView.Section
    @Binding var selection: UUID?

    private enum Item: Hashable { case section(SettingsView.Section), page(UUID) }

    var body: some View {
        List(selection: Binding<Item?>(get: { .section(section) }, set: select)) {
            Section {
                Label("Widgets", systemImage: "square.grid.2x2").tag(Item.section(.widgets))
                Label("Style and color", systemImage: "drop").tag(Item.section(.style))
                Label("Display", systemImage: "display").tag(Item.section(.display))
                Label("Navigation bar", systemImage: "ellipsis.rectangle").tag(Item.section(.navigation))
                Label("Connections", systemImage: "powerplug").tag(Item.section(.connections))
                Label("Profile", systemImage: "square.and.arrow.up").tag(Item.section(.profile))
            }
            Section("Pages") {
                ForEach(Array(model.profile.pages.enumerated()), id: \.element.id) { index, page in
                    Label {
                        Text(verbatim: page.name).fontWeight(index == model.page ? .semibold : .regular)
                    } icon: {
                        BackgroundView(background: page.background)
                            .frame(width: 44, height: 18)
                            .clipShape(.rect(cornerRadius: 4))
                            .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(index == model.page ? Color.accentColor : .secondary.opacity(0.4), lineWidth: index == model.page ? 2 : 1) }
                    }
                    .labelStyle(PageLabelStyle())
                    .probe("page-\(page.id)")
                    .tag(Item.page(page.id))
                    .contextMenu {
                        Button("Duplicate") { model.duplicatePage(index) }
                        Button("Delete", role: .destructive) { model.deletePage(index) }.disabled(model.profile.pages.count == 1)
                    }
                }
                .onMove { from, to in model.movePages(from, to) }
            }
        }
        .safeAreaInset(edge: .bottom) { status.padding(12) }
    }

    private func select(_ item: Item?) {
        switch item {
        case let .section(new): section = new
        case let .page(id):
            if ![.widgets, .style, .navigation].contains(section) { section = .widgets }
            guard let index = model.profile.pages.firstIndex(where: { $0.id == id }) else { return }
            // In one step: while the list also takes the focus, the preview sometimes missed the second of two.
            withAnimation(.snappy(duration: 0.35)) {
                selection = nil
                model.go(to: index)
            }
        case nil: break
        }
    }

    private var status: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle().fill(model.target == nil ? .orange : .green).frame(width: 8, height: 8)
            VStack(alignment: .leading) {
                Text(verbatim: model.target?.name ?? String(localized: "No display")).fontWeight(.medium)
                Text(model.target == nil ? "not connected" : "connected").font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .accessibilityElement(children: .combine)
    }
}

private struct PageLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) { configuration.icon; configuration.title }
    }
}

// MARK: - Pages

extension AppModel {
    func addPage() {
        edit { $0.pages.append(Page(name: String(localized: "Page \($0.pages.count + 1)"), background: $0.pages[page].background)) }
        go(to: profile.pages.count - 1)
    }

    func duplicatePage(_ index: Int) {
        edit { profile in
            var copy = profile.pages[index]
            copy.id = UUID()
            copy.apps = []
            copy.name = String(localized: "\(copy.name) copy")
            for i in copy.widgets.indices { copy.widgets[i].id = UUID() }
            profile.pages.insert(copy, at: index + 1)
        }
        go(to: index + 1)
    }

    func deletePage(_ index: Int) {
        guard profile.pages.count > 1 else { return }
        let current = profile.pages[page].id
        edit { $0.pages.remove(at: index) }
        go(to: profile.pages.firstIndex { $0.id == current } ?? min(index, profile.pages.count - 1))
    }

    func movePages(_ from: IndexSet, _ to: Int) {
        let current = profile.pages[page].id
        edit { $0.pages.move(fromOffsets: from, toOffset: to) }
        go(to: profile.pages.firstIndex { $0.id == current } ?? 0)
    }
}
