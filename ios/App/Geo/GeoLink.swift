// The twin of geo/GeoLink.kt: destinations from `geo:` and `google.navigation:` links.
import Foundation

/// A destination from a link: a point, then `text` is its name, else `text` is what to search for.
struct GeoTarget: Equatable {
    var at: LatLon? = nil
    var text: String? = nil
}

private let COORDS = #"^\s*([+-]?[0-9]+(?:\.[0-9]+)?)\s*,\s*([+-]?[0-9]+(?:\.[0-9]+)?)\s*$"#
private let NAMED = #"^([^()]*)(?:\((.*)\))?$"#
private let MAX_TEXT = 200

/// The groups of a match over the whole of `s`; "" for a group that did not take part.
private func groups(_ pattern: String, _ s: String) -> [String]? {
    guard let re = try? NSRegularExpression(pattern: pattern, options: .dotMatchesLineSeparators),
          let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
    return (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: s).map { String(s[$0]) } ?? "" }
}

private func point(_ s: String) -> LatLon? {
    guard let g = groups(COORDS, s), let lat = Double(g[1]), let lon = Double(g[2]),
          (-90...90).contains(lat), (-180...180).contains(lon) else { return nil }
    return [lat, lon]
}

/// Nil for everything that is no usable destination.
func parseGeo(_ uri: String) -> GeoTarget? {
    guard let colon = uri.firstIndex(of: ":") else { return nil }
    let scheme = uri[..<colon].lowercased()
    var rest = String(uri[uri.index(after: colon)...])
    var head = "", params = ""
    switch scheme {
    case "geo":
        if let mark = rest.firstIndex(of: "?") {
            head = String(rest[..<mark])
            params = String(rest[rest.index(after: mark)...])
        } else {
            head = rest
        }
    case "google.navigation":
        if rest.hasPrefix("?") { rest.removeFirst() }
        params = rest
    default:
        return nil
    }
    var q: String? = nil
    if let part = params.split(separator: "&", omittingEmptySubsequences: false).first(where: { $0.hasPrefix("q=") }) {
        // As Java's URLDecoder: "+" is a space, a broken escape makes the link useless.
        guard let decoded = String(part.dropFirst(2)).replacingOccurrences(of: "+", with: " ").removingPercentEncoding else { return nil }
        q = decoded.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    if let q, !q.isEmpty {
        if let named = groups(NAMED, q), groups(COORDS, named[1]) != nil {
            guard let at = point(named[1]) else { return nil }
            let name = String(named[2].trimmingCharacters(in: .whitespacesAndNewlines).prefix(MAX_TEXT))
            return GeoTarget(at: at, text: name.isEmpty ? nil : name)
        }
        return GeoTarget(text: String(q.prefix(MAX_TEXT)))
    }
    // Behind the coordinate there may be a height (`,z`) and `;crs=…;u=…`.
    let first = head.split(separator: ";", omittingEmptySubsequences: false).first.map(String.init) ?? ""
    let at = first.split(separator: ",", omittingEmptySubsequences: false).prefix(2).joined(separator: ",")
    // 0,0 is only the placeholder before a search.
    guard let p = point(at), p[0] != 0 || p[1] != 0 else { return nil }
    return GeoTarget(at: p)
}
