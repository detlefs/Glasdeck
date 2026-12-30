import Foundation

/// Text of other people for a question to the user: what cannot be seen is written out.
public enum VisibleText {
    public static func show(_ text: String) -> String {
        var lines: [String] = [], blank = 0
        func endBlank() {
            lines += blank < 3 ? Array(repeating: "", count: blank) : ["⟨\(blank) × U+000A⟩"]
            blank = 0
        }
        for line in text.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false) {
            if line.allSatisfy({ $0 == " " || $0 == "\t" }) { blank += 1; continue }
            endBlank()
            lines.append(show(line))
        }
        endBlank()
        return lines.joined(separator: "\n")
    }

    private static func show(_ line: Substring.UnicodeScalarView) -> String {
        var shown = "", gap: [Unicode.Scalar] = []
        func endGap() {
            if gap.count < 8 { shown.unicodeScalars.append(contentsOf: gap) } else { shown += "⟨\(gap.count) × U+0020⟩" }
            gap = []
        }
        for scalar in line {
            if scalar == " " || scalar == "\t" { gap.append(scalar); continue }
            endGap()
            if isVisible(scalar) { shown.unicodeScalars.append(scalar) } else { shown += "⟨U+" + String(format: "%04X", scalar.value) + "⟩" }
        }
        endGap()
        return shown
    }

    private static func isVisible(_ scalar: Unicode.Scalar) -> Bool {
        // The empty Braille pattern counts as a symbol.
        if scalar.properties.isDefaultIgnorableCodePoint || scalar.value == 0x2800 { return false }
        return switch scalar.properties.generalCategory {
        case .control, .format, .lineSeparator, .paragraphSeparator, .spaceSeparator, .privateUse, .surrogate, .unassigned: false
        default: true
        }
    }
}
