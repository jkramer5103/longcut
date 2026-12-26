// Behind the map, the twin of ui/space/SpaceView.kt: Earth, Moon, planets, stars, Milky Way, galaxies.
// Distances to scale, the scale logarithmic; whoever pulls back in is on the map again.
import SwiftUI

private let paper = Tone(light: 0xE8E6DF, dark: 0xE8E6DF).color

/// Two digits suffice: "480K km" instead of "475,468 km".
func compact(_ v: Double) -> String {
    v.formatted(.number.notation(.compactName).precision(.significantDigits(1...2)).locale(appLocale))
}

private func argb(_ v: UInt32) -> Color {
    Color(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255,
          opacity: Double(v >> 24) / 255)
}

struct SpacePage: View {
    let model: AppModel
    let at: LatLon
    @State private var scale = SPACE_FROM
    @State private var pinched: CGFloat = 1
    @State private var left = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ZStack {
            argb(0xFF0B0E12).ignoresSafeArea()
            SpaceCanvas(e: scale, at: at)
        }
        .contentShape(Rectangle())
        .gesture(pinch)
        .overlay(alignment: .topLeading) {
            MapButton(icon: "ic_back", label: "space_close") { back() }.padding(12)
        }
        .overlay(alignment: .bottomTrailing) { zoomButtons }
        .toolbar(.hidden, for: .navigationBar)
        // Space is dark whatever the appearance; dark status text would vanish on it.
        .statusBarHidden()
    }

    private var zoomButtons: some View {
        HStack(spacing: 12) {
            MapButton(icon: "ic_zoom_out", label: "space_out") { to(min(scale + 1.2, SPACE_TO)) }
            MapButton(icon: "ic_zoom_in", label: "space_in") {
                if scale <= SPACE_FROM + 0.05 { back() } else { to(max(scale - 1.2, SPACE_FROM)) }
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 84)
    }

    /// Two fingers move logarithmically, else the way to the Milky Way would be endless.
    private var pinch: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let zoom = value.magnification / pinched
                pinched = value.magnification
                let next = scale - Double(log(zoom)) * 2.2
                if next < SPACE_FROM - 0.25 { back() } else { scale = min(next, SPACE_TO) }
            }
            .onEnded { _ in pinched = 1 }
    }

    private func to(_ target: Double) {
        withAnimation(still ? nil : .easeInOut(duration: 0.6)) { scale = target }
    }

    /// Once: a pinch goes on reporting after the page was left.
    private func back() {
        if left { return }
        left = true
        model.back()
    }
}

/// Redrawn only while the scale changes.
private struct SpaceCanvas: View, Animatable {
    var e: Double
    let at: LatLon

    var animatableData: Double {
        get { e }
        set { e = newValue }
    }

    private var caption: String {
        let span = pow(10, e)
        let across: String
        if span >= 1e11 {
            across = text("space_ly", compact(span / LIGHT_YEAR_KM))
        } else {
            let miles = smallImperial(appLocale) != nil
            across = text(miles ? "unit_mi" : "unit_km", compact(miles ? span / 1.609344 : span))
        }
        return text("space_scale", across)
    }

    var body: some View {
        let said = caption
        Canvas { context, size in draw(context, size) }
            .accessibilityElement()
            .accessibilityLabel(said)
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading) {
                    Text(said).park(.headline, 700).foregroundStyle(paper)
                    Text(text("space_note")).park(.footnote).foregroundStyle(paper.opacity(0.65))
                }
                .padding(16)
            }
    }

    private func disc(_ p: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)) }

    private func draw(_ context: GraphicsContext, _ size: CGSize) {
        let px = size.width / CGFloat(pow(10, e))
        let centre = spaceCentre(e)
        func screen(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: size.width / 2 + CGFloat(x - centre.x) * px, y: size.height / 2 + CGFloat(y - centre.y) * px)
        }
        for (i, s) in SPACE_FIELD.enumerated() {
            let p = CGPoint(x: s.x * size.width, y: s.y * size.height)
            context.fill(disc(p, 0.5 + CGFloat(i % 3) * 0.3), with: .color(.white.opacity(0.12 + Double(i % 5) * 0.06)))
        }

        let far = size.width * 4
        func ring(_ x: Double, _ r: Double, _ color: Color) {
            let pr = CGFloat(r) * px
            if pr >= 6 && pr <= far { context.stroke(disc(screen(x, 0), pr), with: .color(color), lineWidth: 1) }
        }
        let orbit = argb(0x33FFFFFF)
        ring(0, MOON_D, orbit)
        ring(SUN_X, SUN_X, orbit)
        for p in PLANETS { ring(SUN_X, p.au * SUN_X, orbit) }
        ring(SUN_X, 46.5e9 * LIGHT_YEAR_KM, argb(0x88B9C8FF))

        milkyWay(context, screen(GALAXY_X, GALAXY_Y), CGFloat(50_000 * LIGHT_YEAR_KM) * px, far)

        var taken: [CGRect] = []
        func name(_ words: String, _ p: CGPoint, _ gap: CGFloat) {
            let label = context.resolve(Text(words).font(.caption.weight(.semibold)).foregroundColor(paper))
            let box = label.measure(in: size)
            // Right of the point, else left of it.
            let fits = [gap + 4, -gap - 4 - box.width].map { CGRect(x: p.x + $0, y: p.y - box.height / 2, width: box.width, height: box.height) }
                .first { b in b.minX >= 0 && b.maxX <= size.width && b.minY >= 0 && b.maxY <= size.height && !taken.contains { $0.intersects(b) } }
            guard let fits else { return }
            taken.append(fits)
            context.draw(label, in: fits)
        }

        // The Sun stays marked until the Milky Way shrinks again: "you are here".
        let sunShown = e >= 6 && e <= 19.6
        // Its point is not written over (the Earth's name gives way).
        if sunShown {
            let sun = screen(SUN_X, 0)
            taken.append(CGRect(x: sun.x - 6, y: sun.y - 6, width: 12, height: 12))
        }

        // The Earth, as long as it can be seen as a globe.
        let here = screen(0, 0)
        let er = CGFloat(EARTH_R) * px
        if er > 4 {
            globe(context, here, er)
        } else if e < 10 {
            context.fill(disc(here, 3), with: .color(argb(0xFF5DA9E9)))
        }
        // Beyond the stars the point in the middle is not the Earth any more.
        if e < 10 { name(text("space_earth"), here, min(max(er, 3), size.width / 3)) }

        for (i, b) in SPACE_BODIES.enumerated() {
            let p = screen(b.x, b.y)
            // What still sticks to its parent gets no point of its own.
            let away = CGFloat(hypot(b.x - (i == 0 ? 0 : SUN_X), b.y)) * px
            let galaxy = b.key == "space_milkyway"
            let visible = galaxy ? e >= 17.2 && e <= 19.6 : away > 14 && away < far
            if !visible && !(b.key == "space_sun" && sunShown) { continue }
            let r = max(min(CGFloat(b.radius) * px, size.width), CGFloat(b.dot))
            if b.dot > 0 { context.fill(disc(p, r), with: .color(argb(b.color))) }
            let words = b.key.map { text($0) } ?? b.proper
            if !galaxy {
                name(words, p, r)
            } else {
                // Above the disc: on the bright core the light text cannot be read.
                let top = CGPoint(x: p.x, y: max(p.y - CGFloat(50_000 * LIGHT_YEAR_KM) * px, 64))
                let width = context.resolve(Text(words).font(.caption.weight(.semibold))).measure(in: size).width
                name(words, top, -width / 2 - 4)
            }
        }
        if e > 22.5 {
            let p = screen(SUN_X, -46.5e9 * LIGHT_YEAR_KM)
            name(text("space_universe"), CGPoint(x: p.x - 60, y: p.y + 16), 0)
        }
    }

    /// 50,000 light years of radius.
    private func milkyWay(_ context: GraphicsContext, _ mid: CGPoint, _ r: CGFloat, _ far: CGFloat) {
        if r <= 3 || r >= far { return }
        // A faint disc underneath, or the arms read as loose dots.
        let faint = Gradient(colors: [argb(0x40A9B4F0), argb(0x1CA9B4F0), .clear])
        context.fill(disc(mid, r), with: .radialGradient(faint, center: mid, startRadius: 0, endRadius: r))
        let core = Gradient(colors: [argb(0xFFFFF1C9), argb(0x66E8C98A), .clear])
        context.fill(disc(mid, r * 0.3), with: .radialGradient(core, center: mid, startRadius: 0, endRadius: r * 0.3))
        for dust in GALAXY {
            var all = Path()
            let d = CGFloat(dust.size)
            for s in dust.points {
                all.addEllipse(in: CGRect(x: mid.x + CGFloat(s.x) * r - d / 2, y: mid.y + CGFloat(s.y) * r - d / 2, width: d, height: d))
            }
            context.fill(all, with: .color(argb(dust.color)))
        }
    }

    private func globe(_ context: GraphicsContext, _ here: CGPoint, _ r: CGFloat) {
        context.fill(disc(here, r), with: .color(argb(0xFF2E6C8E)))
        var clipped = context
        clipped.clip(to: disc(here, r))
        for land in LAND {
            var path = Path()
            // Long edges in pieces, so that they follow the curve.
            for i in stride(from: 0, to: land.count, by: 2) {
                let j = (i + 2) % land.count
                var dl = land[j + 1] - land[i + 1]
                if dl > 180 { dl -= 360 } else if dl < -180 { dl += 360 }
                for k in 0...4 {
                    let s = globePoint(at, land[i] + (land[j] - land[i]) * Double(k) / 5, land[i + 1] + dl * Double(k) / 5)
                    let p = CGPoint(x: here.x + CGFloat(s.x) * r, y: here.y + CGFloat(s.y) * r)
                    if i == 0 && k == 0 { path.move(to: p) } else { path.addLine(to: p) }
                }
            }
            clipped.fill(path, with: .color(argb(0xFF5E8C4E)))
        }
        // Where the map was.
        context.fill(disc(here, 4), with: .color(argb(0xFFF2C230)))
    }
}
