// The sizes and places behind the map, the pure part of ui/space/SpaceView.kt and Egg.kt.
import Foundation

let LIGHT_YEAR_KM = 9.4607e12
private let AU = 149.6e6
let EARTH_R = 6371.0
let MOON_D = 384_400.0

/// Decimal logarithm of the picture width in kilometres: start and end.
let SPACE_FROM = log10(30_000.0)
let SPACE_TO = 24.4

/// Years on foot at 5 km/h, without a break.
func walkingYears(_ km: Double) -> Double { km / 5.0 / 8766.0 }

/// Place in space in kilometres, the Earth at the origin, the Sun one AU to its right. Colours are ARGB.
struct SpaceBody {
    /// String key; nil = `proper` stays as it is.
    var key: String? = nil
    var proper = ""
    let x: Double
    let y: Double
    let radius: Double
    let color: UInt32
    var dot = 3.0
}

private func orbiting(_ key: String?, _ proper: String, _ cx: Double, _ d: Double, _ deg: Double, _ radius: Double, _ color: UInt32, _ dot: Double = 3) -> SpaceBody {
    SpaceBody(key: key, proper: proper, x: cx + d * cos(deg * .pi / 180), y: -d * sin(deg * .pi / 180), radius: radius, color: color, dot: dot)
}

/// Orbit in AU, radius in km.
struct Planet {
    let key: String
    let au: Double
    let radius: Double
    let color: UInt32
    let angle: Double
}

let PLANETS = [
    Planet(key: "space_mercury", au: 0.39, radius: 2440, color: 0xFFB7A894, angle: 310),
    Planet(key: "space_venus", au: 0.72, radius: 6052, color: 0xFFE6C78A, angle: 100),
    Planet(key: "space_mars", au: 1.52, radius: 3390, color: 0xFFD9774F, angle: 40),
    Planet(key: "space_jupiter", au: 5.2, radius: 69911, color: 0xFFD8B48C, angle: 205),
    Planet(key: "space_saturn", au: 9.54, radius: 58232, color: 0xFFE3CE97, angle: 330),
    Planet(key: "space_uranus", au: 19.2, radius: 25362, color: 0xFF9AD7D9, angle: 130),
    Planet(key: "space_neptune", au: 30.07, radius: 24622, color: 0xFF6E8FE0, angle: 70),
]

let SUN_X = AU
let GALAXY_X = AU + 26_000 * LIGHT_YEAR_KM * cos(0.8)
let GALAXY_Y = -26_000 * LIGHT_YEAR_KM * sin(0.8)

/// The Moon first: the only one that circles the Earth.
let SPACE_BODIES: [SpaceBody] = {
    var all = [orbiting("space_moon", "", 0, MOON_D, 115, 1737, 0xFFCFCFCF)]
    all.append(SpaceBody(key: "space_sun", x: AU, y: 0, radius: 696_000, color: 0xFFFFD34D, dot: 6))
    for p in PLANETS { all.append(orbiting(p.key, "", AU, p.au * AU, p.angle, p.radius, p.color)) }
    let stars: [(String, Double, Double)] = [("Proxima Centauri", 4.24, 200), ("Sirius", 8.6, 320), ("Wolf 359", 7.9, 95), ("Vega", 25, 40), ("Arcturus", 37, 150)]
    for (name, ly, deg) in stars { all.append(orbiting(nil, name, AU, ly * LIGHT_YEAR_KM, deg, 7e5, 0xFFFFFFFF, 2.5)) }
    all.append(SpaceBody(key: "space_milkyway", x: GALAXY_X, y: GALAXY_Y, radius: 1, color: 0xFFFFFFFF, dot: 0))
    all.append(orbiting("space_lmc", "", AU, 163_000 * LIGHT_YEAR_KM, 250, 7_000 * LIGHT_YEAR_KM, 0xFFB9C8FF, 3))
    all.append(orbiting("space_andromeda", "", AU, 2.5e6 * LIGHT_YEAR_KM, 25, 110_000 * LIGHT_YEAR_KM, 0xFFCBB8FF, 4))
    all.append(orbiting("space_virgo", "", AU, 54e6 * LIGHT_YEAR_KM, 140, 4e6 * LIGHT_YEAR_KM, 0xFFFFC8B0, 5))
    return all
}()

/// Rough outlines (latitude, longitude) for the globe; more is not seen at that size.
let LAND: [[Double]] = [
    [35, -6, 37, 10, 31, 32, 12, 43, 11, 51, -5, 39, -34, 20, -17, 12, 4, 9, 5, -8, 15, -17, 28, -13],
    [36, -9, 44, -9, 49, -4, 54, 8, 58, 6, 71, 25, 68, 60, 76, 105, 66, 180, 52, 140, 38, 122, 21, 108, 8, 105, 22, 90, 8, 77, 25, 62, 13, 45, 30, 33, 37, 27, 40, 0],
    [70, -165, 72, -95, 60, -65, 47, -53, 30, -81, 18, -88, 9, -80, 16, -97, 33, -118, 48, -125, 60, -145],
    [11, -72, 5, -52, -8, -35, -23, -42, -54, -68, -18, -71, -5, -81, 8, -78],
    [-12, 131, -11, 142, -28, 153, -38, 146, -32, 116, -20, 119],
    [83, -35, 76, -18, 60, -44, 70, -52, 78, -70],
]

/// The same sky on every visit.
private struct Seeded {
    var state: UInt64
    /// 0 until 1.
    mutating func next() -> Double {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53)
    }
}

struct Spark {
    let x: Double
    let y: Double
}

/// Background stars as shares of the picture.
let SPACE_FIELD: [Spark] = {
    var r = Seeded(state: 7)
    return (0..<160).map { _ in Spark(x: r.next(), y: r.next()) }
}()

struct Dust {
    let points: [Spark]
    let color: UInt32
    /// Diameter in points.
    let size: Double
}

/// Barred spiral in the unit circle, reckoned once: core, bar, two main and two side arms, field between them.
let GALAXY: [Dust] = {
    var r = Seeded(state: 11)
    func spread(_ width: Double) -> Double { (r.next() + r.next() + r.next() - 1.5) * width }
    func polar(_ radius: Double, _ a: Double) -> Spark { Spark(x: radius * cos(a), y: radius * sin(a)) }
    // The bar stands about 27 degrees beside the line from the centre to the Sun (which is at π − 0.8).
    let bar = Double.pi - 0.8 - 0.47
    let along = polar(1, bar)
    let across = polar(1, bar + .pi / 2)
    func arm(_ turn: Double, _ n: Int, _ width: Double) -> [Spark] {
        (0..<n).map { _ in
            // Logarithmic spiral with about 12 degrees of pitch, thinner outside.
            let t = pow(r.next(), 1.3)
            let radius = 0.27 * pow(3.6, t)
            let p = polar(radius, bar + turn + log(radius / 0.27) / 0.22)
            return Spark(x: p.x + spread(width), y: p.y + spread(width))
        }
    }
    let field = (0..<500).map { _ -> Spark in
        let radius = r.next().squareRoot()
        return polar(radius, r.next() * 2 * .pi)
    }
    let main = arm(0, 700, 0.09) + arm(.pi, 700, 0.09)
    let side = arm(.pi / 2, 300, 0.07) + arm(3 * .pi / 2, 300, 0.07)
    let barred = (0..<500).map { _ -> Spark in
        let a = spread(0.2), b = spread(0.055)
        return Spark(x: along.x * a + across.x * b, y: along.y * a + across.y * b)
    }
    let core = (0..<250).map { _ in Spark(x: spread(0.09), y: spread(0.09)) }
    return [
        Dust(points: field, color: 0x44D9D4FF, size: 1.6),
        Dust(points: main, color: 0xAAC9D4FF, size: 2),
        Dust(points: side, color: 0x77D9D4FF, size: 1.7),
        Dust(points: barred, color: 0xCCFFE3A8, size: 2.2),
        Dust(points: core, color: 0xDDFFF6DC, size: 2.4),
    ]
}()

/// Straight down onto the globe centred at `at`: points of the back move to the rim. As shares of the radius, y down.
func globePoint(_ at: LatLon, _ lat: Double, _ lon: Double) -> Spark {
    let p = lat * .pi / 180
    let l = (lon - at[1]) * .pi / 180
    let p0 = at[0] * .pi / 180
    var x = cos(p) * sin(l)
    var y = cos(p0) * sin(p) - sin(p0) * cos(p) * cos(l)
    if sin(p0) * sin(p) + cos(p0) * cos(p) * cos(l) < 0 {
        let d = max(hypot(x, y), 1e-6)
        x /= d
        y /= d
    }
    return Spark(x: x, y: -y)
}

/// 0 before `a`, 1 after `b`, soft in between.
func ramp(_ v: Double, _ a: Double, _ b: Double) -> Double {
    let t = min(1, max(0, (v - a) / (b - a)))
    return t * t * (3 - 2 * t)
}

/// The middle moves with the scale `e`: Earth, then Sun, then Milky Way, then us again.
func spaceCentre(_ e: Double) -> Spark {
    let sun = ramp(e, 7, 8.8)
    let galaxy = ramp(e, 16.4, 17.6) * (1 - ramp(e, 19.4, 20.6))
    return Spark(x: AU * sun + (GALAXY_X - AU) * galaxy, y: GALAXY_Y * galaxy)
}
