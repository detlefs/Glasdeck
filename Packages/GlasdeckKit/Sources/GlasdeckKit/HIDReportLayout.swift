import Foundation

/// One finger on the panel. Coordinates are normalized to 0...1, origin at the top left of the
/// unrotated panel.
public struct Contact: Equatable, Sendable, Identifiable {
    public let id: Int
    public let x: Double
    public let y: Double

    public init(id: Int, x: Double, y: Double) {
        self.id = id
        self.x = x
        self.y = y
    }
}

/// Where the fingers are inside the input reports of a touch interface, read from its HID report
/// descriptor. Covers multitouch digitizers and panels that behave like an absolute mouse.
public struct HIDReportLayout: Equatable, Sendable {
    struct Field: Equatable, Sendable {
        var bitOffset: Int
        var bitSize: Int
        var maximum: Int

        func value(in bytes: ArraySlice<UInt8>) -> Int {
            var value = 0
            for bit in 0..<bitSize {
                let position = bitOffset + bit
                let byte = bytes[bytes.startIndex + position / 8]
                if byte >> (position % 8) & 1 == 1 { value |= 1 << bit }
            }
            return value
        }
    }

    struct Finger: Equatable, Sendable {
        var tip: Field
        var id: Field?
        var x: Field
        var y: Field
    }

    /// Feature report that switches a digitizer between mouse and multi-input mode.
    public struct InputMode: Equatable, Sendable {
        public let reportID: UInt8
        /// Report length without the report ID.
        public let byteCount: Int
    }

    struct Report: Equatable, Sendable {
        var byteCount = 0
        var fingers: [Finger] = []
    }

    private(set) var reports: [UInt8: Report] = [:]
    public private(set) var inputMode: InputMode?

    public var maxContacts: Int { reports.values.map(\.fingers.count).max() ?? 0 }

    /// Fingers touching the panel in this report, or nil if the report carries no touch data.
    /// `reportID` is what IOKit passes separately; the buffer may or may not start with it.
    public func contacts(reportID: UInt8, bytes: [UInt8]) -> [Contact]? {
        guard let report = reports[reportID], !report.fingers.isEmpty else { return nil }
        let hasID = reportID != 0 && bytes.first == reportID && bytes.count > report.byteCount
        let body = hasID ? bytes.dropFirst() : bytes[...]
        guard body.count >= report.byteCount else { return nil }
        // ponytail: expects all fingers in one report; panels that spread them over several need the contact count.
        return report.fingers.enumerated().compactMap { index, finger in
            guard finger.tip.value(in: body) != 0 else { return nil }
            return Contact(
                id: finger.id?.value(in: body) ?? index,
                x: min(Double(finger.x.value(in: body)) / Double(finger.x.maximum), 1),
                y: min(Double(finger.y.value(in: body)) / Double(finger.y.maximum), 1)
            )
        }
    }

    // MARK: - Descriptor

    private enum Usage {
        static let x = 0x0001_0030, y = 0x0001_0031
        static let button1 = 0x0009_0001
        static let finger = 0x000D_0022, tip = 0x000D_0042, contactID = 0x000D_0051, inputMode = 0x000D_0052
    }

    private struct Globals {
        var usagePage = 0, logicalMax = 0, reportSize = 0, reportCount = 0
        var reportID: UInt8 = 0
    }

    private struct PartialFinger {
        var reportID: UInt8 = 0
        var tip: Field?, id: Field?, x: Field?, y: Field?
    }

    /// Descriptors come from the device: malformed ones yield an empty layout instead of a crash.
    public init(descriptor: [UInt8]) {
        var globals = Globals(), stack: [Globals] = []
        var usages: [Int] = [], usageMin: Int?, usageMax: Int?
        var inputBits: [UInt8: Int] = [:], featureBits: [UInt8: Int] = [:]
        var modeReportID: UInt8?
        // Index 0 collects fields outside a finger collection: the absolute mouse.
        var fingers = [PartialFinger()]
        var collections: [Bool] = [] // true: finger collection

        var i = 0
        while i < descriptor.count {
            let prefix = descriptor[i]
            if prefix == 0xFE { break } // long items are reserved and unused
            let size = [0, 1, 2, 4][Int(prefix & 3)]
            guard i + size < descriptor.count else { break }
            var data = 0
            for b in 0..<size { data |= Int(descriptor[i + 1 + b]) << (8 * b) }
            i += 1 + size

            switch prefix & 0xFC {
            case 0x04: globals.usagePage = data
            case 0x24: globals.logicalMax = data
            case 0x74: globals.reportSize = data
            case 0x84: globals.reportID = UInt8(truncatingIfNeeded: data)
            case 0x94: globals.reportCount = data
            case 0xA4: stack.append(globals)
            case 0xB4: if let last = stack.popLast() { globals = last }
            case 0x08: usages.append(size == 4 ? data : globals.usagePage << 16 | data)
            case 0x18: usageMin = globals.usagePage << 16 | data
            case 0x28: usageMax = globals.usagePage << 16 | data
            case 0xA0:
                let isFinger = usages.last == Usage.finger
                collections.append(isFinger)
                if isFinger { fingers.append(PartialFinger()) }
                usages = []; usageMin = nil; usageMax = nil
            case 0xC0:
                _ = collections.popLast()
            case 0x80, 0xB0:
                guard (0...32).contains(globals.reportSize), (0...4096).contains(globals.reportCount) else { return }
                let id = globals.reportID, isInput = prefix & 0xFC == 0x80
                let start = (isInput ? inputBits[id] : featureBits[id]) ?? 0
                let slot = collections.last == true ? fingers.count - 1 : 0
                for n in 0..<globals.reportCount where data & 1 == 0 { // skip constant padding
                    var usage = n < usages.count ? usages[n] : usages.last ?? 0
                    if let low = usageMin, let high = usageMax { usage = min(low + n, high) }
                    if !isInput {
                        if usage == Usage.inputMode, n == 0, start == 0 { modeReportID = id }
                        continue
                    }
                    let field = Field(bitOffset: start + n * globals.reportSize, bitSize: globals.reportSize, maximum: max(globals.logicalMax, 1))
                    switch usage {
                    case Usage.tip where slot > 0, Usage.button1 where slot == 0:
                        fingers[slot].tip = field
                        fingers[slot].reportID = id
                    case Usage.contactID: fingers[slot].id = field
                    case Usage.x: fingers[slot].x = field
                    case Usage.y: fingers[slot].y = field
                    default: break
                    }
                }
                let end = start + globals.reportSize * globals.reportCount
                if isInput { inputBits[id] = end } else { featureBits[id] = end }
                usages = []; usageMin = nil; usageMax = nil
            default: break
            }
        }

        for finger in fingers {
            // Small ranges belong to relative mice, not to panels.
            guard let tip = finger.tip, let x = finger.x, let y = finger.y, x.maximum > 100, y.maximum > 100 else { continue }
            var report = reports[finger.reportID] ?? Report(byteCount: ((inputBits[finger.reportID] ?? 0) + 7) / 8)
            report.fingers.append(Finger(tip: tip, id: finger.id, x: x, y: y))
            reports[finger.reportID] = report
        }
        if let id = modeReportID { inputMode = InputMode(reportID: id, byteCount: ((featureBits[id] ?? 0) + 7) / 8) }
    }
}
