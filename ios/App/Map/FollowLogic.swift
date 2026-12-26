// The camera while following, the twin of map/FollowLogic.kt.
import Foundation

/// `slow` and `fast` are the zoom levels standing and at `top` m/s. `near` is the shortest distance from which
/// the camera looks at a turn; `turn` the change of direction below which the map does not turn.
struct Travel: Equatable {
    let slow, fast, top, tilt, near, turn: Double

    static let foot = Travel(slow: 17.4, fast: 17.4, top: 2, tilt: 30, near: 25, turn: 15)
    static let wheels = Travel(slow: 17.4, fast: 16.4, top: 8, tilt: 45, near: 45, turn: 7)
    static let car = Travel(slow: 17, fast: 15, top: 30, tilt: 55, near: 90, turn: 4)

    static func of(_ profile: Profile) -> Travel {
        switch profile {
        case .foot: foot
        case .car: car
        default: wheels
        }
    }
}

/// `zooms` false: leave the zoom as it is, it is the driver's.
struct Shot: Equatable {
    var zoom: Double
    var tilt: Double
    var bearing: Double
    var overview: Bool
    var zooms = true
}

/// This many seconds before the turn the camera changes to the view from above.
private let leadS = 9.0
private let standing = 0.7
/// Metres per point at zoom 0 on the equator, MapLibre with tiles of 512.
private let metersPerPoint = 78_271.5

/// Keeps speed, view and state, so that GPS noise makes nothing tremble.
final class FollowLogic {
    private var speed = 0.0
    private var last: Shot?
    private var step = -1
    /// The distance at which the view from above began; 0 = normal ride.
    private var since = 0.0

    /// `turnM` is the way to the turn `step`, nil without one worth looking at.
    /// `aheadPt` is the free height above the own position.
    func next(travel: Travel, speed rawSpeed: Double?, heading: Double, turnM rawTurn: Double?, step: Int, aheadPt: Double, lat: Double,
              tilted: Bool = true, headingUp: Bool = true, autoZoom: Bool = true) -> Shot {
        // Looking at a turn from above is a zoom of its own.
        let turnM = autoZoom ? rawTurn : nil
        speed += ((rawSpeed ?? 0) - speed) * (last == nil ? 1 : 0.3)
        let window = max(speed * leadS, travel.near)
        if step != self.step || turnM == nil { since = 0 }
        self.step = step
        // Once up it stays there: braking shrinks the window, and at its edge the distance jumps.
        if let turnM {
            if since > 0 {
                since = turnM <= since * 1.5 ? since : 0
            } else {
                since = turnM <= window ? max(turnM, travel.near) : 0
            }
        }
        let top = since > 0

        let normal = travel.slow + (travel.fast - travel.slow) * min(max(speed / travel.top, 0), 1)
        var zoom = normal
        if top, aheadPt > 0, let turnM {
            let metres = max(turnM, travel.near) * 1.25
            zoom = min(max(log2(metersPerPoint * cos(lat * .pi / 180) * aheadPt / metres), normal - 1), 18)
        }
        let old = last
        if let old, old.overview == top {
            // On the way to the turn only closer, else the picture pumps.
            if top { zoom = max(zoom, old.zoom) }
            if abs(zoom - old.zoom) < 0.2 { zoom = old.zoom }
        }
        let turned = old.map { speed >= standing && abs((heading - $0.bearing + 540).truncatingRemainder(dividingBy: 360) - 180) >= travel.turn } ?? true
        let bearing = !headingUp ? 0 : turned ? heading : old!.bearing
        let shot = Shot(zoom: zoom, tilt: top || !tilted ? 0 : travel.tilt, bearing: bearing, overview: top, zooms: autoZoom || old == nil)
        last = shot
        return shot
    }
}
