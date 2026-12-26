// The twin of data/Share.kt; so far only what the search needs to keep a trip link off the network.
import Foundation

/// The code of a trip link anywhere in `text`; empty for a trip link that lost it, nil without such a link.
func linkCode(_ text: String) -> String? {
    let pattern = #"(?:longcut://go/?|https://norobb\.github\.io/longcut/go/?(?:index\.html)?)(?:\?[^#\s]*)?(?:#([A-Za-z0-9_-]*)|(?![\w.-]))"#
    guard let link = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
          let found = link.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
    return Range(found.range(at: 1), in: text).map { String(text[$0]) } ?? ""
}
