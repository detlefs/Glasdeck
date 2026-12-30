import GlasdeckKit
import SwiftUI

/// The current page as on the display, with handles to arrange the widgets.
/// Other sections show it too; there a click on a widget leads to its settings.
struct PreviewEditor: View {
    let model: AppModel
    @Binding var selection: UUID?
    /// Without the handles; the widgets react like on the display.
    let testing: Bool

    /// Place at the start of a drag.
    @State private var start: Placement?
    @FocusState private var focused: Bool

    private var editing: Bool { model.settingsSection == .widgets }

    private struct Item: Identifiable {
        let widget: Widget
        let place: Placement
        var id: UUID { widget.id }
    }

    var body: some View {
        GeometryReader { geometry in
            let canvas = model.canvas.size, grid = model.grid, page = model.profile.pages[model.page]
            let scale = min(geometry.size.width / canvas.width, geometry.size.height / canvas.height)
            let size = CGSize(width: canvas.width * scale, height: canvas.height * scale)
            ZStack(alignment: .topLeading) {
                ZStack(alignment: .bottom) {
                    PageView(page: page, grid: grid, model: model)
                        .background { Color.clear.probe("preview-\(page.id)").id(page.id) }
                    NavigationBar(model: model, grid: grid)
                }
                .frame(width: canvas.width, height: canvas.height)
                .dashboardStyle(model.profile.theme)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .allowsHitTesting(testing || !editing)
                .accessibilityHidden(!testing)

                if !testing { overlay(page, grid: grid, scale: scale) }
            }
            .frame(width: size.width, height: size.height)
            .clipShape(.rect(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.black, lineWidth: 3).allowsHitTesting(false) }
            .frame(maxWidth: .infinity)
        }
    }

    private func overlay(_ page: Page, grid: CellGrid, scale: Double) -> some View {
        let items = zip(page.widgets, grid.fit(page.widgets.map(\.place))).compactMap { widget, place in place.map { Item(widget: widget, place: $0) } }
        return ZStack(alignment: .topLeading) {
            Color.clear.contentShape(.rect)
                .onTapGesture { selection = nil; focused = true }
                // The page dots below stay usable in the other sections.
                .allowsHitTesting(editing)
            ForEach(items) { item in
                let card = grid.card(item.place), selected = editing && item.id == selection
                let frame = CGRect(x: card.minX * scale, y: card.minY * scale, width: card.width * scale, height: card.height * scale)
                RoundedRectangle(cornerRadius: grid.unit * model.profile.theme.radius * scale)
                    .strokeBorder(Color.accentColor, lineWidth: selected ? 3 : 0)
                    .contentShape(.rect)
                    .gesture(drag(item, items, grid: grid, scale: scale) { start, dx, dy in Placement(x: start.x + dx, y: start.y + dy, w: start.w, h: start.h) })
                    .simultaneousGesture(TapGesture().onEnded { select(item.id) })
                    .overlay { if selected { handles(item, items, grid: grid, scale: scale) } }
                    .frame(width: frame.width, height: frame.height)
                    .probe("edit-\(item.id)")
                    .offset(x: frame.minX, y: frame.minY)
                    .accessibilityElement()
                    .accessibilityLabel(Text("\(item.widget.displayTitle), column \(item.place.x + 1), row \(item.place.y + 1)"))
                    .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { select(item.id) }
            }
        }
        .coordinateSpace(.named("preview"))
        .focusable(editing)
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(phases: [.down, .repeat]) { press in key(press, items, grid: grid) }
        .dropDestination(for: String.self) { names, point in
            guard let kind = names.first.flatMap(Widget.Kind.init(rawValue:)) else { return false }
            let cell = (x: Int(point.x / scale / grid.cellWidth), y: Int(point.y / scale / grid.cellHeight))
            selection = model.addWidget(kind, at: cell) ?? selection
            return true
        }
    }

    private func select(_ id: UUID) {
        model.settingsSection = .widgets
        selection = id
        focused = true
    }

    private func handles(_ item: Item, _ items: [Item], grid: CellGrid, scale: Double) -> some View {
        let handle = Circle().fill(.white).stroke(Color.accentColor, lineWidth: 3).frame(width: 12, height: 12).padding(8).contentShape(.rect)
        let minimum = grid.minimum(item.widget.kind)
        func resize(_ start: Placement, _ dx: Int, _ dy: Int) -> Placement {
            Placement(x: start.x, y: start.y, w: min(max(start.w + dx, minimum.w), grid.columns - start.x), h: min(max(start.h + dy, minimum.h), grid.rows - start.y))
        }
        return ZStack {
            handle.gesture(drag(item, items, grid: grid, scale: scale) { start, dx, _ in resize(start, dx, 0) })
                .pointerStyle(.frameResize(position: .trailing))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing).offset(x: 12)
            handle.gesture(drag(item, items, grid: grid, scale: scale) { start, _, dy in resize(start, 0, dy) })
                .pointerStyle(.frameResize(position: .bottom))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).offset(y: 12)
            handle.probe("resize-\(item.id)").gesture(drag(item, items, grid: grid, scale: scale, resize))
                .pointerStyle(.frameResize(position: .bottomTrailing))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).offset(x: 10, y: 10)
            Button(action: deleteSelected) {
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.white).frame(width: 20, height: 20).background(.black.opacity(0.8), in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delete widget")
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).offset(x: 2, y: 2)
        }
    }

    private func drag(_ item: Item, _ items: [Item], grid: CellGrid, scale: Double, _ target: @escaping (Placement, Int, Int) -> Placement) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("preview"))
            .onChanged { value in
                let start = start ?? item.place
                if self.start == nil {
                    self.start = start
                    select(item.id)
                }
                let dx = Int((value.translation.width / scale / grid.cellWidth).rounded()), dy = Int((value.translation.height / scale / grid.cellHeight).rounded())
                move(item, to: grid.clamp(target(start, dx, dy)), items, key: "drag \(value.startLocation)")
            }
            .onEnded { _ in start = nil }
    }

    /// Only onto free cells; otherwise the widget stays where it was.
    private func move(_ item: Item, to place: Placement, _ items: [Item], key: String) {
        guard place != item.place, !items.contains(where: { $0.id != item.id && $0.place.overlaps(place) }) else { return }
        withAnimation(.snappy(duration: 0.15)) {
            // Also fixes the others where they are shown, so that the page looks as it does now.
            model.place(Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0.id == item.id ? place : $0.place) }), key: key)
        }
    }

    private func key(_ press: KeyPress, _ items: [Item], grid: CellGrid) -> KeyPress.Result {
        if press.key == .escape { selection = nil; return .handled }
        guard let item = items.first(where: { $0.id == selection }) else { return .ignored }
        let (dx, dy): (Int, Int)
        switch press.key {
        case .leftArrow: (dx, dy) = (-1, 0)
        case .rightArrow: (dx, dy) = (1, 0)
        case .upArrow: (dx, dy) = (0, -1)
        case .downArrow: (dx, dy) = (0, 1)
        case .delete, .deleteForward: deleteSelected(); return .handled
        default: return .ignored
        }
        var place = item.place
        if press.modifiers.contains(.shift) {
            place.w = min(max(place.w + dx, grid.minimum(item.widget.kind).w), grid.columns - place.x)
            place.h = min(max(place.h + dy, grid.minimum(item.widget.kind).h), grid.rows - place.y)
        } else {
            place.x += dx
            place.y += dy
        }
        move(item, to: grid.clamp(place), items, key: "keys")
        return .handled
    }

    private func deleteSelected() {
        guard let selection else { return }
        model.deleteWidget(selection)
        self.selection = nil
    }
}

// MARK: - Widgets

extension AppModel {
    func place(_ places: [UUID: Placement], key: String) {
        edit(key) { profile in
            for i in profile.pages[page].widgets.indices {
                if let place = places[profile.pages[page].widgets[i].id] { profile.pages[page].widgets[i].place = place }
            }
        }
    }

    /// Adds a widget at the cell or, if that is taken, at the first free spot; smaller if needed.
    /// Returns nil when the page is full.
    @discardableResult func addWidget(_ kind: Widget.Kind, at cell: (x: Int, y: Int)? = nil) -> UUID? {
        let grid = grid, others = grid.fit(profile.pages[page].widgets.map(\.place)).compactMap(\.self)
        let least = grid.minimum(kind)
        var (w, h) = grid.cells(w: kind.size.w, h: kind.size.h)
        while true {
            let wanted = cell.map { grid.clamp(Placement(x: $0.x, y: $0.y, w: w, h: h)) }
            if let spot = wanted.flatMap({ place in others.contains(where: place.overlaps) ? nil : place }) ?? grid.freeSpot(w: w, h: h, besides: others) {
                let look = profile.pages[page].widgets.first { $0.kind.hasLooks }?.look ?? .family
                var widget = Widget(kind, spot, look: look)
                if kind == .builder { widget.options.parts = [BuilderPart()] }
                edit { $0.pages[page].widgets.append(widget) }
                return widget.id
            }
            if h > least.h, h >= w || w <= least.w { h -= 1 } else if w > least.w { w -= 1 } else { return nil }
        }
    }

    func deleteWidget(_ id: UUID) {
        edit { $0.pages[page].widgets.removeAll { $0.id == id } }
    }

    func moveWidget(_ id: UUID, toPage target: Int) {
        guard target != page, let widget = profile.pages[page].widgets.first(where: { $0.id == id }) else { return }
        edit { profile in
            profile.pages[page].widgets.removeAll { $0.id == id }
            profile.pages[target].widgets.append(widget)
        }
        go(to: target)
    }

    /// Binding for a widget of the current page.
    func widget<Value>(_ id: UUID, _ path: WritableKeyPath<Widget, Value>, default fallback: Value) -> Binding<Value> {
        Binding {
            self.profile.pages.lazy.flatMap(\.widgets).first { $0.id == id }?[keyPath: path] ?? fallback
        } set: { value in
            self.edit("\(id)\(path)") { profile in
                for p in profile.pages.indices {
                    if let w = profile.pages[p].widgets.firstIndex(where: { $0.id == id }) { profile.pages[p].widgets[w][keyPath: path] = value }
                }
            }
        }
    }
}

struct Library: View {
    let model: AppModel
    @Binding var selection: UUID?
    @State private var search = ""
    @State private var category: Widget.Kind.Category?
    @State private var full = false

    private var kinds: [Widget.Kind] {
        Widget.Kind.allCases.filter { (category == nil || $0.category == category) && (search.isEmpty || $0.name.localizedStandardContains(search)) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Search widgets", text: $search, prompt: Text("Search widgets")).textFieldStyle(.roundedBorder)
            Picker("Category", selection: $category) {
                Text("All").tag(Widget.Kind.Category?.none)
                ForEach(Widget.Kind.Category.allCases, id: \.self) { Text($0.name).tag(Optional($0)) }
            }
            .pickerStyle(.segmented).labelsHidden()
            if full { Text("No room left on this page. Make a widget smaller or add a page.").font(.callout).foregroundStyle(.orange) }
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 8)], spacing: 8) {
                    ForEach(kinds) { kind in
                        Button {
                            let id = model.addWidget(kind)
                            full = id == nil
                            selection = id ?? selection
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: kind.symbol).font(.title3).frame(width: 28)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(verbatim: kind.name).fontWeight(.semibold)
                                    Text(kind.detail).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(8)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 10))
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .draggable(kind.rawValue)
                        .help("Click to add, or drag it onto the page")
                    }
                }
            }
        }
        .padding(16)
        .onChange(of: model.profile) { full = false }
    }
}
