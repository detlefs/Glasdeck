/// Cells a widget occupies.
public struct Placement: Codable, Equatable, Sendable {
    public var x: Int, y: Int, w: Int, h: Int

    public init(x: Int, y: Int, w: Int, h: Int) {
        self.x = x
        self.y = y
        self.w = w
        self.h = h
    }

    public func overlaps(_ other: Placement) -> Bool {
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
            let wanted = clamp(widget)
            let spot = placed.contains(where: wanted.overlaps) ? freeSpot(w: wanted.w, h: wanted.h, besides: placed) : wanted
            if let spot { placed.append(spot) }
            return spot
        }
    }

    public func clamp(_ place: Placement) -> Placement {
        let w = min(max(place.w, 1), columns), h = min(max(place.h, 1), rows)
        return Placement(x: min(max(place.x, 0), columns - w), y: min(max(place.y, 0), rows - h), w: w, h: h)
    }

    /// First free spot, row by row.
    public func freeSpot(w: Int, h: Int, besides others: [Placement]) -> Placement? {
        guard w <= columns, h <= rows else { return nil }
        for y in 0...rows - h {
            for x in 0...columns - w {
                let candidate = Placement(x: x, y: y, w: w, h: h)
                if !others.contains(where: candidate.overlaps) { return candidate }
            }
        }
        return nil
    }
}
