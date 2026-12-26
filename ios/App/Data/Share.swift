// The twin of data/Share.kt: trip links, the hidden ends and the GPX file.
import Foundation

/// What is this near a hidden end is cut off (straight line).
let TRIM_M = 200.0
/// Below this hardly any way would be left after cutting.
private let MIN_LEFT_M = 100.0

/// The metre at which the line is `TRIM_M` away from its beginning for the first time; nil if it never is.
private func leaves(_ line: [LatLon], _ at: [Double]) -> Double? {
    let end = line[0]
    guard let i = line.firstIndex(where: { meters(end, $0) >= TRIM_M }), i >= 1 else { return nil }
    var inside = 0.0, outside = 1.0
    for _ in 0..<30 {
        let f = (inside + outside) / 2
        let p = [line[i - 1][0] + (line[i][0] - line[i - 1][0]) * f, line[i - 1][1] + (line[i][1] - line[i - 1][1]) * f]
        if meters(end, p) < TRIM_M { inside = f } else { outside = f }
    }
    return at[i - 1] + outside * (at[i] - at[i - 1])
}

/// What is left when both ends are hidden; nil if the way is too short for it.
private func inner(_ line: [LatLon]) -> (Double, Double)? {
    if line.count < 2 { return nil }
    let at = running(line)
    let back = Array(line.reversed())
    guard let from = leaves(line, at), let gone = leaves(back, running(back)) else { return nil }
    let to = at[at.count - 1] - gone
    return to - from >= MIN_LEFT_M ? (from, to) : nil
}

func canTrim(_ line: [LatLon]) -> Bool { inner(line) != nil }

/// On a round trip one end gives away the other.
func isLoop(_ line: [LatLon]) -> Bool { line.count > 1 && meters(line[0], line[line.count - 1]) < TRIM_M }

/// The visible stretch in metres after cutting.
func window(_ line: [LatLon], _ hideStart: Bool, _ hideEnd: Bool) -> (Double, Double) {
    let len = running(line).last ?? 0
    guard let (from, to) = inner(line) else { return (0, len) }
    let both = isLoop(line) && (hideStart || hideEnd)
    return (hideStart || both ? from : 0, hideEnd || both ? to : len)
}

func trim(_ line: [LatLon], _ hideStart: Bool, _ hideEnd: Bool) -> [LatLon] {
    let at = running(line)
    let (a, b) = window(line, hideStart, hideEnd)
    return a == 0 && b == at.last ? line : cut(line, at, a, b)
}

/// Highlights that lie neither in the cut part nor near a hidden end.
func visiblePois(_ route: Route, _ hideStart: Bool, _ hideEnd: Bool) -> [RoutePoi] {
    let (a, b) = window(route.line, hideStart, hideEnd)
    let len = running(route.line).last ?? 0
    var hidden: [LatLon] = []
    if a > 0, let first = route.line.first { hidden.append(first) }
    if b < len, let last = route.line.last { hidden.append(last) }
    return route.pois.filter { p in
        !p.name.trimmingCharacters(in: .whitespaces).isEmpty && p.m >= a && p.m <= b && !hidden.contains { meters($0, p.at) < TRIM_M }
    }
}

private let LINKS = "https://norobb.github.io/longcut/go/"
/// The code is stored to about a metre: cut a little more, so no point ends up inside the hidden circle.
private let ROUNDING_M = 2.0

func tripLink(_ code: String) -> String { "\(LINKS)#\(code)" }

/// The code of a trip link anywhere in `text`; empty for a trip link that lost it, nil without such a link.
func linkCode(_ text: String) -> String? {
    let pattern = #"(?:longcut://go/?|https://norobb\.github\.io/longcut/go/?(?:index\.html)?)(?:\?[^#\s]*)?(?:#([A-Za-z0-9_-]*)|(?![\w.-]))"#
    guard let link = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
          let found = link.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
    return Range(found.range(at: 1), in: text).map { String(text[$0]) } ?? ""
}

/// What goes into a link: the part the preview shows. A hidden end takes its highlights and, if it is the destination, the title with it.
func linkRequest(_ route: Route, _ profile: Profile, _ title: String, _ hideStart: Bool, _ hideEnd: Bool) -> ShareReq {
    let len = running(route.line).last ?? 0
    let (a, b) = window(route.line, hideStart, hideEnd)
    var sent = route
    if a > 0 || b < len { sent.pois = visiblePois(route, hideStart, hideEnd) }
    return ShareReq(route: sent, profile: profile, title: b < len ? "" : title,
                    fromM: a > 0 ? a + ROUNDING_M : nil, toM: b < len ? b - ROUNDING_M : nil)
}

private func xml(_ s: String) -> String {
    var out = ""
    for c in s.unicodeScalars {
        switch c {
        case "&": out += "&amp;"
        case "<": out += "&lt;"
        case ">": out += "&gt;"
        case "\"": out += "&quot;"
        case "'": out += "&apos;"
        // Control characters are not allowed in XML 1.0.
        default: if c >= " " || c == "\t" || c == "\n" { out.unicodeScalars.append(c) }
        }
    }
    return out
}

private func at(_ p: LatLon) -> String { String(format: "lat=\"%.6f\" lon=\"%.6f\"", p[0], p[1]) }

/// GPX 1.1 without times: waypoints, then one track.
func gpx(_ name: String, _ line: [LatLon], _ pois: [RoutePoi]) -> String {
    var out = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
    out += "<gpx version=\"1.1\" creator=\"Longcut\" xmlns=\"http://www.topografix.com/GPX/1/1\">\n"
    for p in pois { out += "  <wpt \(at(p.at))><name>\(xml(p.name))</name></wpt>\n" }
    out += "  <trk><name>\(xml(name))</name><trkseg>\n"
    for p in line { out += "    <trkpt \(at(p))/>\n" }
    out += "  </trkseg></trk>\n</gpx>\n"
    return out
}
