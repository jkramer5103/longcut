// Which language the speech input listens for: that of the app, in the form the recognizer knows.
import Foundation

/// The app's language in the region of the device if offered, else its usual one; nil if not offered at all.
func speechLocale(_ language: String, _ region: String?, _ supported: [String]) -> String? {
    let tags = supported.map { $0.replacingOccurrences(of: "_", with: "-") }.filter { $0.hasPrefix("\(language)-") }.sorted()
    let usual = ["en": "en-US", "ca": "ca-ES"][language] ?? "\(language)-\(language.uppercased())"
    for wanted in [region.map { "\(language)-\($0)" }, usual] {
        if let wanted, tags.contains(wanted) { return wanted }
    }
    return tags.first
}
