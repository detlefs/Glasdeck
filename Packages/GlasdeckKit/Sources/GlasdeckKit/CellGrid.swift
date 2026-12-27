import CoreGraphics

/// The dashboard grid. It is derived from the physical size of the display, so a cell is a
/// comfortable touch target on every panel.
public struct CellGrid: Equatable, Sendable {
    public static let cellRange = 14.0...30.0
    public static let defaultCell = 20.0

    public let columns: Int
    public let rows: Int
    /// Height of the navigation bar in points; the cells share the rest.
    public let navHeight: Double
    public let cellWidth: Double
    public let cellHeight: Double
    /// Shorter edge of a cell; fonts and spacing are derived from it.
    public var unit: Double { min(cellWidth, cellHeight) }

    /// - Parameters:
    ///   - size: display size in points
    ///   - sizeMM: physical size in millimetres
    public init(size: CGSize, sizeMM: CGSize, cellMM: Double = defaultCell, navigation: Navigation.Size = .small) {
        let cell = min(max(cellMM, Self.cellRange.lowerBound), Self.cellRange.upperBound)
        let heightMM = max(sizeMM.height, 1)
        navHeight = min(((navigation == .small ? 9 : 13) * size.height / heightMM).rounded(), size.height / 4)
        let area = size.height - navHeight
        columns = max(1, Int((sizeMM.width / cell).rounded()))
        rows = max(1, Int((heightMM * area / max(size.height, 1) / cell).rounded()))
        cellWidth = size.width / Double(columns)
        cellHeight = area / Double(rows)
    }

    /// Frame of a widget in points, origin at the top left.
    public func frame(x: Int, y: Int, w: Int, h: Int) -> CGRect {
        CGRect(x: Double(x) * cellWidth, y: Double(y) * cellHeight, width: Double(w) * cellWidth, height: Double(h) * cellHeight)
    }
}
