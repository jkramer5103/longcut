// The twin of live/LiveSources.kt: where traffic messages come from.
import Foundation

func livePoint(_ lat: Double?, _ lon: Double?) -> LatLon? {
    guard let lat, let lon, (-90...90).contains(lat), (-180...180).contains(lon) else { return nil }
    return [lat, lon]
}

private let isoPlain = ISO8601DateFormatter()
private let isoFraction: ISO8601DateFormatter = {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return f
}()

/// A time with its offset.
func instant(_ value: String?) -> Date? { value.flatMap { isoPlain.date(from: $0) ?? isoFraction.date(from: $0) } }

private func json(_ body: Data) throws -> Any { try JSONSerialization.jsonObject(with: body, options: .fragmentsAllowed) }
private func obj(_ v: Any?) -> [String: Any]? { v as? [String: Any] }

/// The content of a JSON string, number or boolean.
private func str(_ v: Any?) -> String? {
    if let s = v as? String { return s }
    guard let n = v as? NSNumber else { return nil }
    if jsonNumber(n) == nil { return n.boolValue ? "true" : "false" }
    return n.stringValue
}

private func num(_ v: Any?) -> Double? { str(v).flatMap(Double.init) }

/// A number as whole seconds; nil for what no `Int` holds.
private func whole(_ v: Double?) -> Int? { v.flatMap { abs($0) < 1e9 ? Int($0.rounded()) : nil } }

/// GeoJSON: longitude first, then latitude; one point or a line.
private func geoJson(_ geometry: [String: Any]?) -> [LatLon] {
    guard let coordinates = geometry?["coordinates"] as? [Any] else { return [] }
    let points: [Any] = str(geometry?["type"]) == "Point" ? [coordinates] : coordinates
    return points.compactMap { p -> LatLon? in
        guard let p = p as? [Any], p.count >= 2 else { return nil }
        return livePoint(num(p[1]), num(p[0]))
    }
}

final class AutobahnSource: HttpLiveSource, @unchecked Sendable {
    private let roads: @Sendable () -> [String]

    init(roads: @escaping @Sendable () -> [String], http: @escaping LiveHttp = defaultHttp, inflate: @escaping Inflate = liveInflate,
         clock: @escaping @Sendable () -> Date = { Date() }) {
        self.roads = roads
        super.init("autobahn", BBox(south: 47.2, west: 5.8, north: 55.1, east: 15.1), 4 << 20, http, inflate, clock)
    }

    override func urls(_ box: BBox) -> [[String]] {
        var seen: [String] = []
        for road in roads().map({ $0.replacingOccurrences(of: " ", with: "") })
        where road.range(of: "^A[0-9]{1,3}$", options: .regularExpression) != nil && !seen.contains(road) {
            seen.append(road)
        }
        return seen.prefix(6).map { road in
            ["warning", "roadworks", "closure"].map { "https://verkehr.autobahn.de/o/autobahn/\(road)/services/\($0)" }
        }
    }

    override func parse(_ url: String, _ body: Data) throws -> [LiveEvent] {
        let service = String(url.split(separator: "/").last ?? "")
        guard let items = obj(try json(body))?[service] as? [Any] else { throw InvalidFeed() }
        return items.compactMap { item -> LiveEvent? in
            // Announced ones have no readable beginning and must not close anything yet.
            guard let o = obj(item), str(o["future"]) != "true" else { return nil }
            var line = geoJson(obj(o["geometry"]))
            if line.isEmpty, let p = livePoint(num(obj(o["coordinate"])?["lat"]), num(obj(o["coordinate"])?["long"])) { line = [p] }
            let closed = str(o["isBlocked"]) == "true"
            let delay = whole(num(o["delayTimeValue"]).map { $0 * 60 })
            let traffic = str(o["abnormalTrafficType"]) ?? ""
            let accident = (o["description"] as? [Any] ?? []).contains { str($0) == "- Unfall" }
            let kind: LiveKind = closed || service == "closure" ? .closure
                : service == "roadworks" ? .works
                : accident ? .accident
                : ["STATIONARY_TRAFFIC", "QUEUING_TRAFFIC", "SLOW_TRAFFIC"].contains(traffic) || (delay ?? 0) > 0 ? .jam
                : .hazard
            guard let key = str(o["identifier"]), !line.isEmpty else { return nil }
            let road = str(o["title"]).map { $0.prefix { $0 != "|" }.trimmingCharacters(in: .whitespaces) }
            return LiveEvent(id: key, kind: kind, line: line, delayS: delay, closed: kind == .closure,
                             from: instant(str(o["startTimestamp"])), road: road,
                             text: str(o["subtitle"])?.trimmingCharacters(in: .whitespaces), source: id)
        }
    }
}

private func newYorkTime(_ value: String) -> Date? {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = TimeZone(identifier: "America/New_York")
    for format in ["yyyy-MM-dd'T'HH:mm:ss.SSS", "yyyy-MM-dd'T'HH:mm:ss"] {
        f.dateFormat = format
        if let date = f.date(from: value) { return date }
    }
    return nil
}

final class NycSpeedSource: HttpLiveSource, @unchecked Sendable {
    init(http: @escaping LiveHttp = defaultHttp, inflate: @escaping Inflate = liveInflate,
         clock: @escaping @Sendable () -> Date = { Date() }) {
        super.init("nyc", BBox(south: 40.4, west: -74.3, north: 40.95, east: -73.65), 4 << 20, http, inflate, clock)
    }

    override func urls(_ box: BBox) -> [[String]] {
        [["https://data.cityofnewyork.us/resource/i4gi-tjb9.json?$where=status%3D%270%27&$limit=5000"]]
    }

    override func current(_ event: LiveEvent, _ now: Date) -> Bool {
        event.updated.map { abs(now.timeIntervalSince($0)) < 30 * 60 } ?? false
    }

    override func parse(_ url: String, _ body: Data) throws -> [LiveEvent] {
        guard let items = try json(body) as? [Any] else { throw InvalidFeed() }
        return items.compactMap { item -> LiveEvent? in
            guard let o = obj(item), str(o["status"]) == "0" else { return nil }
            // shortcut: the feed knows no free speed; a jam below 10 mph, the loss counted against 25 mph.
            guard let speed = num(o["speed"]), speed < 10,
                  let updated = str(o["data_as_of"]).flatMap(newYorkTime), let key = str(o["id"]) else { return nil }
            let line = linkPoints(str(o["link_points"]) ?? "")
            if line.isEmpty { return nil }
            return LiveEvent(id: key, kind: .jam, line: line, delayS: whole(num(o["travel_time"]).map { $0 * (1 - speed / 25) }),
                             road: str(o["link_name"]), source: id, updated: updated)
        }
    }

    /// The feed cuts long lines off in the middle of a number; at the first jump it is over.
    private func linkPoints(_ value: String) -> [LatLon] {
        var line: [LatLon] = []
        for token in value.split(whereSeparator: \.isWhitespace) {
            let parts = token.split(separator: ",", omittingEmptySubsequences: false)
            guard let next = livePoint(Double(parts[0]), parts.count > 1 ? Double(parts[1]) : nil) else { break }
            if let last = line.last, abs(last[0] - next[0]) > 0.05 || abs(last[1] - next[1]) > 0.05 { break }
            line.append(next)
        }
        return line
    }
}

/// The user's key; it only stands in the head of the request. TomTom refuses boxes over 10 000 km².
final class TomTomSource: HttpLiveSource, @unchecked Sendable {
    private let apiKey: @Sendable () -> String

    init(apiKey: @escaping @Sendable () -> String, http: @escaping LiveHttp = defaultHttp, inflate: @escaping Inflate = liveInflate,
         clock: @escaping @Sendable () -> Date = { Date() }) {
        self.apiKey = apiKey
        super.init("tomtom", nil, 4 << 20, http, inflate, clock)
    }

    override func urls(_ box: BBox) -> [[String]] {
        [["https://api.tomtom.com/maps/orbis/traffic/incidents/details?apiVersion=2"
            + "&bbox=\(box.west),\(box.south),\(box.east),\(box.north)&timeValidity=present"]]
    }

    override func requestHeaders() -> [String: String] {
        ["TomTom-Api-Key": apiKey(), "TomTom-Api-Version": "2",
         "Attributes": "incidents(type,geometry(type,coordinates),properties(id,iconCategory,startTime,endTime,"
            + "delayInSeconds,roadNumbers,events(description)))"]
    }

    override func fetch(_ box: BBox) async -> FetchResult {
        if apiKey().trimmingCharacters(in: .whitespaces).isEmpty { return .failure(.missingKey) }
        return await super.fetch(box)
    }

    override func parse(_ url: String, _ body: Data) throws -> [LiveEvent] {
        guard let items = obj(try json(body))?["incidents"] as? [Any] else { throw InvalidFeed() }
        return items.compactMap { item -> LiveEvent? in
            guard let o = obj(item), let p = obj(o["properties"]), let key = str(p["id"]) else { return nil }
            let category = str(p["iconCategory"])
            let kind: LiveKind = switch category {
            case "jam": .jam
            case "roadWorks": .works
            case "roadClosed": .closure
            case "accident": .accident
            default: .hazard
            }
            let line = geoJson(obj(o["geometry"]))
            if line.isEmpty { return nil }
            return LiveEvent(id: key, kind: kind, line: line, delayS: whole(num(p["delayInSeconds"])),
                             closed: category == "roadClosed", from: instant(str(p["startTime"])), until: instant(str(p["endTime"])),
                             road: str((p["roadNumbers"] as? [Any])?.first),
                             text: str(obj((p["events"] as? [Any])?.first)?["description"]), source: id)
        }
    }
}

final class DgtSource: HttpLiveSource, @unchecked Sendable {
    init(http: @escaping LiveHttp = defaultHttp, inflate: @escaping Inflate = liveInflate,
         clock: @escaping @Sendable () -> Date = { Date() }) {
        super.init("dgt", BBox(south: 27.6, west: -18.2, north: 43.9, east: 4.4), 16 << 20, http, inflate, clock)
    }

    override func urls(_ box: BBox) -> [[String]] { [["https://nap.dgt.es/datex2/v3/dgt/SituationPublication/datex2_v37.xml"]] }
    override func parse(_ url: String, _ body: Data) throws -> [LiveEvent] { try parseDatex(body, id) }
}

final class NdwSource: HttpLiveSource, @unchecked Sendable {
    init(http: @escaping LiveHttp = defaultHttp, inflate: @escaping Inflate = liveInflate,
         clock: @escaping @Sendable () -> Date = { Date() }) {
        super.init("ndw", BBox(south: 50.7, west: 3.3, north: 53.7, east: 7.3), 16 << 20, http, inflate, clock)
    }

    override func urls(_ box: BBox) -> [[String]] { [["https://opendata.ndw.nu/actueel_beeld.xml.gz"]] }
    override func parse(_ url: String, _ body: Data) throws -> [LiveEvent] { try parseDatex(body, id) }
}

extension LiveRepository {
    /// Planning and guidance share messages and cache. The TomTom key is read with every fetch.
    static func standard(apiKey: @escaping @Sendable () -> String) -> LiveRepository {
        let roads = Roads()
        return LiveRepository([AutobahnSource(roads: { roads.value }), DgtSource(), NdwSource(), NycSpeedSource(),
                               TomTomSource(apiKey: apiKey)], roads: roads)
    }
}
