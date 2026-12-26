/// Cells a widget occupies.
public struct Placement: Equatable, Sendable {
    public var x: Int, y: Int, w: Int, h: Int

    public init(x: Int, y: Int, w: Int, h: Int) {
        self.x = x
        self.y = y
        self.w = w
        self.h = h
    }

    func overlaps(_ other: Placement) -> Bool {
        x < other.x + other.w && other.x < x + w && y < other.y + other.h && other.y < y + h
    }
}

extension CellGrid {
    /// Places widgets on this grid in their order: clamps them into range and moves colliding ones
    /// to the first free spot. The result is nil for widgets that do not fit; they are hidden,
    /// never deleted, and return on a larger grid.
    public func fit(_ widgets: [Placement]) -> [Placement?] {
        var placed: [Placement] = []
        return widgets.map { widget in
            let w = min(max(widget.w, 1), columns), h = min(max(widget.h, 1), rows)
            var spot: Placement? = Placement(x: min(max(widget.x, 0), columns - w), y: min(max(widget.y, 0), rows - h), w: w, h: h)
            if placed.contains(where: spot!.overlaps) {
                spot = (0...rows - h).lazy
                    .flatMap { y in (0...columns - w).lazy.map { Placement(x: $0, y: y, w: w, h: h) } }
                    .first { candidate in !placed.contains(where: candidate.overlaps) }
            }
            if let spot { placed.append(spot) }
            return spot
        }
    }

}
