import CoreGraphics
import Foundation

/// Maps normalized panel coordinates onto the display, origin at the top left.
public struct TouchMapper: Equatable, Sendable {
    public var size: CGSize
    /// `CGDisplayRotation` in degrees.
    public var rotation: Int
    public var calibration = Calibration()

    public init(size: CGSize, rotation: Int = 0) {
        self.size = size
        self.rotation = rotation
    }

    public func point(_ contact: Contact) -> CGPoint {
        let (x, y): (Double, Double) = switch ((rotation % 360) + 360) % 360 {
        case 90: (contact.y, 1 - contact.x)
        case 180: (1 - contact.x, 1 - contact.y)
        case 270: (1 - contact.y, contact.x)
        default: (contact.x, contact.y)
        }
        let point = calibration.apply(CGPoint(x: x, y: y))
        return CGPoint(x: min(max(point.x, 0), 1) * max(size.width - 1, 0), y: min(max(point.y, 0), 1) * max(size.height - 1, 0))
    }
}

/// Reduces the fingers on the panel to one pointer: the first finger leads until it is lifted,
/// further ones do not press anything.
public struct PrimaryTouch: Sendable {
    public enum Event: Equatable, Sendable {
        case down(CGPoint), move(CGPoint), up(CGPoint)
        /// The finger was lost, not lifted. Must never count as a tap.
        case cancel
    }

    /// Panels repeat their report while a finger rests. Silence this long means the lift was lost.
    public static let timeout: TimeInterval = 1

    private enum State: Equatable {
        case idle
        case touching(id: Int, last: CGPoint)
        /// The leading finger is gone, others still rest on the panel.
        case waitingForRelease
    }

    private var state = State.idle
    private var lastReport: TimeInterval = 0

    public init() {}

    public var isTouching: Bool { state != .idle }

    public mutating func update(_ contacts: [(id: Int, point: CGPoint)], at time: TimeInterval) -> Event? {
        lastReport = time
        switch state {
        case .idle:
            guard let first = contacts.first else { return nil }
            state = .touching(id: first.id, last: first.point)
            return .down(first.point)
        case let .touching(id, last):
            guard let point = contacts.first(where: { $0.id == id })?.point else {
                state = contacts.isEmpty ? .idle : .waitingForRelease
                return .up(last)
            }
            guard point != last else { return nil }
            state = .touching(id: id, last: point)
            return .move(point)
        case .waitingForRelease:
            if contacts.isEmpty { state = .idle }
            return nil
        }
    }

    /// Call regularly while `isTouching`.
    public mutating func checkTimeout(at time: TimeInterval) -> Event? {
        time - lastReport > Self.timeout ? cancel() : nil
    }

    public mutating func cancel() -> Event? {
        defer { state = .idle }
        if case .touching = state { return .cancel }
        return nil
    }
}
