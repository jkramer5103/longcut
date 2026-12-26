// Shape of a way and the one question about it, the twin of ui/walk/Common.kt.
import SwiftUI

/// The shape of a way, coloured by beauty. Decoration only, the words beside it say what counts.
struct RouteShape: View {
    let route: Route

    var body: some View {
        Canvas { context, size in
            let line = route.line
            if line.count < 2 { return }
            let k = cos(line[0][0] * .pi / 180)
            let xs = line.map { $0[1] * k }, ys = line.map { $0[0] }
            let x0 = xs.min()!, x1 = xs.max()!, y0 = ys.min()!, y1 = ys.max()!
            let pad = 4.0
            let s = min((size.width - 2 * pad) / max(x1 - x0, 1e-6), (size.height - 2 * pad) / max(y1 - y0, 1e-6))
            let dx = (size.width - (x1 - x0) * s) / 2, dy = (size.height - (y1 - y0) * s) / 2
            func at(_ p: LatLon) -> CGPoint { CGPoint(x: dx + (p[1] * k - x0) * s, y: dy + (y1 - p[0]) * s) }
            let marks = running(line)
            for (n, seg) in route.segs.enumerated() {
                let next = n + 1 < route.segs.count ? route.segs[n + 1].i : line.count - 1
                guard seg.i >= 0, seg.i < line.count, next >= 0, next < line.count else { continue }
                let points = cut(line, marks, marks[seg.i], marks[next])
                if points.count < 2 { continue }
                var path = Path()
                path.move(to: at(points[0]))
                for p in points.dropFirst() { path.addLine(to: at(p)) }
                context.stroke(path, with: .color(beautyTone(seg.beauty).color),
                               style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            }
        }
        .accessibilityHidden(true)
    }
}

/// What is shared on the whole way: the cut ends dashed, the rest solid.
struct TrimPreview: View {
    let full: [LatLon]
    let shared: [LatLon]

    var body: some View {
        Canvas { context, size in
            if full.count < 2 || shared.count < 2 { return }
            let pad: CGFloat = 12
            // Fitted together, so both lie in the same picture.
            let p = fitLine(full + shared, Double(size.width - 2 * pad), Double(size.height - 2 * pad))
                .map { CGPoint(x: CGFloat($0.x) + pad, y: CGFloat($0.y) + pad) }
            var all = Path(), kept = Path()
            all.addLines(Array(p[0..<full.count]))
            kept.addLines(Array(p[full.count...]))
            context.stroke(all, with: .color(Sign.post.color), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [4, 6]))
            context.stroke(kept, with: .color(Sign.ink.color), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            dot(context, p[full.count], 8, Sign.ink.color)
            dot(context, p[full.count], 4, Sign.ground.color)
            dot(context, p[p.count - 1], 8, Sign.ink.color)
        }
    }

    private func dot(_ context: GraphicsContext, _ at: CGPoint, _ r: CGFloat, _ color: Color) {
        context.fill(Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: 2 * r, height: 2 * r)), with: .color(color))
    }
}

/// The one question: two large answers, to be changed at any time.
struct Rating: View {
    let liked: Bool?
    let rate: (Bool) -> Void

    var body: some View {
        HStack(spacing: 8) {
            answer(true, "ic_like", "walk_yes")
            answer(false, "ic_dislike", "walk_no")
        }
    }

    private func answer(_ value: Bool, _ icon: String, _ label: String) -> some View {
        let on = liked == value
        return Button { rate(value) } label: {
            VStack(spacing: 4) {
                Icon(icon, 28)
                Text(text(label)).park(.headline, 700).multilineTextAlignment(.center)
            }
            .foregroundStyle(on ? Sign.ground.color : Sign.ink.color)
            .padding(.vertical, 12)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(on ? Sign.ink.color : Sign.sheetHigh.color, in: RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier(value ? "rate.yes" : "rate.no")
    }
}

/// A highlight one passed.
struct PassedRow: View {
    let poi: RoutePoi

    var body: some View {
        HStack(spacing: 14) {
            Icon(placeIcon(poi.kind))
            Text(poi.name).park()
        }
        .accessibilityElement(children: .combine)
    }
}
