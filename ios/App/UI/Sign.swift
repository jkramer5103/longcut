// The design language "Fingerpost" (docs/DESIGN-LANGUAGE.md): colours, type, plates, blazes.
import CoreText
import SwiftUI

struct Tone {
    let light: UInt32
    let dark: UInt32
    func hex(_ isDark: Bool) -> UInt32 { isDark ? dark : light }
    var color: Color {
        Color(uiColor: UIColor { UIColor(hex: hex($0.userInterfaceStyle == .dark)) })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

/// The same values as ui/Theme.kt of the Android app.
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

// MARK: - Type

/// National Park, variable weight, growing with Dynamic Type.
private struct ParkFont: ViewModifier {
    @Environment(\.dynamicTypeSize) private var size
    let style: UIFont.TextStyle
    let weight: Int

    func body(content: Content) -> some View {
        _ = size  // makes the view follow a change of the text size
        let base = UIFont.preferredFont(forTextStyle: style, compatibleWith: UITraitCollection(preferredContentSizeCategory: .large)).pointSize
        let descriptor = UIFontDescriptor(fontAttributes: [
            .name: "NationalPark-Regular",
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [0x77676874: weight],  // 'wght'
        ])
        let font = UIFontMetrics(forTextStyle: style).scaledFont(for: UIFont(descriptor: descriptor, size: base))
        return content.font(Font(font as CTFont))
    }
}

extension View {
    func park(_ style: UIFont.TextStyle = .body, _ weight: Int = 450) -> some View {
        modifier(ParkFont(style: style, weight: weight))
    }
}

// MARK: - Plate

/// Where the pointed end goes. Left and right are directions, they do not mirror with the script.
enum Point { case left, right, ahead, none }

struct PlateShape: Shape {
    var left: CGFloat
    var right: CGFloat
    var top: CGFloat

    init(_ point: Point) {
        left = point == .left ? 1 : 0
        right = point == .right ? 1 : 0
        top = point == .ahead ? 1 : 0
    }

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { .init(left, .init(right, top)) }
        set { (left, right, top) = (newValue.first, newValue.second.first, newValue.second.second) }
    }

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        // Never deeper than the padding of the text: a tall plate keeps its words on the colour.
        let d = min(h * 0.28, w * 0.4, 24)
        let x0 = max(left, 0) * d, x1 = w - max(right, 0) * d, y0 = max(top, 0) * d
        let mid = (y0 + h) / 2
        let p = [
            CGPoint(x: x0, y: y0), CGPoint(x: (x0 + x1) / 2, y: 0), CGPoint(x: x1, y: y0),
            CGPoint(x: right > 0.01 ? w : x1, y: mid), CGPoint(x: x1, y: h), CGPoint(x: x0, y: h),
            CGPoint(x: left > 0.01 ? 0 : x0, y: mid),
        ]
        return roundedPath(p, 6)
    }
}

/// Polygon with rounded corners; points on a straight edge stay invisible.
private func roundedPath(_ p: [CGPoint], _ r: CGFloat) -> Path {
    var path = Path()
    for (i, c) in p.enumerated() {
        func toward(_ o: CGPoint) -> CGPoint {
            let d = hypot(o.x - c.x, o.y - c.y)
            if d == 0 { return c }
            let k = min(r, d / 2) / d
            return CGPoint(x: c.x + (o.x - c.x) * k, y: c.y + (o.y - c.y) * k)
        }
        let a = toward(p[(i + p.count - 1) % p.count])
        if i == 0 { path.move(to: a) } else { path.addLine(to: a) }
        path.addQuadCurve(to: toward(p[(i + 1) % p.count]), control: c)
    }
    path.closeSubpath()
    return path
}

/// Only for something that leads somewhere.
struct Plate<Content: View>: View {
    var point: Point = .right
    var fill: Tone = Sign.blaze
    var ink: Tone = Sign.onBlaze
    @ViewBuilder var content: Content
    @Environment(\.accessibilityReduceMotion) var still

    var body: some View {
        HStack(spacing: 12) { content }
            .foregroundStyle(ink.color)
            .padding(.leading, point == .left ? 30 : 16)
            .padding(.trailing, point == .right ? 30 : 16)
            .padding(.top, point == .ahead ? 24 : 10)
            .padding(.bottom, 10)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background {
                PlateShape(point).fill(fill.color)
                    .shadow(color: Sign.onBlaze.color.opacity(0.18), radius: 0, x: 0, y: 2)
            }
            .contentShape(PlateShape(point))
            .animation(still ? nil : .interpolatingSpring(stiffness: 380, damping: 24), value: point)
    }
}

// MARK: - Blazes

/// The mark of a kind of route. Shape first, colour second.
struct Blaze: View {
    let kind: Kind
    @ScaledMetric var size: CGFloat = 22

    var body: some View {
        Canvas { context, canvas in
            let s = canvas.width
            func bar(_ y: CGFloat) {
                context.fill(Path(roundedRect: CGRect(x: s * 0.1, y: y, width: s * 0.8, height: s * 0.22), cornerRadius: s * 0.07), with: .foreground)
            }
            func diamond(_ inset: CGFloat) -> Path {
                roundedPath([CGPoint(x: s / 2, y: inset), CGPoint(x: s - inset, y: s / 2), CGPoint(x: s / 2, y: s - inset), CGPoint(x: inset, y: s / 2)], s * 0.09)
            }
            switch kind {
            case .scenic: context.fill(diamond(0), with: .foreground)
            case .balanced: bar(s * 0.2); bar(s * 0.58)
            case .direct: bar(s * 0.39)
            case .round: context.stroke(diamond(s * 0.12), with: .foreground, lineWidth: s * 0.15)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A square map control or small action, 14 pt corners.
struct MapButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Sign.ink.color)
                .frame(minWidth: 48, minHeight: 48)
                .background {
                    RoundedRectangle(cornerRadius: 14).fill(Sign.sheet.color)
                        .shadow(color: Sign.onBlaze.color.opacity(0.18), radius: 0, x: 0, y: 2)
                }
        }
        .accessibilityLabel(text(label))
    }
}
