// The picture of the product, the twin of ui/welcome/WayArt.kt: coast, lanes, a pale straight way and the winding beautiful one.
import SwiftUI

/// `walked` is the share of the beautiful way that is drawn; it grows when the page appears.
struct WayArt: View {
    let walked: Double
    @State private var shown = 0.0
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        WayCanvas(t: still ? walked : shown)
            .clipShape(RoundedRectangle(cornerRadius: 28))
            .accessibilityHidden(true)
            .onAppear { grow() }
            .onChange(of: walked) { grow() }
    }

    private func grow() {
        withAnimation(.easeInOut(duration: 0.9)) { shown = walked }
    }
}

private struct WayCanvas: View, Animatable {
    var t: Double
    @Environment(\.colorScheme) private var scheme

    var animatableData: Double {
        get { t }
        set { t = newValue }
    }

    var body: some View {
        Canvas { context, size in draw(context, size) }
    }

    /// Fixed as on the map: water stays blue and the park green.
    private func colour(_ light: UInt32, _ dark: UInt32) -> Color { Tone(light: scheme == .dark ? dark : light, dark: dark).color }

    private func draw(_ context: GraphicsContext, _ size: CGSize) {
        let w = size.width, h = size.height
        // Coordinates as shares, so that the picture fits every format.
        func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * w, y: y * h) }
        func curve(_ x: Double, _ y: Double, _ p: [Double]) -> Path {
            var path = Path()
            path.move(to: at(x, y))
            for i in stride(from: 0, to: p.count, by: 6) {
                path.addCurve(to: at(p[i + 4], p[i + 5]), control1: at(p[i], p[i + 1]), control2: at(p[i + 2], p[i + 3]))
            }
            return path
        }
        func line(_ path: Path, _ color: Color, _ width: CGFloat) {
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        }
        func dot(_ p: CGPoint, _ r: CGFloat, _ color: Color) {
            context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)), with: .color(color))
        }

        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Sign.sheetHigh.color))

        // Parks with trees
        let green = colour(0xC9E5B9, 0x213B29)
        context.fill(curve(0.06, 0.20, [0.05, 0.05, 0.24, 0.07, 0.27, 0.17, 0.31, 0.30, 0.25, 0.38, 0.15, 0.35, 0.07, 0.33, 0.07, 0.28, 0.06, 0.20]), with: .color(green))
        context.fill(curve(0.40, 0.49, [0.42, 0.40, 0.58, 0.40, 0.60, 0.48, 0.62, 0.60, 0.52, 0.63, 0.46, 0.59, 0.40, 0.57, 0.39, 0.54, 0.40, 0.49]), with: .color(green))
        let trees: [(Double, Double)] = [(0.12, 0.17), (0.19, 0.14), (0.17, 0.25), (0.23, 0.28), (0.12, 0.29), (0.46, 0.48), (0.52, 0.53), (0.54, 0.46)]
        for (x, y) in trees { dot(at(x, y), 0.022 * min(w, h), colour(0x86B878, 0x3F6B48)) }

        // Lanes
        let street = Sign.sheet.color
        line(curve(-0.05, 0.56, [0.25, 0.50, 0.35, 0.62, 0.62, 0.66]), street, 5)
        line(curve(0.34, -0.05, [0.30, 0.30, 0.44, 0.55, 0.36, 1.05]), street, 5)
        line(curve(-0.05, 0.82, [0.20, 0.78, 0.45, 0.92, 0.60, 0.80]), street, 5)
        line(curve(0.62, -0.05, [0.58, 0.20, 0.70, 0.30, 1.05, 0.24]), street, 5)

        // Sea with coastline and two waves
        let coast = curve(1.05, 0.36, [0.86, 0.38, 0.92, 0.55, 0.79, 0.63, 0.66, 0.71, 0.80, 0.86, 0.58, 1.05])
        var sea = coast
        sea.addLine(to: at(1.05, 1.05))
        sea.closeSubpath()
        context.fill(sea, with: .color(colour(0xB5DDEC, 0x12394B)))
        line(coast, colour(0xF0DCAC, 0x6B5E43), 6)
        let waves: [(Double, Double)] = [(0.83, 0.74), (0.76, 0.90)]
        for (x, y) in waves {
            let wave = curve(x, y, [x + 0.02, y - 0.025, x + 0.04, y - 0.025, x + 0.06, y, x + 0.08, y + 0.025, x + 0.10, y + 0.025, x + 0.12, y])
            line(wave, colour(0x5E9FB8, 0x4E8BA3), 3)
        }

        // The short way
        line(curve(0.14, 0.84, [0.36, 0.62, 0.60, 0.39, 0.82, 0.17]), Sign.post.color.opacity(0.6), 4)

        // The beautiful way: first past the park, then along the coast
        let scenic = curve(0.14, 0.84, [
            0.04, 0.62, 0.12, 0.46, 0.28, 0.42,
            0.46, 0.37, 0.34, 0.70, 0.55, 0.77,
            0.74, 0.83, 0.66, 0.58, 0.80, 0.52,
            0.97, 0.43, 0.66, 0.34, 0.82, 0.17,
        ])
        let part = scenic.trimmedPath(from: 0, to: min(1, max(0, t)))
        line(part, Sign.onBlaze.color, 14)
        line(part, Sign.blaze.color, 8)

        let from = at(0.14, 0.84), to = at(0.82, 0.17)
        dot(from, 11, Sign.onBlaze.color)
        dot(from, 7, Sign.water.color)
        dot(to, 14, Sign.onBlaze.color)
        dot(to, 10, Sign.blaze.color)
        dot(to, 4, Sign.onBlaze.color)
    }
}
