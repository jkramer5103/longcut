// The twin of live/CameraAlerts.kt.
import Foundation

enum CameraKind: Sendable { case fixed, average }
enum CameraDirection: Sendable { case both, forward, backward }
enum AlertStage: CaseIterable, Sendable { case early, near, passed }

/// `routeM` is the place on the route, for section control its beginning with `endM` as end. `limitKmh` 0 = unknown.
struct CameraPoint: Equatable, Sendable {
    var id: String
    var routeM: Double
    var limitKmh: Int
    var kind: CameraKind
    var direction: CameraDirection
    var endM: Double? = nil
}

struct CameraAlert: Equatable, Sendable {
    var camera: CameraPoint
    var distanceM: Double
    var stage: AlertStage
    var speeding: Bool
    var playTone: Bool
    /// Average since entering, only inside a section.
    var averageKmh: Double? = nil
}

private let PASSED_M = 150.0

/// Belongs to one drive; `reset` on a new route.
final class CameraAlerts {
    private var played: [String: Set<AlertStage>] = [:]
    private var entered: [String: (m: Double, s: Double)] = [:]

    /// `timeS` is a steadily running clock in seconds.
    func next(_ cameras: [CameraPoint], positionM: Double, speedKmh: Double, limitKmh: Int, timeS: Double,
              headingForward: Bool = true) -> CameraAlert? {
        let ahead = cameras.filter { $0.direction == .both || ($0.direction == .forward) == headingForward }
        if let camera = ahead.first(where: { c in c.endM.map { c.routeM <= positionM && positionM <= $0 } ?? false }),
           let end = camera.endM {
            let start = entered[camera.id] ?? (positionM, timeS)
            entered[camera.id] = start
            let average = Self.averageSpeed(start.m, positionM, timeS - start.s)
            let limit = camera.limitKmh > 0 ? camera.limitKmh : limitKmh
            return alert(camera, end - positionM, .near, over(average ?? speedKmh, limit), average)
        }
        let prewarn = Self.prewarningDistance(speedKmh)
        // What lies ahead comes first; "passed" only for announced cameras.
        let upcoming = ahead.filter { (0...prewarn).contains($0.routeM - positionM) }.min { $0.routeM < $1.routeM }
        let behind = ahead.filter { (0...PASSED_M).contains(positionM - ($0.endM ?? $0.routeM)) && played[$0.id] != nil }
            .max { $0.routeM < $1.routeM }
        guard let camera = upcoming ?? behind else { return nil }
        let distance = camera.routeM - positionM
        let stage: AlertStage = upcoming == nil ? .passed : distance <= Self.nearDistance(speedKmh) ? .near : .early
        let limit = [limitKmh, camera.limitKmh].filter { $0 > 0 }.min() ?? 0
        return alert(camera, max(0, distance), stage, over(speedKmh, limit), nil)
    }

    func reset() {
        played = [:]
        entered = [:]
    }

    private func over(_ speedKmh: Double, _ limitKmh: Int) -> Bool { limitKmh > 0 && speedKmh > Double(limitKmh) + 1 }

    private func alert(_ camera: CameraPoint, _ distanceM: Double, _ stage: AlertStage, _ speeding: Bool, _ average: Double?) -> CameraAlert {
        let first = played[camera.id, default: []].insert(stage).inserted
        return CameraAlert(camera: camera, distanceM: distanceM, stage: stage, speeding: speeding, playTone: first, averageKmh: average)
    }

    /// Twelve seconds of driving, at least 80 and at most 500 m.
    static func prewarningDistance(_ speedKmh: Double) -> Double { min(max(max(speedKmh, 0) / 3.6 * 12, 80), 500) }

    private static func nearDistance(_ speedKmh: Double) -> Double { min(max(max(speedKmh, 0) / 3.6 * 3, 25), 100) }

    static func averageSpeed(_ startM: Double, _ endM: Double, _ elapsedSeconds: Double) -> Double? {
        endM <= startM || !(elapsedSeconds > 0) ? nil : (endM - startM) / elapsedSeconds * 3.6
    }
}
