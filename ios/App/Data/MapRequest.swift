// The twin of data/MapRequest.kt.
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// `.github/workflows` of the repo reads this topic, builds the map and adds it to the catalogue.
private let MAP_REQUESTS = "https://ntfy.sh/longcut-map-requests"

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

/// False if it did not arrive. Only the body goes out, with the name of the app.
func postMapRequest(_ r: MapRequest, url: String = MAP_REQUESTS, send: Send = send) async -> Bool {
    guard let address = URL(string: url) else { return false }
    var request = URLRequest(url: address)
    request.httpMethod = "POST"
    request.httpBody = Data(r.body.utf8)
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue(AGENT, forHTTPHeaderField: "User-Agent")
    request.setValue("*", forHTTPHeaderField: "Accept-Language")
    return (try? await send(request)) == 200
}
