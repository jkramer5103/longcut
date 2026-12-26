// The twin of live/DatexParser.kt: DATEX II as a stream, message by message.
import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

func parseDatex(_ data: Data, _ source: String) throws -> [LiveEvent] {
    // Without a DTD there are no entities, neither foreign nor self-inflating ones. A zero byte would mean an
    // encoding in which this search finds nothing.
    if data.contains(0) || data.range(of: Data("<!DOCTYPE".utf8)) != nil { throw InvalidFeed() }
    let handler = DatexHandler(source)
    let parser = XMLParser(data: data)
    parser.shouldProcessNamespaces = true
    parser.shouldResolveExternalEntities = false
    parser.delegate = handler
    // A foreign or empty document must not count as a free road.
    guard parser.parse(), handler.datex else { throw InvalidFeed() }
    return handler.events
}

private struct Record {
    let id: String
    let type: String
    var points: [LatLon] = []
    var updated: String? = nil
    var from: String? = nil
    var until: String? = nil
    var road: String? = nil
    var text: String? = nil
    var cause: String? = nil
    var management: String? = nil
    var delay: Int? = nil
    var suspended = false

    func event(_ source: String) -> LiveEvent? {
        if suspended || points.isEmpty { return nil }
        let closed = management == "roadClosed" || management == "carriagewayClosures"
        let kind: LiveKind = closed ? .closure
            : type == "AbnormalTraffic" ? .jam
            : type == "Accident" ? .accident
            : type == "MaintenanceWorks" || type == "ConstructionWorks" || cause == "roadMaintenance" ? .works
            : .hazard
        return LiveEvent(id: id, kind: kind, line: points, delayS: delay, closed: closed, from: instant(from),
                         until: instant(until), road: road, text: text, source: source, updated: instant(updated))
    }
}

private final class DatexHandler: NSObject, XMLParserDelegate {
    private let source: String
    var events: [LiveEvent] = []
    var datex = false
    private var record: Record?
    private var value = ""
    private var length = 0
    private var latitude: Double?
    private var comment = false
    private var atStart = false

    init(_ source: String) { self.source = source }

    private func clear() {
        value = ""
        length = 0
    }

    func parser(_ parser: XMLParser, didStartElement element: String, namespaceURI: String?, qualifiedName: String?,
                attributes: [String: String] = [:]) {
        clear()
        switch element {
        case "publicationTime": datex = true
        case "situationRecord":
            let type = attributes.first { $0.key == "type" || $0.key.hasSuffix(":type") }?.value ?? ""
            record = Record(id: attributes["id"] ?? "", type: String(type.split(separator: ":").last ?? ""))
        case "generalPublicComment": comment = true
        // In TPEG stretches "to" stands before "from".
        case "from": atStart = true
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if length >= 100_000 { return }
        value += string
        length += string.utf8.count
    }

    func parser(_ parser: XMLParser, foundCDATA block: Data) {
        self.parser(parser, foundCharacters: String(decoding: block, as: UTF8.self))
    }

    func parser(_ parser: XMLParser, didEndElement element: String, namespaceURI: String?, qualifiedName: String?) {
        if record == nil { return }
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        clear()
        switch element {
        case "latitude": latitude = Double(text)
        case "longitude":
            if let p = livePoint(latitude, Double(text)) {
                let at = atStart ? 0 : record?.points.count ?? 0
                record?.points.insert(p, at: at)
            }
        case "posList":
            let numbers = text.split(whereSeparator: \.isWhitespace)
            for i in stride(from: 0, to: numbers.count - 1, by: 2) {
                if let p = livePoint(Double(numbers[i]), Double(numbers[i + 1])) { record?.points.append(p) }
            }
        case "from": atStart = false
        case "situationRecordVersionTime": record?.updated = text
        case "overallStartTime": record?.from = text
        case "overallEndTime": record?.until = text
        case "validityStatus": record?.suspended = text == "suspended"
        case "roadName", "roadNumber": if !text.isEmpty { record?.road = text }
        case "value": if comment && record?.text == nil && !text.isEmpty { record?.text = String(text.prefix(300)) }
        case "generalPublicComment": comment = false
        case "causeType": record?.cause = text
        case "roadOrCarriagewayOrLaneManagementType": record?.management = text
        case "delayTimeValue":
            record?.delay = Double(text).flatMap { $0 >= 0.5 && $0 < 1e9 ? Int($0.rounded()) : nil }
        case "situationRecord":
            if events.count < 20_000, let event = record?.event(source) { events.append(event) }
            record = nil
        default: break
        }
    }
}
