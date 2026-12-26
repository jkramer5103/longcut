// The twin of data/MapRequest.kt. Posting it comes with the regions page.
import Foundation

private let dayMs = 24 * 60 * 60 * 1000

/// A map somebody asked for: exactly one of `at` and `q`. `time` is when it arrived and stays on the device.
struct MapRequest: Codable, Sendable, Equatable {
    var at: [Double]? = nil
    var q: String? = nil
    @Or var time = 0

    /// What goes to the network.
    var body: String {
        if let at { return "{\"at\":[\(at.map { String($0) }.joined(separator: ","))]}" }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        return String(decoding: (try? encoder.encode(["q": q ?? ""])) ?? Data(), as: UTF8.self)
    }
}

/// To 0.01 degrees, about a kilometre: the exact place never leaves the device.
func placeRequest(_ at: LatLon) -> MapRequest {
    MapRequest(at: at.map { Double(Int(($0 * 100 + 0.5).rounded(.down))) / 100 })
}

/// The workflow drops text with invisible characters.
func townRequest(_ typed: String) -> MapRequest? {
    let hidden: [Unicode.GeneralCategory] = [.control, .format, .surrogate, .privateUse, .unassigned]
    let visible = clean(typed, max: 80).unicodeScalars.filter { !hidden.contains($0.properties.generalCategory) }
    let town = String(String.UnicodeScalarView(visible)).trimmingCharacters(in: .whitespaces)
    return town.count >= 2 ? MapRequest(q: town) : nil
}

/// Those that may not be asked again: younger than a day, and no region of the catalogue covers the place yet.
func openRequests(_ list: [MapRequest], now: Int, offers: [RegionInfo]) -> [MapRequest] {
    list.filter { r in abs(now - r.time) < dayMs && !offers.contains { offer in r.at.map(offer.covers) ?? false } }
}

extension Array where Element == MapRequest {
    func has(_ r: MapRequest) -> Bool {
        contains { $0.at == r.at && $0.q?.lowercased() == r.q?.lowercased() }
    }
}
