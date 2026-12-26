// Photos of Wikimedia Commons and open reviews of Mangrove for a place, the twin of data/Media.kt.
import Foundation

struct Photo: Sendable, Equatable, Hashable {
    var thumb: String
    var page: String
    var author: String
    var license: String
    var match = false
}

/// `rating` 0 to 100 as at Mangrove.
struct Review: Sendable, Equatable {
    var rating: Int?
    var text: String
}

func commonsUrl(_ at: LatLon) -> String {
    "https://commons.wikimedia.org/w/api.php?action=query&format=json&formatversion=2&generator=geosearch"
        + "&ggscoord=\(at[0])%7C\(at[1])&ggsradius=400&ggslimit=50&ggsnamespace=6&prop=imageinfo&iiprop=url%7Cextmetadata%7Cmime"
        + "&iiextmetadatafilter=Artist%7CLicenseShortName%7CCategories%7CImageDescription&iiurlwidth=640"
}

private func json(_ bytes: Data) -> [String: Any]? { (try? JSONSerialization.jsonObject(with: bytes)) as? [String: Any] }

/// Only https on servers of Wikimedia: the addresses come from the answer.
private func wikimedia(_ url: String?) -> String? {
    guard let url, url.hasPrefix("https://"), URL(string: url)?.host?.hasSuffix(".wikimedia.org") == true else { return nil }
    return url
}

private func untagged(_ s: String, _ by: String) -> String { s.replacingOccurrences(of: "<[^>]*>", with: by, options: .regularExpression) }

private func plain(_ html: String) -> String {
    clean(untagged(html, "").replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&#039;", with: "'"), max: 80)
}

/// Museum objects, artworks, maps and scans lie near a place but do not show it.
private let NOT_A_VIEW = [
    "pd-art", "pd-old", "artworks", "paintings", "drawings", "engravings", "pottery", "ceramics", "statues in the mu", "exhibit",
    "collections of", "maps", "documents", "manuscripts", "postcards", "scans", "scanned", "coins", "coats of arms",
]
private let FILLER: Set<String> = ["the", "del", "les", "los", "las", "der", "die", "das", "von", "and"]

private func words(_ s: String) -> [String] { folded(s).split { !($0.isLetter || $0.isNumber) }.map(String.init) }

/// The whole name stands in `text`, or for names of several telling words, all of them.
private func names(_ name: String, _ text: String) -> Bool {
    let all = words(name)
    if all.isEmpty { return false }
    let there = words(text)
    let telling = all.filter { $0.count >= 3 && !FILLER.contains($0) }
    return " \(there.joined(separator: " ")) ".contains(" \(all.joined(separator: " ")) ") || telling.count > 1 && Set(there).isSuperset(of: telling)
}

/// Only JPEG: maps, arms and plans are not photos. Photos that name `name` come first, then by distance.
func parseCommons(_ bytes: Data, _ name: String = "") throws -> [Photo] {
    let root = json(bytes)
    // A busy service answers 200 with an error inside: that is a failure, not a place without photos.
    if root?["error"] != nil { throw HttpError() }
    let pages = (root?["query"] as? [String: Any])?["pages"] as? [Any] ?? []
    func index(_ p: Any) -> Double { jsonNumber((p as? [String: Any])?["index"]) ?? 0 }
    let photos: [Photo] = pages.enumerated().sorted { (index($0.element), $0.offset) < (index($1.element), $1.offset) }.compactMap { entry in
        guard let p = entry.element as? [String: Any], let info = (p["imageinfo"] as? [Any])?.first as? [String: Any],
              info["mime"] as? String == "image/jpeg" else { return nil }
        let meta = info["extmetadata"] as? [String: Any]
        func value(_ k: String) -> String { (meta?[k] as? [String: Any])?["value"] as? String ?? "" }
        let categories = value("Categories").lowercased()
        if NOT_A_VIEW.contains(where: { categories.contains($0) }) { return nil }
        let about = [p["title"] as? String ?? "", categories, untagged(value("ImageDescription"), " ")].joined(separator: " | ")
        guard let thumb = wikimedia(info["thumburl"] as? String), let page = wikimedia(info["descriptionurl"] as? String) else { return nil }
        let author = plain(value("Artist"))
        return Photo(thumb: thumb, page: page, author: author.isEmpty ? "Wikimedia Commons" : author,
                     license: plain(value("LicenseShortName")), match: names(name, about))
    }
    return Array((photos.filter(\.match) + photos.filter { !$0.match }).prefix(12))
}

/// Without a name: the service would search for it literally. `parseReviews` does the matching.
func mangroveUrl(_ at: LatLon) -> String { "https://api.mangrove.reviews/reviews?limit=50&sub=" + enc("geo:\(at[0]),\(at[1])?u=100") }

private func bare(_ s: String) -> String { String(folded(s).filter { $0.isLetter || $0.isNumber }) }

/// Mangrove only searches by nearness: what carries another name belongs to the neighbour.
func parseReviews(_ bytes: Data, _ name: String) -> [Review] {
    (json(bytes)?["reviews"] as? [Any] ?? []).compactMap { r -> Review? in
        guard let p = (r as? [String: Any])?["payload"] as? [String: Any], let sub = p["sub"] as? String,
              let mark = sub.firstIndex(of: "?"),
              let part = sub[sub.index(after: mark)...].split(separator: "&").first(where: { $0.hasPrefix("q=") }) else { return nil }
        let query = String(part.dropFirst(2))
        let theirs = bare(query.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? query)
        let ours = bare(name)
        guard !theirs.isEmpty, !ours.isEmpty, theirs.contains(ours) || ours.contains(theirs) else { return nil }
        let rating = jsonNumber(p["rating"]).flatMap { Int(exactly: $0) }.flatMap { (0...100).contains($0) ? $0 : nil }
        let said = clean(p["opinion"] as? String, max: 600)
        return rating == nil && said.isEmpty ? nil : Review(rating: rating, text: said)
    }
}

/// Mean in stars from 0 to 5; nil without a single rating.
func stars(_ reviews: [Review]) -> Double? {
    let all = reviews.compactMap(\.rating)
    return all.isEmpty ? nil : Double(all.reduce(0, +)) / Double(all.count) / 20
}
