// The pure part of the plan page, the twin of ui/route/RouteLogic.kt.
import Foundation

/// The next time with this time of day in Unix seconds; what is past means tomorrow.
func nextAt(_ nowS: Int, hour: Int, minute: Int, zone: TimeZone = .current) -> Int {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    let now = Date(timeIntervalSince1970: Double(nowS))
    func on(_ day: Date) -> Date { calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day }
    var at = on(now)
    if at <= now { at = on(calendar.date(byAdding: .day, value: 1, to: now) ?? now) }
    return Int(at.timeIntervalSince1970)
}

/// Extra time against "Direct" in whole minutes, matching the shown durations; nil without a comparison.
func extraMinutes(_ route: Route, _ all: [Route]) -> Int? {
    if route.kind == .direct { return nil }
    guard let direct = all.first(where: { $0.kind == .direct }) else { return nil }
    return Int((route.durS / 60).rounded()) - Int((direct.durS / 60).rounded())
}

/// Metres beautiful, pleasant, plain. The limits lie between the colour steps of the map (25, 50, 80).
func beautyShares(_ segs: [Seg]) -> (great: Double, nice: Double, plain: Double) {
    func sum(_ r: ClosedRange<Int>) -> Double { segs.filter { r.contains($0.beauty) }.reduce(0) { $0 + $1.lenM } }
    return (sum(65...100), sum(38...64), sum(0...37))
}

/// The line fitted true to scale into a field `w`×`h`, north up.
func fitLine(_ line: [LatLon], _ w: Double, _ h: Double) -> [(x: Double, y: Double)] {
    if line.isEmpty { return [] }
    let k = cos(line[0][0] * .pi / 180)
    let xs = line.map { $0[1] * k }
    let ys = line.map { -$0[0] }
    let minX = xs.min()!, minY = ys.min()!
    let dx = xs.max()! - minX, dy = ys.max()! - minY
    var s = min(dx > 0 ? w / dx : .greatestFiniteMagnitude, dy > 0 ? h / dy : .greatestFiniteMagnitude)
    if s == .greatestFiniteMagnitude { s = 0 }
    return xs.indices.map { (x: (w - dx * s) / 2 + (xs[$0] - minX) * s, y: (h - dy * s) / 2 + (ys[$0] - minY) * s) }
}

/// Metres on which one has to push.
func pushM(_ route: Route) -> Double { route.segs.filter(\.push).reduce(0) { $0 + $1.lenM } }

/// Plain ways grey, beautiful ones yellow, `beautyColor` of ui/Theme.kt.
func beautyTone(_ b: Int) -> Tone {
    let t = min(max(Double(b - 25) / 55, 0), 1)
    return Tone(light: mix(Sign.post.light, Sign.blaze.light, t), dark: mix(Sign.post.dark, Sign.blaze.dark, t))
}
