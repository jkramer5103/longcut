// Sights for the AI service to choose from, the twin of ui/welcome/Around.kt.
import Foundation

private let SCENIC = [
    "viewpoint", "beach", "park", "castle", "water", "bay", "peak", "monument", "ruins", "attraction", "lighthouse", "waterfall", "nature_reserve", "square",
]
private let MAX_PLACES = 60
private let MAX_AWAY_M = 10_000.0

/// One of each list in turn, so that one kind does not fill all places.
func roundRobin<T>(_ lists: [[T]], _ max: Int) -> [T] {
    var all: [T] = []
    for i in 0..<(lists.map(\.count).max() ?? 0) {
        for list in lists where i < list.count { all.append(list[i]) }
    }
    return Array(all.prefix(max))
}

private func distinctNames(_ places: [Place]) -> [Place] {
    var seen: Set<String> = []
    return places.filter { seen.insert($0.name).inserted }
}

private func named(_ p: Place) -> Bool { !p.name.trimmingCharacters(in: .whitespaces).isEmpty }

/// Sights with names around `at`.
func around(_ at: LatLon, _ now: Int, _ tzS: Int, places: (PlacesReq) async throws -> [Place]) async throws -> [Place] {
    var lists: [[Place]] = []
    for cat in SCENIC {
        var found: [Place] = []
        do { found = try await places(PlacesReq(at: at, cat: cat, time: now, tzS: tzS, limit: 20)) } catch is CoreError {}
        lists.append(distinctNames(found.filter { named($0) && ($0.distM ?? 0) <= MAX_AWAY_M }))
    }
    return roundRobin(lists, MAX_PLACES)
}

/// A place counts as along the way within a quarter of the direct distance, at least a kilometre.
private let MIN_CORRIDOR_M = 1_000.0
/// Right at the start or the destination a stop adds nothing.
private let END_M = 150.0

/// Scenic places with a name along `line`, in the order one passes them, for the AI service to choose stops from.
func alongWay(_ line: [LatLon], _ now: Int, _ tzS: Int, places: (PlacesReq) async throws -> [Place]) async throws -> [Place] {
    guard let from = line.first, let to = line.last else { return [] }
    let corridor = max(MIN_CORRIDOR_M, meters(from, to) / 4)
    let dLat = corridor / 111_195
    let dLon = dLat / cos(from[0] * .pi / 180)
    let lats = line.map { $0[0] }, lons = line.map { $0[1] }
    let box = [(lats.min() ?? 0) - dLat, (lons.min() ?? 0) - dLon, (lats.max() ?? 0) + dLat, (lons.max() ?? 0) + dLon]
    let mid = [(box[0] + box[2]) / 2, (box[1] + box[3]) / 2]
    let direct = meters(from, to)
    var lists: [[(place: Place, share: Double)]] = []
    for cat in SCENIC {
        var found: [Place] = []
        do { found = try await places(PlacesReq(at: mid, cat: cat, time: now, tzS: tzS, limit: 200, bbox: box)) } catch is CoreError {}
        // Neither behind the start nor beyond the destination: farther from one end than the ends are apart.
        let fitting = found.filter { p in
            named(p) && (END_M...max(direct, END_M)).contains(meters(p.at, from)) && (END_M...max(direct, END_M)).contains(meters(p.at, to))
        }.map { (place: $0, at: along(line, $0.at)) }.filter { $0.at.offM <= corridor }
        var seen: Set<String> = []
        var taken: [Int: Int] = [:]
        var list: [(place: Place, share: Double)] = []
        // A town at one end must not take all the places of its kind.
        var groups: [Int] = []
        var byGroup: [Int: [(place: Place, share: Double)]] = [:]
        for f in fitting.sorted(by: { $0.at.offM < $1.at.offM }) where seen.insert(f.place.name).inserted {
            let tenth = Int(f.at.share * 10)
            if taken[tenth, default: 0] >= 2 { continue }
            taken[tenth, default: 0] += 1
            if byGroup[tenth] == nil { groups.append(tenth) }
            byGroup[tenth, default: []].append((place: f.place, share: f.at.share))
        }
        for tenth in groups { list += byGroup[tenth] ?? [] }
        lists.append(list)
    }
    return roundRobin(lists, MAX_PLACES).sorted { $0.share < $1.share }.map(\.place)
}
