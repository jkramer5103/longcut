// The parts of the design language "Fingerpost": type, controls, marks and plates, the twin of ui/sign/.
import CoreText
import SwiftUI

extension Tone {
    var color: Color {
        Color(uiColor: UIColor { UIColor(hex: hex($0.userInterfaceStyle == .dark)) })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

// MARK: - Type

/// National Park at its size for the standard text setting, not yet scaled.
func parkFont(_ style: UIFont.TextStyle, _ weight: Int) -> UIFont {
    let base = UIFont.preferredFont(forTextStyle: style, compatibleWith: UITraitCollection(preferredContentSizeCategory: .large)).pointSize
    let descriptor = UIFontDescriptor(fontAttributes: [
        .name: "NationalPark-Regular",
        UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [0x77676874: weight],  // 'wght'
    ])
    return UIFont(descriptor: descriptor, size: base)
}

/// National Park, variable weight, growing with Dynamic Type.
private struct ParkFont: ViewModifier {
    @Environment(\.dynamicTypeSize) var size
    let style: UIFont.TextStyle
    let weight: Int

    func body(content: Content) -> some View {
        _ = size  // makes the view follow a change of the text size
        let font = UIFontMetrics(forTextStyle: style).scaledFont(for: parkFont(style, weight))
        return content.font(Font(font as CTFont))
    }
}

extension View {
    func park(_ style: UIFont.TextStyle = .body, _ weight: Int = 450) -> some View {
        modifier(ParkFont(style: style, weight: weight))
    }
}

/// One of our icons (Assets.xcassets/icons), tinted by the foreground style.
struct Icon: View {
    let name: String
    let size: CGFloat

    init(_ name: String, _ size: CGFloat = 24) {
        self.name = name
        self.size = size
    }

    var body: some View {
        Image(name).resizable().scaledToFit().frame(width: size, height: size).accessibilityHidden(true)
    }
}

// MARK: - Controls

extension Animation {
    /// Springs of the design language: plates swing, sheets and lists barely.
    static let plate = Animation.interpolatingSpring(stiffness: 380, damping: 24)
    static let sheet = Animation.interpolatingSpring(stiffness: 700, damping: 48)
}

/// Short hard shadow as of a board on a post.
private struct HardShadow: ViewModifier {
    @Environment(\.colorScheme) var scheme

    func body(content: Content) -> some View {
        content.shadow(color: Sign.onBlaze.color.opacity(scheme == .dark ? 0.5 : 0.18), radius: 0, x: 0, y: 2)
    }
}

extension View {
    func hardShadow() -> some View { modifier(HardShadow()) }
}

/// Everything that does not lead anywhere: outlined, no shadow. `danger` for deleting and ending.
struct PlainButton<Content: View>: View {
    var danger = false
    var filled = false
    let action: () -> Void
    @ViewBuilder var content: Content
    @Environment(\.isEnabled) var enabled

    var body: some View {
        let ink = danger ? Sign.rowan.color : Sign.ink.color
        Button(action: action) {
            HStack(spacing: 10) { content }
                .park(.headline, 600)
                .multilineTextAlignment(.center)
                .foregroundStyle(filled ? Sign.ground.color : ink)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .frame(minHeight: 52)
                .background(filled ? ink : Color.clear, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(ink, lineWidth: filled ? 0 : 2))
                .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.45)
    }
}

/// A square control on the map.
struct MapButton: View {
    let icon: String
    /// A string key.
    let label: String
    var size: CGFloat = 56
    var active = false
    var tint = Sign.ink
    var turn = 0.0
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Icon(icon, 26)
                .rotationEffect(.degrees(turn))
                .foregroundStyle(active ? Sign.ground.color : tint.color)
                .frame(width: size, height: size)
                .background {
                    RoundedRectangle(cornerRadius: 14).fill(active ? Sign.ink.color : Sign.sheet.color).hardShadow()
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(text(label))
    }
}

/// Icon button without a face, such as close or delete.
struct IconTap: View {
    let icon: String
    let label: String
    var tint = Sign.ink
    let action: () -> Void
    @Environment(\.isEnabled) var enabled

    var body: some View {
        Button(action: action) {
            Icon(icon, 26)
                .foregroundStyle(tint.color)
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(text(label))
    }
}

struct Option<T: Hashable>: Hashable {
    let value: T
    let label: String
    var icon: String? = nil
}

/// One of a few: a row of boards, the chosen one stands out dark.
/// `stacked` puts the icon above the word, `column` the boards below each other (large text).
struct BoardPicker<T: Hashable>: View {
    let options: [Option<T>]
    let selected: T
    var iconsOnly = false
    var stacked = false
    var column = false
    let select: (T) -> Void
    @Environment(\.accessibilityReduceMotion) var still

    var body: some View {
        let layout = column ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
        layout {
            ForEach(options, id: \.value) { board($0) }
        }
        .padding(4)
        .background(Sign.sheetHigh.color, in: RoundedRectangle(cornerRadius: 12))
        .animation(still ? nil : .sheet, value: selected)
    }

    private func board(_ o: Option<T>) -> some View {
        let on = o.value == selected
        let inner = stacked ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 6))
        return Button { select(o.value) } label: {
            inner {
                if let icon = o.icon { Icon(icon) }
                if !iconsOnly { Text(o.label).park(.headline, 600).multilineTextAlignment(.center) }
            }
            .foregroundStyle(on ? Sign.ground.color : Sign.ink.color)
            .frame(maxWidth: .infinity, minHeight: 48)
            .padding(.horizontal, 4)
            .background(on ? Sign.ink.color : Sign.sheetHigh.color, in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(o.label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// On or off: the small plate travels and points to "on".
struct SwitchMark: View {
    let on: Bool
    @Environment(\.accessibilityReduceMotion) var still

    var body: some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 9).fill(on ? Sign.ink.color : Sign.sheetHigh.color)
            PlateShape(left: on ? 0 : 1, right: on ? 1 : 0, corner: 4)
                .fill(on ? Sign.blaze.color : Sign.post.color)
                .frame(width: 24, height: 22)
                .offset(x: on ? 27 : 5)
        }
        .frame(width: 56, height: 32)
        .environment(\.layoutDirection, .leftToRight)
        .animation(still ? nil : .plate, value: on)
        .accessibilityHidden(true)
    }
}

/// The whole row switches.
struct SwitchRow: View {
    let label: String
    var detail: String? = nil
    @Binding var on: Bool

    var body: some View {
        Button { on.toggle() } label: {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).park(.headline, 700)
                    if let detail { Text(detail).park(.subheadline).foregroundStyle(Sign.post.color) }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                SwitchMark(on: on)
            }
            .foregroundStyle(Sign.ink.color)
            .padding(.vertical, 10)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(on ? "1" : "0")
    }
}

// MARK: - Plate

/// Where the pointed end goes. Left and right are directions, they do not mirror with the script.
enum Point { case left, right, ahead, none }

struct PlateShape: Shape {
    var left: CGFloat
    var right: CGFloat
    var top: CGFloat
    var corner: CGFloat = 6

    init(left: CGFloat, right: CGFloat, corner: CGFloat) {
        self.left = left
        self.right = right
        top = 0
        self.corner = corner
    }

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
        return roundedPath(p, corner)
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
                PlateShape(point).fill(fill.color).hardShadow()
            }
            .contentShape(PlateShape(point))
            .animation(still ? nil : .plate, value: point)
    }
}

/// A pressed plate gives way a little.
struct PlateStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.offset(y: configuration.isPressed ? 2 : 0).animation(.plate, value: configuration.isPressed)
    }
}

/// Choice of a route: a plate with its mark on the post, the chosen one is yellow and points on.
struct KindPlate<Content: View>: View {
    let kind: Kind
    let on: Bool
    @ViewBuilder var content: Content

    var body: some View {
        Plate(point: on ? .right : .none, fill: on ? Sign.blaze : Sign.sheetHigh, ink: on ? Sign.onBlaze : Sign.ink) {
            Blaze(kind: kind)
            content
        }
        .padding(.leading, 14)
    }
}

/// Plates fall onto the post one after the other and swing out.
private struct SwingIn: ViewModifier {
    let index: Int
    @State var hung = false
    @Environment(\.accessibilityReduceMotion) var still

    func body(content: Content) -> some View {
        let there = hung || still
        return content
            .opacity(there ? 1 : 0)
            .offset(y: there ? 0 : -28)
            .rotationEffect(.degrees(there ? 0 : -2.5), anchor: .leading)
            .onAppear {
                withAnimation(.plate.delay(Double(index) * 0.09)) { hung = true }
            }
    }
}

extension View {
    func swingIn(_ index: Int) -> some View { modifier(SwingIn(index: index)) }
}

// MARK: - Marks

private func diamondPath(_ s: CGFloat, inset: CGFloat) -> Path {
    roundedPath([CGPoint(x: s / 2, y: inset), CGPoint(x: s - inset, y: s / 2), CGPoint(x: s / 2, y: s - inset), CGPoint(x: inset, y: s / 2)], s * 0.09)
}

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
            switch kind {
            case .scenic: context.fill(diamondPath(s, inset: 0), with: .foreground)
            case .balanced: bar(s * 0.2); bar(s * 0.58)
            case .direct: bar(s * 0.39)
            // Round trip: open diamond, the way runs around.
            case .round: context.stroke(diamondPath(s, inset: s * 0.12), with: .foreground, lineWidth: s * 0.15)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Mark of a highlight; filled once one has been there.
struct HighlightMark: View {
    let passed: Bool
    var size: CGFloat = 20
    @Environment(\.accessibilityReduceMotion) var still

    var body: some View {
        ZStack {
            diamondPath(size, inset: 0).fill(Sign.blaze.color).opacity(passed ? 1 : 0)
            diamondPath(size, inset: size * 0.07).stroke(Sign.ink.color, lineWidth: 2)
        }
        .frame(width: size, height: size)
        .animation(still ? nil : .plate, value: passed)
        .accessibilityHidden(true)
    }
}

extension View {
    /// The post: a vertical bar behind the content, on which the plates hang.
    func post(x: CGFloat = 26, width: CGFloat = 8) -> some View {
        background(alignment: .leading) {
            RoundedRectangle(cornerRadius: 2).fill(Sign.post.color).frame(width: width).padding(.leading, x)
        }
    }
}

/// Plates below each other on the post.
struct PostColumn<Content: View>: View {
    var gap: CGFloat = 8
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: gap) { content }.padding(.vertical, 6).post()
    }
}

/// Waiting: three marks light up one after the other. Without motion they stand still.
struct Waiting: View {
    @Environment(\.accessibilityReduceMotion) var still

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.3, paused: still)) { time in
            let lit = still ? -1 : Int(time.date.timeIntervalSinceReferenceDate / 0.3) % 3
            Canvas { context, canvas in
                let d = canvas.height
                for i in 0..<3 {
                    let mark = diamondPath(d, inset: 1).offsetBy(dx: CGFloat(i) * (d + 4), dy: 0)
                    if i == lit { context.fill(mark, with: .color(Sign.blaze.color)) }
                    context.stroke(mark, with: .color(Sign.ink.color), lineWidth: 2)
                }
            }
        }
        .frame(width: 68, height: 20)
        .accessibilityRepresentation { ProgressView() }
    }
}

/// Progress bar; without `progress` a piece moves to and fro.
struct Bar: View {
    var progress: Double? = nil
    @Environment(\.accessibilityReduceMotion) var still

    var body: some View {
        TimelineView(.animation(paused: progress != nil || still)) { time in
            GeometryReader { box in
                let w = box.size.width * CGFloat(min(1, max(0, progress ?? 0.3)))
                // To and fro in 2.2 s.
                let t = CGFloat(time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.2) / 1.1)
                let x = progress == nil ? (box.size.width - w) * (t < 1 ? t : 2 - t) : 0
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2).fill(Sign.sheetHigh.color)
                    RoundedRectangle(cornerRadius: 2).fill(Sign.ink.color).frame(width: w).offset(x: x)
                }
            }
        }
        .frame(height: 6)
        .accessibilityRepresentation {
            if let progress { ProgressView(value: min(1, max(0, progress))) } else { ProgressView() }
        }
    }
}
