// The links of the home screen widget "Just head out", in place of the intent of widget/RoundWidget.kt.
import Foundation

let ROUND_MINUTES = [30, 60, 90]

func roundURL(_ min: Int) -> URL { URL(string: "longcut://round/\(min)")! }

/// Only the durations the widget offers; nil for anything else.
func roundLinkMinutes(_ link: String) -> Int? {
    let prefix = "longcut://round/"
    guard link.hasPrefix(prefix), let min = Int(link.dropFirst(prefix.count)), ROUND_MINUTES.contains(min) else { return nil }
    return min
}
