// The pure part of data/Http.kt.
import Foundation

/// Foreign text: without control and direction characters, and cut.
func clean(_ s: String?, max: Int = 120) -> String {
    var out = String.UnicodeScalarView()
    for c in (s ?? "").unicodeScalars {
        let bad = c.properties.generalCategory == .control || (0x202A...0x202E).contains(c.value) || (0x2066...0x2069).contains(c.value)
        out.append(bad ? " " : c)
    }
    let trimmed = String(out).trimmingCharacters(in: .whitespaces)
    return String(String.UnicodeScalarView(trimmed.unicodeScalars.prefix(max)))
}
