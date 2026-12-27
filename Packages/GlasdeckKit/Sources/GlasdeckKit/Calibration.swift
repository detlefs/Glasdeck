import Foundation

/// Corrects a panel that reports slightly off: offset and scale per axis, in shares of the display.
public struct Calibration: Codable, Equatable, Sendable {
    public struct Axis: Codable, Equatable, Sendable {
        public var scale = 1.0
        public var offset = 0.0

        func apply(_ value: Double) -> Double { value * scale + offset }

        /// Straight line with the smallest squared error; nil if the points say nothing useful.
        static func fit(_ pairs: [(measured: Double, wanted: Double)]) -> Axis? {
            let n = Double(pairs.count)
            guard n >= 2 else { return nil }
            let mean = (pairs.reduce(0) { $0 + $1.measured } / n, pairs.reduce(0) { $0 + $1.wanted } / n)
            let spread = pairs.reduce(0) { $0 + pow($1.measured - mean.0, 2) }
            guard spread > 0.01 else { return nil }
            let scale = pairs.reduce(0) { $0 + ($1.measured - mean.0) * ($1.wanted - mean.1) } / spread
            let axis = Axis(scale: scale, offset: mean.1 - scale * mean.0)
            // More than this is a wrong tap, not a tolerance of the panel.
            return (0.8...1.25).contains(scale) && abs(axis.apply(0.5) - 0.5) < 0.15 ? axis : nil
        }
    }

    public var x = Axis()
    public var y = Axis()

    public init() {}

    public func apply(_ point: CGPoint) -> CGPoint { CGPoint(x: x.apply(point.x), y: y.apply(point.y)) }

    /// New calibration from taps on known targets, all as shares of the display. The taps were
    /// measured with this calibration in place.
    public func improved(by taps: [(measured: CGPoint, target: CGPoint)]) -> Calibration? {
        guard let fitX = Axis.fit(taps.map { ($0.measured.x, $0.target.x) }), let fitY = Axis.fit(taps.map { ($0.measured.y, $0.target.y) }) else { return nil }
        var new = self
        new.x = Axis(scale: fitX.scale * x.scale, offset: fitX.apply(x.offset))
        new.y = Axis(scale: fitY.scale * y.scale, offset: fitY.apply(y.offset))
        return new
    }
}
