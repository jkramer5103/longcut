// The own position as a dot or as the chosen vehicle, the twin of map/Vehicles.kt.
import UIKit

func vehicleTone(_ v: VehicleColour) -> Tone {
    switch v {
    case .blue: Sign.water
    case .yellow: Sign.blaze
    case .green: Sign.moss
    case .red: Sign.rowan
    // The day ink in both modes.
    case .dark: Tone(light: Sign.ink.light, dark: Sign.ink.light)
    case .grey: Sign.post
    }
}

/// A soft shadow under whatever `draw` paints.
func shadowed(_ cg: CGContext, blur: CGFloat, alpha: CGFloat, _ draw: () -> Void) {
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: 1.5), blur: blur, color: UIColor(hex: 0x15181A).withAlphaComponent(alpha).cgColor)
    draw()
    cg.restoreGState()
}

private func picture(_ size: CGFloat, _ draw: (CGContext) -> Void) -> UIImage {
    UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { draw($0.cgContext) }
}

private func polygon(_ points: [(CGFloat, CGFloat)]) -> UIBezierPath {
    let path = UIBezierPath()
    for (i, p) in points.enumerated() {
        if i == 0 { path.move(to: CGPoint(x: p.0, y: p.1)) } else { path.addLine(to: CGPoint(x: p.0, y: p.1)) }
    }
    path.close()
    path.lineJoinStyle = .round
    return path
}

private func box(_ l: CGFloat, _ t: CGFloat, _ r: CGFloat, _ b: CGFloat, _ round: CGFloat) -> UIBezierPath {
    let rect = CGRect(x: l, y: t, width: r - l, height: b - t)
    return round > 0 ? UIBezierPath(roundedRect: rect, cornerRadius: round) : UIBezierPath(rect: rect)
}

private func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> UIBezierPath {
    UIBezierPath(ovalIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
}

private func fill(_ path: UIBezierPath, _ color: UIColor) {
    color.setFill()
    path.fill()
}

private func stroke(_ path: UIBezierPath, _ color: UIColor, _ width: CGFloat) {
    color.setStroke()
    path.lineWidth = width
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    path.stroke()
}

/// The own position as a dot; `direction` adds the chevron that points the way.
func meDot(direction: Bool, body: UIColor, dark: Bool) -> UIImage {
    picture(56) { cg in
        if direction {
            let tip = polygon([(28, 2), (40, 19), (28, 13), (16, 19)])
            fill(tip, body)
            stroke(tip, body, 2)
        }
        shadowed(cg, blur: 3, alpha: 0.25) { fill(circle(28, 28, 13), UIColor(hex: Sign.sheet.hex(dark))) }
        fill(circle(28, 28, 9.5), body)
    }
}

/// The marker of a driver, seen from above and pointing up: the map turns it with the direction and lays it flat.
/// All shapes are this project's own, no maker's design.
func vehicleImage(_ vehicle: Vehicle, _ colour: VehicleColour, dark isDark: Bool) -> UIImage {
    let hex = vehicleTone(colour).hex(isDark)
    let body = UIColor(hex: hex)
    if vehicle == .arrow { return meDot(direction: true, body: body, dark: isDark) }
    let rim = UIColor(hex: Sign.sheet.light)
    let dark = UIColor(hex: Sign.ink.light)
    let glass = UIColor(hex: blend(Sign.water.light, Sign.sheet.light, 0.7))
    let shade = UIColor(hex: blend(hex, Sign.ink.light, 0.3))
    return picture(66) { cg in
        // Drawn in a square of 60; the margin keeps rim and shadow whole.
        cg.translateBy(x: 3, y: 3)
        /// Light rim and shadow first, then the body: it stays readable on light and on dark maps.
        func hull(_ path: UIBezierPath, _ color: UIColor) {
            shadowed(cg, blur: 6, alpha: 0.45) {
                fill(path, rim)
                stroke(path, rim, 5)
            }
            fill(path, color)
        }
        func wheels(_ front: CGFloat, _ back: CGFloat, _ x: CGFloat = 15) {
            for y in [front, back] {
                for l in [x, 60 - x - 4] { fill(box(l, y, l + 4, y + 9, 1.5), dark) }
            }
        }
        switch vehicle {
        case .city:
            wheels(16, 36)
            hull(box(18, 11, 42, 50, 11), body)
            fill(polygon([(22, 24), (38, 24), (36, 18), (24, 18)]), glass)
            fill(box(21.5, 25.5, 38.5, 40, 4), shade)
            fill(box(23, 41.5, 37, 45.5, 2), glass)
        case .estate:
            wheels(12, 39)
            hull(box(18, 5, 42, 55, 8), body)
            fill(polygon([(21.5, 23), (38.5, 23), (36, 17), (24, 17)]), glass)
            fill(box(21.5, 24.5, 38.5, 46, 3), shade)
            for x in [CGFloat(24), 34] { fill(box(x, 27, x + 2, 44, 1), rim) }
            fill(box(23, 47.5, 37, 50.5, 1.5), glass)
        case .sport:
            wheels(13, 37, 14)
            hull(polygon([(25, 5), (35, 5), (40, 12), (41, 25), (39, 32), (44, 40), (43, 53), (17, 53), (16, 40), (21, 32), (19, 25), (20, 12)]), body)
            fill(polygon([(23, 32), (37, 32), (34, 24), (26, 24)]), glass)
            fill(box(24, 33, 36, 40, 3), shade)
            fill(polygon([(25, 41), (35, 41), (37, 45), (23, 45)]), glass)
            fill(box(17.5, 48, 42.5, 52, 1.5), dark)
        case .van:
            wheels(11, 40, 14)
            hull(box(17, 6, 43, 54, 6), body)
            fill(box(21, 10, 39, 16, 2), glass)
            // The pop-up roof and its hatch are what make it a camper.
            fill(box(21, 20, 39, 42, 3), rim)
            fill(box(24, 23, 36, 31, 1.5), dark)
            fill(box(29.5, 23, 30.5, 31, 0), glass)
            fill(box(26, 45, 34, 50, 1.5), shade)
        case .snail:
            let foot = UIColor(hex: blend(Sign.blaze.light, Sign.sheet.light, 0.55))
            for x in [CGFloat(-1), 1] {
                let feeler = UIBezierPath()
                feeler.move(to: CGPoint(x: 30 + 3 * x, y: 14))
                feeler.addLine(to: CGPoint(x: 30 + 9 * x, y: 5))
                stroke(feeler, rim, 5)
                stroke(feeler, dark, 2)
                fill(circle(30 + 9 * x, 5, 2.6), dark)
            }
            hull(box(23, 10, 37, 56, 7), foot)
            shadowed(cg, blur: 6, alpha: 0.45) { fill(circle(30, 36, 16), rim) }
            fill(circle(30, 36, 14), body)
            // The shell's spiral, from the inside out; degrees clockwise from three o'clock.
            func arc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ from: CGFloat, _ sweep: CGFloat) {
                stroke(UIBezierPath(arcCenter: CGPoint(x: x, y: y), radius: r, startAngle: from * .pi / 180,
                                    endAngle: (from + sweep) * .pi / 180, clockwise: true), rim, 2.2)
            }
            arc(30, 36, 9, 90, 270)
            arc(32, 34, 7, 0, 180)
            arc(30, 35, 5, 180, 200)
        case .arrow:
            break
        }
    }
}
