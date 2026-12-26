import CoreGraphics

/// Identity of a display across reconnects.
// ponytail: identical displays without a serial number share one key; use the display UUID once several dashboards are supported.
public struct DisplayKey: Hashable, Sendable, CustomStringConvertible {
    public let vendor: UInt32
    public let model: UInt32
    public let serial: UInt32

    public init(vendor: UInt32, model: UInt32, serial: UInt32) {
        self.vendor = vendor
        self.model = model
        self.serial = serial
    }

    public init(_ id: CGDirectDisplayID) {
        self.init(vendor: CGDisplayVendorNumber(id), model: CGDisplayModelNumber(id), serial: CGDisplaySerialNumber(id))
    }

    public var description: String { "\(vendor)-\(model)-\(serial)" }
}

/// Touch displays whose data is known. macOS cannot be trusted with their physical size, and the
/// touch controller has to be found by its USB identifiers.
public struct KnownPanel: Equatable, Sendable {
    public let name: String
    public let vendor: UInt32
    public let model: UInt32
    public let diagonalInches: Double
    public let touchVendorID: Int
    public let touchProductID: Int

    /// Reports 707 × 201 mm to macOS instead of about 355 × 100 mm.
    public static let xeneonEdge = KnownPanel(name: "Corsair Xeneon Edge", vendor: 0x0E58, model: 0xED00, diagonalInches: 14.5, touchVendorID: 0x27C0, touchProductID: 0x0859)
    static let all = [xeneonEdge]

    public static func find(_ key: DisplayKey) -> KnownPanel? {
        all.first { $0.vendor == key.vendor && $0.model == key.model }
    }
}

public enum PhysicalSize {
    public static let diagonalRange = 5.0...60.0

    /// Millimetres of a display with square pixels.
    public static func fromDiagonal(_ inches: Double, pixels: CGSize) -> CGSize {
        let perPixel = inches * 25.4 / max(hypot(pixels.width, pixels.height), 1)
        return CGSize(width: pixels.width * perPixel, height: pixels.height * perPixel)
    }

    public static func diagonal(_ mm: CGSize) -> Double { hypot(mm.width, mm.height) / 25.4 }

    /// Order of trust: the user's correction, the known panel, the value macOS reports.
    /// Without any usable value the display is assumed to have 110 pixels per inch.
    public static func resolve(correction: Double?, panel: KnownPanel?, reported: CGSize, pixels: CGSize) -> CGSize {
        if let inches = correction ?? panel?.diagonalInches, diagonalRange.contains(inches) {
            return fromDiagonal(inches, pixels: pixels)
        }
        if diagonalRange.contains(diagonal(reported)) { return reported }
        return CGSize(width: pixels.width / 110 * 25.4, height: pixels.height / 110 * 25.4)
    }
}
