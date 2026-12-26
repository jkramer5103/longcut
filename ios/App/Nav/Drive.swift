// Car guidance without the system, the twin of nav/Drive.kt: traffic on the route, speed limit, cameras.
import Foundation

let TRAFFIC_MS = 180_000

/// From this much additional delay, in seconds, asking is worth it; on long drives a tenth of the time left.
private let JAM_S = 300
private let GAIN_S = 120
/// Farther away a message is not on the road of the route.
private let NEAR_M = 40.0

/// What lies on the route between here and the destination.
struct Ahead: Equatable {
    var delayS = 0
    var closedIds: Set<String> = []
    var closed: Bool { !closedIds.isEmpty }
}

/// Metres from the start at which `p` lies on the route, or nil.
private func project(_ line: [LatLon], _ at: [Double], _ p: LatLon, _ fromM: Double) -> Double? {
    var best = NEAR_M
    var found: Double? = nil
    let east = cos(p[0] * .pi / 180)
    for i in line.indices.dropFirst() {
        if at[i] < fromM { continue }
        let ax = (line[i - 1][1] - p[1]) * east * 111_195
        let ay = (line[i - 1][0] - p[0]) * 111_195
        let dx = (line[i][1] - line[i - 1][1]) * east * 111_195
        let dy = (line[i][0] - line[i - 1][0]) * 111_195
        let len = dx * dx + dy * dy
        let t = len > 0 ? min(max(-(ax * dx + ay * dy) / len, 0), 1) : 0
        let off = hypot(ax + t * dx, ay + t * dy)
        let m = at[i - 1] + t * (at[i] - at[i - 1])
        if off <= best && m >= fromM {
            best = off
            found = m
        }
    }
    return found
}

/// A line only counts if it runs along in driving direction: the other carriageway and a crossing road are not meant.
private func onRoute(_ line: [LatLon], _ route: [LatLon], _ at: [Double], _ fromM: Double) -> Bool {
    let hits = line.compactMap { project(route, at, $0, fromM) }
    return line.count == 1 ? hits.count == 1 : hits.count >= 2 && hits[hits.count - 1] > hits[0]
}

func ahead(_ events: [LiveEvent], _ route: [LatLon], _ fromM: Double) -> Ahead {
    if events.isEmpty { return Ahead() }
    let at = running(route)
    let mine = events.filter { onRoute($0.line, route, at, fromM) }
    return Ahead(delayS: mine.reduce(0) { $0 + ($1.delayS ?? 0) }, closedIds: Set(mine.filter(\.closed).map(\.id)))
}

/// A new closure or clearly more delay than last time.
func worthAsking(_ now: Ahead, baselineS: Int, knownClosed: Set<String>, leftS: Double) -> Bool {
    !now.closedIds.subtracting(knownClosed).isEmpty || Double(now.delayS - baselineS) >= max(Double(JAM_S), leftS / 10)
}

/// Seconds the new way saves, or nil if it shall not be offered.
func gain(_ current: Ahead, leftS: Double, _ other: Ahead, otherS: Double) -> Int? {
    if other.closed { return nil }
    let saved = Int(leftS + Double(current.delayS) - otherS - Double(other.delayS))
    // Around a closure one leads even if it takes longer.
    return current.closed || saved >= GAIN_S ? saved : nil
}

func liveFor(_ events: [LiveEvent]) -> [Live] {
    events.filter { $0.closed || ($0.delayS ?? 0) > 0 }
        .map { Live(line: $0.line, closed: $0.closed, delayS: Double($0.delayS ?? 0)) }
}

/// Motorway numbers from names and signposts, as `A7`.
func roads(_ route: Route, _ fromStep: Int) -> [String] {
    guard let pattern = try? NSRegularExpression(pattern: "\\bA ?([0-9]{1,3})\\b") else { return [] }
    var out: [String] = []
    for step in route.steps.dropFirst(fromStep) {
        let s = "\(step.name) \(step.destination)"
        for m in pattern.matches(in: s, range: NSRange(s.startIndex..., in: s)) {
            guard let r = Range(m.range(at: 1), in: s) else { continue }
            let road = "A" + s[r]
            if !out.contains(road) { out.append(road) }
        }
    }
    return out
}

/// Box around the rest of the route.
func boxAhead(_ line: [LatLon], _ fromM: Double) -> BBox? {
    let at = running(line)
    let rest = line.indices.filter { at[$0] >= fromM }.map { line[$0] }
    guard !rest.isEmpty else { return nil }
    let lat = rest.map { $0[0] }, lon = rest.map { $0[1] }
    return BBox(south: lat.min()!, west: lon.min()!, north: lat.max()!, east: lon.max()!)
}

func limitAt(_ route: Route, _ m: Double) -> Speed? { route.steps.flatMap(\.speeds).last { $0.m <= m } }

/// What is shown: the chosen unit, else that of the signs on site.
var mphShown: Bool {
    switch units {
    case .auto: signsMph
    case .metric: false
    case .milesFeet, .milesYards: true
    }
}

/// Signs in miles per hour: holds for the place, not the device. Guidance sets it with every position.
var signsMph: Bool {
    get { UnitChoice.shared.signsMph }
    set { if UnitChoice.shared.signsMph != newValue { UnitChoice.shared.signsMph = newValue } }
}

func shown(_ kmh: Int, mph: Bool = mphShown) -> Int { mph ? Int((Double(kmh) / 1.609344).rounded()) : kmh }

var speedUnit: String { mphShown ? "drive_speed_mph" : "drive_speed" }

extension Optional where Wrapped == Speed {
    /// `kmh` 255 (no limit) and 0 (not given) are no good to compare with.
    var limitKmh: Int { flatMap { (1...254).contains($0.kmh) ? $0.kmh : nil } ?? 0 }
}

/// The core has filtered by direction already; sections come without an end, so like fixed installations.
func cameraPoints(_ cameras: [Camera]) -> [CameraPoint] {
    cameras.compactMap { c in
        guard let m = c.m else { return nil }
        return CameraPoint(id: "\(c.at)", routeM: m, limitKmh: c.kmh, kind: c.kind == .section ? .average : .fixed, direction: .both)
    }
}

let MPH: Set<String> = ["US", "GB"]

func countryAt(_ regions: [Meta], _ at: LatLon) -> String {
    regions.first { $0.bbox.count == 4 && $0.covers(at) }?.country ?? ""
}

/// Test drive: where a car on `route` is after `m` metres.
func simulatedFix(_ route: Route, _ m: Double, t: Int, elapsedMs: Int) -> Fix {
    let at = running(route.line)
    let end = at.last ?? 0
    let here = min(max(m, 0), end)
    let a = pointAt(route.line, at, here)
    let b = pointAt(route.line, at, min(here + 5, end))
    let pace = route.lenM / route.durS
    return Fix(at: a, acc: 5, t: t, speed: pace.isFinite && pace > 0 ? pace : 13.9, bearing: a == b ? nil : heading(a, b), elapsedMs: elapsedMs)
}

/// For the map.
func mapTraffic(_ events: [LiveEvent]) -> [Traffic] {
    events.map { Traffic(line: $0.line, kind: $0.closed ? .closed : $0.kind == .works ? .roadworks : .jam) }
}

/// Gets traffic along the found ways and plans once more with it. nil if nothing is in the way, the user does not
/// want live traffic or the sources take too long: then the first suggestion stays.
@MainActor
func withTraffic(_ live: LiveFeed?, _ settings: Settings, _ profile: Profile, _ first: [Route],
                 _ again: ([Live]) async throws -> [Route]) async rethrows -> [Route]? {
    guard let live, profile == .car, !first.isEmpty, settings.liveTraffic else { return nil }
    live.motorways = Array(Set(first.flatMap { roads($0, 0) }))
    guard let box = boxAhead(first.flatMap(\.line), 0) else { return nil }
    let inTime = await withTaskGroup(of: Bool.self) { group in
        group.addTask { await live.refresh(box); return true }
        group.addTask { try? await Task.sleep(for: .seconds(15)); return false }
        let done = await group.next() ?? false
        group.cancelAll()
        return done
    }
    let events = live.events
    guard inTime, first.contains(where: { let a = ahead(events, $0.line, 0); return a.closed || a.delayS > 0 }) else { return nil }
    let better = try await again(liveFor(events))
    return better.isEmpty ? nil : better
}
