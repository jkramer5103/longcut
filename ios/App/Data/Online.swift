// The online search, the twin of data/Online.kt: Photon, and for numbers in Spain CartoCiudad.
import Foundation

enum Source: Sendable {
    case photon, carto
    var title: String { self == .photon ? "Photon" : "CartoCiudad" }
}

struct OnlineHit: Sendable, Hashable {
    var hit: Hit
    var source: Source
}

/// Kinds of street are written differently per language and say nothing about whether a hit fits.
let STREETS: Set<String> = ["calle", "carrer", "avenida", "avinguda", "plaza", "placa", "camino", "cami", "street", "road", "avenue", "strasse", "straße", "platz", "weg"]

/// Lower case without accents.
func folded(_ s: String) -> String {
    let marks = s.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars.filter {
        ![.nonspacingMark, .spacingMark, .enclosingMark].contains($0.properties.generalCategory)
    }
    return String(String.UnicodeScalarView(marks))
}

/// Only when the own maps have nothing fitting: nothing, the house number is missing, or a longer word of the input
/// stands in none of the first hits. The fuzzy search otherwise always finds something.
func needsOnline(_ q: String, _ local: [Hit]) -> Bool {
    guard let first = local.first else { return true }
    if first.missing != nil || first.partial { return true }
    if first.kind == "coordinate" { return false }
    let top = local.prefix(3)
    // A kind such as "beach": all the same, even if none is called so.
    if top.count > 1, !["address", "street", "place"].contains(first.kind), top.allSatisfy({ $0.kind == first.kind }) { return false }
    let names = top.map { folded("\($0.name) \($0.area)") }
    return words(q).contains { w in !names.contains { $0.contains(w) } }
}

private func words(_ q: String) -> [String] {
    folded(q).split { !$0.isLetter }.map(String.init).filter { $0.count >= 4 && !STREETS.contains($0) }
}

/// Every telling word of `q` stands in the name or area of `h`: safe to open on enter.
func covers(_ q: String, _ h: Hit) -> Bool {
    let n = folded("\(h.name) \(h.area)")
    return words(q).allSatisfy { n.contains($0) }
}

/// The rough area for the request: rounded to 0.1°.
func coarse(_ at: LatLon) -> LatLon { at.map { ($0 * 10).rounded() / 10 } }

/// Spain with the Balearics, and the Canaries.
func inSpain(_ at: LatLon) -> Bool {
    (35.9...43.9).contains(at[0]) && (-9.4...4.4).contains(at[1]) || (27.5...29.5).contains(at[0]) && (-18.3 ... -13.3).contains(at[1])
}

/// `tag` narrows to an OSM tag as Photon writes it, `shop:butcher` or `:restaurant`.
func photonUrl(_ q: String, _ near: LatLon?, _ lang: String, limit: Int = 6, tag: String? = nil) -> String {
    var url = "https://photon.komoot.io/api?q=\(enc(q))&limit=\(limit)"
    if let tag { url += "&osm_tag=\(enc(tag))" }
    if let near = near.map(coarse) { url += "&lat=\(near[0])&lon=\(near[1])" }
    // The service refuses other languages; without one the names are those of the place.
    if ["de", "en", "fr"].contains(lang) { url += "&lang=\(lang)" }
    return url
}

/// Commas confuse the service: without "Calle" it would then find no house number.
func cartoUrl(_ q: String) -> String {
    let spaced = q.replacingOccurrences(of: #"[,\s]+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    return "https://www.cartociudad.es/geocoder/api/geocoder/candidates?limit=10&q=" + enc(spaced)
}

struct HouseNumber: Equatable {
    var number: Int
    var suffix: String
}

/// The last house number of the input with its suffix, such as "10D".
func houseNumber(_ q: String) -> HouseNumber? {
    let pattern = #"(?<![\p{L}\d])(\d{1,4})(?:\s?[-/]?\s?([A-Za-z]))?(?![\p{L}\d])"#
    guard let house = try? NSRegularExpression(pattern: pattern),
          let last = house.matches(in: q, range: NSRange(q.startIndex..., in: q)).last,
          let digits = Range(last.range(at: 1), in: q), let number = Int(q[digits]) else { return nil }
    return HouseNumber(number: number, suffix: Range(last.range(at: 2), in: q).map { q[$0].uppercased() } ?? "")
}

/// A JSON number; a string or a boolean is none.
func jsonNumber(_ v: Any?) -> Double? {
    guard let n = v as? NSNumber else { return nil }
    let type = String(cString: n.objCType)
    return type == "c" || type == "B" ? nil : n.doubleValue
}

private func point(_ lat: Double?, _ lon: Double?) -> LatLon? {
    guard let lat, let lon, (-90...90).contains(lat), (-180...180).contains(lon), lat != 0 || lon != 0 else { return nil }
    return [lat, lon]
}

private let SIGHT_VALUES: Set<String> = [
    "beach", "bay", "viewpoint", "peak", "park", "nature_reserve", "water", "castle", "lighthouse", "museum", "church", "monument", "ruins", "attraction",
    "cafe", "restaurant", "fast_food", "bar", "bakery", "supermarket", "pharmacy", "toilets", "station", "waterfall",
]

func parsePhoton(_ bytes: Data, number: HouseNumber? = nil) -> [Hit] {
    let root = (try? JSONSerialization.jsonObject(with: bytes)) as? [String: Any]
    return (root?["features"] as? [Any] ?? []).compactMap { f -> Hit? in
        let feature = f as? [String: Any]
        guard let c = (feature?["geometry"] as? [String: Any])?["coordinates"] as? [Any], c.count >= 2,
              let at = point(jsonNumber(c[1]), jsonNumber(c[0])),
              let p = feature?["properties"] as? [String: Any] else { return nil }
        func word(_ k: String) -> String? {
            let s = clean(p[k] as? String)
            return s.isEmpty ? nil : s
        }
        let joined = [word("street"), word("housenumber")].compactMap { $0 }.joined(separator: " ")
        let address: String? = joined.isEmpty ? nil : joined
        // Photon can rank a business with a similar name above the requested building.
        let numbered = number != nil && word("housenumber").flatMap(houseNumber) == number && word("street") != nil
        guard let name = numbered ? address : (word("name") ?? address) else { return nil }
        let value = word("osm_value")
        let kind: String
        if numbered {
            kind = "address"
        } else if word("type") == "street" {
            kind = "street"
        } else if let value, SIGHT_VALUES.contains(value) {
            kind = value
        } else if word("name") == nil || word("type") == "house" && word("name") == address {
            kind = "address"
        } else {
            kind = "place"
        }
        var area: [String] = []
        for part in [address == name ? nil : address, word("city") ?? word("district") ?? word("county"), word("country")].compactMap({ $0 }) where !area.contains(part) {
            area.append(part)
        }
        return Hit(name: name, area: clean(area.joined(separator: ", ")), kind: kind, at: at, countryCode: word("countrycode"))
    }
}

/// "CALLE MARQUES DE CAMPO 10" -> "Calle Marques de Campo 10"; the last word can be a suffix of the house.
private func titled(_ s: String) -> String {
    let parts = s.lowercased().split(separator: " ", omittingEmptySubsequences: false).map(String.init)
    let small: Set<String> = ["de", "del", "la", "las", "el", "els", "les", "dels", "y", "i"]
    return parts.enumerated().map { i, w in
        i >= 1 && i < parts.count - 1 && small.contains(w) ? w : w.prefix(1).uppercased() + w.dropFirst()
    }.joined(separator: " ")
}

/// Only house numbers with the asked number: the service otherwise answers with any neighbour.
/// If the suffix does not exist, all with the same number remain to choose from (10, 10 A).
func parseCarto(_ bytes: Data, _ wanted: HouseNumber, _ near: LatLon?) -> [Hit] {
    guard let list = (try? JSONSerialization.jsonObject(with: bytes)) as? [Any] else { return [] }
    let found = list.compactMap { e -> (ext: String, hit: Hit)? in
        guard let o = e as? [String: Any], o["type"] as? String == "portal",
              jsonNumber(o["portalNumber"]).flatMap({ Int(exactly: $0.rounded(.towardZero)) }) == wanted.number,
              let at = point(jsonNumber(o["lat"]), jsonNumber(o["lng"])) else { return nil }
        let muni = clean(o["muni"] as? String)
        let ext = clean(o["extension"] as? String, max: 4).uppercased()
        var address = clean(o["address"] as? String)
        if let comma = address.lastIndex(of: ",") { address = String(address[..<comma]) }
        return (ext, Hit(name: titled(address), area: muni, kind: "address", at: at, countryCode: "ES"))
    }
    let exact = found.filter { $0.ext == wanted.suffix }
    let chosen = (exact.isEmpty ? found.enumerated().sorted { ($0.element.ext, $0.offset) < ($1.element.ext, $1.offset) }.map(\.element) : exact).map(\.hit)
    func far(_ h: Hit) -> Double { near.map { hypot(h.at[0] - $0[0], (h.at[1] - $0[1]) * cos($0[0] * .pi / 180)) } ?? 0 }
    return Array(chosen.enumerated().sorted { (far($0.element), $0.offset) < (far($1.element), $1.offset) }.map(\.element).prefix(5))
}

/// Asks Photon and for Spain also CartoCiudad. Throws if no source answered.
/// `local` supplies the town that CartoCiudad needs in the request.
func online(_ q: String, _ near: LatLon?, _ lang: String, _ local: [Hit] = [], fetch: Fetch = { try await get($0) }) async throws -> [OnlineHit] {
    var answered = false
    func ask(_ url: String) async throws -> Data? {
        do {
            let data = try await fetch(url)
            answered = true
            return data
        } catch {
            // Given up, not offline.
            try Task.checkCancellation()
            return nil
        }
    }
    let number = houseNumber(q)
    // Keep the street's local spelling for numbered addresses. A translated
    // street (e.g. Rathausmarkt) would no longer match the typed words.
    let url = photonUrl(q, near, number == nil ? lang : "", limit: number == nil ? 6 : 12)
    let photon = try await ask(url).map { parsePhoton($0, number: number) } ?? []
    let spain = near.map(inSpain) == true || photon.first.map { inSpain($0.at) } == true || local.first.map { inSpain($0.at) } == true
    var carto: [Hit] = []
    if let number, spain {
        // Only the municipality: with the district before it ("la Xara, Dénia") the service searches at the wrong end.
        let area = local.first.flatMap { $0.missing != nil ? $0.area : nil } ?? ""
        let town = (area.split(separator: ",", omittingEmptySubsequences: false).last.map(String.init) ?? "").trimmingCharacters(in: .whitespaces)
        let full = town.isEmpty || q.localizedCaseInsensitiveContains(town) ? q : "\(q) \(town)"
        carto = try await ask(cartoUrl(full)).map { parseCarto($0, number, near ?? local.first?.at) } ?? []
    }
    if !answered { throw HttpError() }
    // Official house numbers first.
    // A street comes once per section, shops of the same name at two places both stay.
    var seen: Set<[String]> = []
    let exact = photon.filter { number != nil && $0.kind == "address" && houseNumber($0.name) == number && covers(q, $0) }
    let distinct = (exact + photon).filter { h in
        let key = ["street", "address"].contains(h.kind) ? [h.name, h.area] : h.at.map { String($0) }
        return seen.insert(key).inserted
    }
    return carto.map { OnlineHit(hit: $0, source: .carto) } + distinct.prefix(6).map { OnlineHit(hit: $0, source: .photon) }
}
