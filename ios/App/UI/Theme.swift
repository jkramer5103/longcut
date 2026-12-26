// The colours of the design language "Fingerpost" (docs/DESIGN-LANGUAGE.md), the same values as ui/Theme.kt.
import Foundation

struct Tone {
    let light: UInt32
    let dark: UInt32
    func hex(_ isDark: Bool) -> UInt32 { isDark ? dark : light }
}

/// `onBlaze` is dark in both modes, because the plate stays yellow.
enum Sign {
    static let blaze = Tone(light: 0xFFCB1F, dark: 0xFFCB1F)
    static let onBlaze = Tone(light: 0x15181A, dark: 0x15181A)
    static let ink = Tone(light: 0x15181A, dark: 0xF1F3EE)
    static let ground = Tone(light: 0xEDF0EA, dark: 0x111412)
    static let sheet = Tone(light: 0xFFFFFF, dark: 0x1C201D)
    static let sheetHigh = Tone(light: 0xE0E5DC, dark: 0x2A302B)
    static let post = Tone(light: 0x59615B, dark: 0xA3ACA4)
    static let water = Tone(light: 0x1B6CA8, dark: 0x7DB9E8)
    static let moss = Tone(light: 0x2C7548, dark: 0x83C99A)
    static let rowan = Tone(light: 0xBE2F26, dark: 0xFF9A8E)
}

/// Where the pointed end of a plate goes. Left and right are directions, they do not mirror with the script.
enum Point { case left, right, ahead, none }
