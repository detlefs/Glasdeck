import CoreGraphics

/// The dashboard grid: cells of a chosen size in pixels. Text and controls do not follow the
/// cell but the physical size of the display, so they stay readable and touchable on a fine grid.
public struct CellGrid: Equatable, Sendable {
    public static let cellRange = 20.0...160.0
    public static let defaultCell = 40.0

    public let columns: Int
    public let rows: Int
    /// Height of the navigation bar in points; the cells share the rest.
    public let navHeight: Double
    public let cellWidth: Double
    public let cellHeight: Double
    /// About 20 mm on the display, a comfortable touch target; fonts and spacing are derived from it.
    public let unit: Double

    /// - Parameters:
    ///   - size: display size in points
    ///   - sizeMM: physical size in millimetres
    ///   - cell: wanted size of a cell; the cells are stretched a little to fill the display
    public init(size: CGSize, sizeMM: CGSize, cell: Double = defaultCell, navigation: Navigation.Size = .small) {
        let cell = min(max(cell, Self.cellRange.lowerBound), Self.cellRange.upperBound)
        navHeight = min(navigation == .small ? 40 : 80, size.height / 4)
        let area = size.height - navHeight
        columns = max(1, Int((size.width / cell).rounded()))
        rows = max(1, Int((area / cell).rounded()))
        cellWidth = size.width / Double(columns)
        cellHeight = area / Double(rows)
        let heightMM = sizeMM.height * area / max(size.height, 1)
        unit = min(size.width / max((sizeMM.width / 20).rounded(), 1), area / max((heightMM / 20).rounded(), 1))
    }

    /// Frame of a widget in points, origin at the top left.
    public func frame(x: Int, y: Int, w: Int, h: Int) -> CGRect {
        CGRect(x: Double(x) * cellWidth, y: Double(y) * cellHeight, width: Double(w) * cellWidth, height: Double(h) * cellHeight)
    }

    /// Cells for a size given in units.
    public func cells(w: Int, h: Int) -> (w: Int, h: Int) {
        (min(max(Int((Double(w) * unit / cellWidth).rounded()), 1), columns), min(max(Int((Double(h) * unit / cellHeight).rounded()), 1), rows))
    }

    /// Whole units a widget offers to its content. A quarter may be missing, the content shrinks that much.
    public func units(_ place: Placement) -> (w: Int, h: Int) {
        (max(Int(Double(place.w) * cellWidth / unit + 0.25), 1), max(Int(Double(place.h) * cellHeight / unit + 0.25), 1))
    }
}

extension Placement {
    /// The same area on another grid. Neighbors stay neighbors, because edges are rounded, not sizes.
    func scaled(from old: (columns: Int, rows: Int), to new: CellGrid) -> Placement {
        func edge(_ value: Int, _ from: Int, _ to: Int) -> Int { Int((Double(value) * Double(to) / Double(from)).rounded()) }
        let left = edge(x, old.columns, new.columns), top = edge(y, old.rows, new.rows)
        return Placement(x: left, y: top, w: max(edge(x + w, old.columns, new.columns) - left, 1), h: max(edge(y + h, old.rows, new.rows) - top, 1))
    }
}

extension Profile {
    public func grid(size: CGSize, sizeMM: CGSize) -> CellGrid { CellGrid(size: size, sizeMM: sizeMM, cell: cell, navigation: navigation.size) }

    /// Changes the grid and keeps the look of all pages.
    public mutating func changeGrid(size: CGSize, sizeMM: CGSize, _ change: (inout Profile) -> Void) {
        let old = grid(size: size, sizeMM: sizeMM)
        change(&self)
        scale(from: (old.columns, old.rows), to: grid(size: size, sizeMM: sizeMM))
    }

    /// Converts pages from before version 4, where cells were measured in millimetres.
    public mutating func migrateGrid(size: CGSize, sizeMM: CGSize) {
        guard let cellMM else { return }
        self.cellMM = nil
        let mm = min(max(cellMM, 14), 30), heightMM = max(sizeMM.height, 1)
        let bar = min(((navigation.size == .small ? 9 : 13) * size.height / heightMM).rounded(), size.height / 4)
        let old = (columns: max(1, Int((sizeMM.width / mm).rounded())), rows: max(1, Int((heightMM * (size.height - bar) / max(size.height, 1) / mm).rounded())))
        scale(from: old, to: grid(size: size, sizeMM: sizeMM))
    }

    private mutating func scale(from old: (columns: Int, rows: Int), to new: CellGrid) {
        guard old != (new.columns, new.rows) else { return }
        for p in pages.indices {
            for w in pages[p].widgets.indices { pages[p].widgets[w].place = pages[p].widgets[w].place.scaled(from: old, to: new) }
        }
    }
}
