// The AI search, the twin of data/AiSearch.kt: the service reads the sentence, the map finds the places.
import Foundation

/// The AI search for the text `q`; `hits` nil = not answered.
struct AiSearch: Equatable {
    var q: String
    var busy = false
    var say = ""
    var hits: [AiHit]? = nil
    var error: AiError? = nil
}

struct AiHit: Equatable, Sendable {
    var hit: Hit
    var open: Open? = nil
}

/// Words with a letter in them: coordinates and house numbers do not count.
func wordCount(_ q: String) -> Int {
    q.split(whereSeparator: \.isWhitespace).filter { $0.contains(where: \.isLetter) }.count
}

private let STREET_ENDS = ["straße", "strasse", "weg", "platz", "gasse"]

/// A sentence or a question, worth asking the AI about unprompted: a question mark, or four words and more that are
/// not an address. shortcut: a place name of four words passes too; it costs one request and the map's hits stay.
func isSentence(_ q: String) -> Bool {
    let n = wordCount(q)
    if n < 2 { return false }
    if q.contains("?") || q.contains("¿") { return true }
    let words = folded(q).split { !$0.isLetter }.map(String.init)
    let street = words.contains { w in STREETS.contains(w) || STREET_ENDS.contains { w.hasSuffix($0) } }
    return n >= 4 && !STREETS.contains(words.first ?? "") && !(street && houseNumber(q) != nil)
}

/// Category names that are OSM values as well, or stand for one. Others go to Photon unfiltered.
private let PHOTON_VALUES: [String: String] = {
    var values: [String: String] = [:]
    let same = "cafe restaurant fast_food bar ice_cream bakery supermarket fuel parking mall pharmacy hospital toilets " +
        "drinking_water fountain museum gallery theatre cinema castle lighthouse tower ruins monument zoo theme_park viewpoint beach " +
        "bay peak park nature_reserve hotel hostel townhall police bank library school university kindergarten embassy bench playground " +
        "cemetery spring waterfall attraction cape island"
    for v in same.split(separator: " ") { values[String(v)] = String(v) }
    values.merge(["post": "post_office", "bike_shop": "bicycle", "market": "marketplace", "campsite": "camp_site",
                  "charging": "charging_station", "doctor": "doctors"]) { _, new in new }
    return values
}()

func photonTag(_ kind: String) -> String? {
    kind.contains("=") ? kind.replacingOccurrences(of: "=", with: ":") : PHOTON_VALUES[kind].map { ":\($0)" }
}

/// Where an understood search is looked up; fakes in tests. No source may throw for "nothing there".
struct AiSources: Sendable {
    var search: @Sendable (SearchReq) async throws -> [Hit]
    var places: @Sendable (PlacesReq) async throws -> [Place]
    /// Opening state of a hit with an id: id, time, zone offset.
    var place: @Sendable (String, Int, Int) async throws -> Place?
    var title: @Sendable (Place) -> String
    /// nil with online search off.
    var photon: (@Sendable (String, LatLon?, String?) async throws -> [Hit])?
}

/// How far from the town or from oneself a hit may lie.
private let RADIUS_M = 15_000.0
private let MAX_HITS = 20
private let SAME_M = 150.0
/// Text, category, web.
private let WEIGHT = [3, 1, 2]

/// The town's centre: the own map first, then the web, then whatever the map has in full.
private func townAt(_ name: String, _ near: LatLon?, _ from: AiSources) async throws -> LatLon? {
    let local = try await from.search(SearchReq(q: name, near: near, limit: 5)).filter { !$0.partial }
    if let town = local.first(where: { $0.kind == "place" }) { return town.at }
    if let web = try await from.photon?(name, near, nil).first { return web.at }
    return local.first?.at
}

/// All at once, the answers in the order asked.
private func inOrder(_ queries: [String], _ work: @escaping @Sendable (String) async throws -> [Hit]) async throws -> [Hit] {
    try await withThrowingTaskGroup(of: (Int, [Hit]).self) { group in
        for (i, q) in queries.enumerated() { group.addTask { (i, try await work(q)) } }
        var all = Array(repeating: [Hit](), count: queries.count)
        for try await (i, hits) in group { all[i] = hits }
        return all.flatMap { $0 }
    }
}

private func ofKind(_ u: Understood, _ center: LatLon?, _ now: Int, _ tzS: @Sendable (LatLon) -> Int, _ from: AiSources) async throws -> [AiHit] {
    guard !u.kind.isEmpty, let center else { return [] }
    let places = try await from.places(PlacesReq(at: center, cat: u.kind, openAt: u.openNow ? now : nil, time: now, tzS: tzS(center), limit: MAX_HITS))
    return places.filter { meters(center, $0.at) <= RADIUS_M }
        .map { AiHit(hit: Hit(name: from.title($0), area: $0.area, kind: $0.kind, at: $0.at, id: $0.id), open: $0.open) }
}

/// `around` stands in without a position. The answer is the map's: places of the kind near the town, the map search
/// for each text and, with online search on, Photon for the same texts.
func lookUp(_ u: Understood, _ here: LatLon?, _ around: LatLon?, _ now: Int, _ tzS: @escaping @Sendable (LatLon) -> Int, _ from: AiSources) async throws -> [AiHit] {
    let center = u.place.isEmpty ? here ?? around : try await townAt(u.place, here ?? around, from)
    func near(_ at: LatLon) -> Bool { center.map { meters($0, at) <= RADIUS_M } ?? true }
    let tag = photonTag(u.kind)
    async let category = ofKind(u, center, now, tzS, from)
    async let text = inOrder(u.queries) { try await from.search(SearchReq(q: $0, near: center, limit: 10)) }
    async let web = inOrder(u.queries) { try await from.photon?($0, center, tag) ?? [] }
    var local: [AiHit] = []
    for h in try await text {
        // With a kind asked for, a street or town of that name is not what was meant.
        if h.partial || !near(h.at) || (!u.kind.isEmpty && ["street", "address", "place"].contains(h.kind)) { continue }
        var open: Open? = nil
        if let id = h.id { open = try await from.place(id, now, tzS(h.at))?.open }
        local.append(AiHit(hit: h, open: open))
    }
    let online = try await web.filter { near($0.at) }.map { AiHit(hit: $0) }
    func open(_ list: [AiHit]) -> [AiHit] { u.openNow ? list.filter { $0.open != .closed } : list }
    // Nearest to the town first, but the distance shown is from where one is, as for every other hit.
    return merge(open(local), try await category, open(online), center).map { h in
        var next = h
        next.hit.distM = here.map { meters($0, h.hit.at) }
        return next
    }
}

/// One list without doubles (same name within 150 m), best fit first: what the words found in the own map counts more
/// than what they found online, and that more than having the kind only; what two sources know adds up. Among equals
/// the nearest to `center`.
func merge(_ text: [AiHit], _ category: [AiHit], _ web: [AiHit], _ center: LatLon?) -> [AiHit] {
    var all: [(hit: AiHit, sources: Set<Int>)] = []
    for (source, list) in [text, category, web].enumerated() {
        for h in list {
            if let i = all.firstIndex(where: { folded($0.hit.hit.name) == folded(h.hit.name) && meters($0.hit.hit.at, h.hit.at) <= SAME_M }) {
                all[i].sources.insert(source)
                if all[i].hit.open == nil { all[i].hit.open = h.open }
            } else {
                all.append((hit: h, sources: [source]))
            }
        }
    }
    let ranked = all.enumerated().map { n, e in
        (n: n, hit: e.hit, weight: e.sources.reduce(0) { $0 + WEIGHT[$1] }, away: center.map { meters($0, e.hit.hit.at) } ?? 0)
    }
    // The position last: equal ones keep their order.
    return ranked.sorted { ($1.weight, $0.away, $0.n) < ($0.weight, $1.away, $1.n) }.prefix(MAX_HITS).map(\.hit)
}
