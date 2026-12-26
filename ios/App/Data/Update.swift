// The twin of data/Update.kt. iOS cannot install a build itself: a newer release is only shown, with its page.
// The Android choices of channel and APK variant have no place here.
import Foundation

/// Here and only here: where new versions of the app come from.
let LATEST_URL = "https://api.github.com/repos/norobb/longcut/releases/latest"
private let RELEASES = "https://github.com/norobb/longcut/releases/"

let APP_VERSION = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
#if DEBUG
let SHOWN_VERSION = "\(APP_VERSION) debug"
#else
let SHOWN_VERSION = APP_VERSION
#endif

struct Release: Equatable, Sendable {
    let version: String
    let notes: String
    /// The release page.
    let url: String
}

private func numbers(_ version: String) -> [Int]? {
    var s = Substring(version)
    if s.hasPrefix("v") { s = s.dropFirst() }
    var out: [Int] = []
    while out.count < 3 {
        if !out.isEmpty {
            guard s.first == "." else { return nil }
            s = s.dropFirst()
        }
        let digits = s.prefix { $0.isASCII && $0.isNumber }
        guard (1...4).contains(digits.count), let n = Int(digits) else { return nil }
        out.append(n)
        s = s.dropFirst(digits.count)
    }
    return out
}

/// A `tag` like "v1.2.0" against the own version; what cannot be read is never newer.
func isNewer(_ tag: String, _ current: String) -> Bool {
    guard let a = numbers(tag), let b = numbers(current), let i = a.indices.first(where: { a[$0] != b[$0] }) else { return false }
    return a[i] > b[i]
}

/// A newer release than `current`, from GitHub's answer; nil when there is nothing to offer.
func parseRelease(_ bytes: Data, _ current: String) -> Release? {
    guard let o = (try? JSONSerialization.jsonObject(with: bytes)) as? [String: Any],
          let tag = o["tag_name"] as? String, isNewer(tag, current),
          let url = o["html_url"] as? String, url.hasPrefix(RELEASES), !url.contains("..") else { return nil }
    let body = (o["body"] as? String ?? "").replacingOccurrences(of: "\r\n", with: "\n")
    let notes = body.components(separatedBy: "\n").map { clean($0, max: 200) }.joined(separator: "\n")
        .trimmingCharacters(in: .whitespacesAndNewlines)
    return Release(version: tag.hasPrefix("v") ? String(tag.dropFirst()) : tag, notes: String(notes.prefix(2000)), url: url)
}

/// GitHub's answer; "no release yet" (404) is simply nothing.
@Sendable func latestRelease(_ url: String) async throws -> Data? {
    let reply = try await request(url, headers: ["Accept": "application/vnd.github+json"], max: 1 << 20)
    switch reply.status {
    case 200: return reply.body
    case 404: return nil
    default: throw HttpError()
    }
}
