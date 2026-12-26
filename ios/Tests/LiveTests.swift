// The twin of live/LiveTest.kt, on the same canned answers.
import XCTest
@testable import Longcut

private let NOW = ISO8601DateFormatter().date(from: "2026-12-25T18:00:00Z")!
private let GERMANY = BBox(south: 47, west: 5, north: 55, east: 15)
private let SPAIN = BBox(south: 35, west: -10, north: 44, east: 5)
private let DUTCH = BBox(south: 50, west: 3, north: 54, east: 8)
private let NEW_YORK = BBox(south: 40.4, west: -74.3, north: 40.9, east: -73.6)

#if os(Linux)
/// No Compression framework here: the gzip program unpacks; without the trailer it complains, after writing all.
private let inflate: Inflate = { next, sink in
    let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
    var data = Data([0x1f, 0x8b, 8, 0, 0, 0, 0, 0, 0, 0])
    while let block = try next() { data.append(block) }
    try data.write(to: file)
    let process = Process(), pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: "/bin/gzip")
    process.arguments = ["-dc", file.path]
    process.standardOutput = pipe
    process.standardError = Pipe()
    try process.run()
    try sink(pipe.fileHandleForReading.readDataToEndOfFile())
    process.waitUntilExit()
}
#else
private let inflate = liveInflate
#endif

private func serving(_ body: Data, status: Int = 200) -> LiveHttp {
    { _, _, _ in HttpReply(status: status, body: body) }
}

private func serving(_ body: String) -> LiveHttp { serving(Data(body.utf8)) }

private func events(_ source: any LiveSource, _ box: BBox) async -> [LiveEvent] {
    if case .data(let events, _) = await source.fetch(box) { return events }
    XCTFail("\(source.id) failed")
    return []
}

private func failure(_ source: any LiveSource, _ box: BBox) async -> SourceFailure? {
    if case .failure(let reason) = await source.fetch(box) { return reason }
    return nil
}

private final class Seen: @unchecked Sendable {
    var urls: [String] = []
    var headers: [[String: String]] = []
    var time = NOW
    var broken = false
}

final class LiveTests: XCTestCase {
    func testAutobahnAsksEveryServicePerRoad() async throws {
        let seen = Seen()
        let warning = try resource("autobahn-warning.json"), works = try resource("autobahn-roadworks.json")
        let source = AutobahnSource(roads: { ["A 1", "B27", "A1"] }, http: { url, _, _ in
            seen.urls.append(url)
            let body = url.hasSuffix("closure") ? Data(#"{"closure":[]}"#.utf8) : url.hasSuffix("warning") ? warning : works
            return HttpReply(status: 200, body: body)
        }, clock: { NOW })
        let found = await events(source, GERMANY)
        XCTAssertEqual(seen.urls, ["warning", "roadworks", "closure"].map { "https://verkehr.autobahn.de/o/autobahn/A1/services/\($0)" })
        // The roadworks of the example file only begin in 2027.
        XCTAssertTrue(!found.contains { $0.kind == .works })
        let jams = found.filter { $0.kind == .jam }
        XCTAssertEqual(jams.count, 1)
        XCTAssertEqual(jams.first?.delayS, 660)
        XCTAssertEqual(jams.first?.road, "A1")
        XCTAssertTrue((jams.first?.line.count ?? 0) > 1)
    }

    func testNycKeepsOnlyFreshSlowLinks() async throws {
        let body = """
        [
            {"id":"1","status":"0","speed":"5","travel_time":"100","data_as_of":"2026-12-25T12:50:00.000",
             "link_points":"40.63,-74.14 40.629,-74.141 40.62,-7"},
            {"id":"2","status":"0","speed":"45","travel_time":"100","data_as_of":"2026-12-25T12:50:00.000","link_points":"40.63,-74.14"},
            {"id":"3","status":"-101","speed":"0","travel_time":"0","data_as_of":"2026-12-25T12:50:00.000","link_points":"40.63,-74.14"},
            {"id":"4","status":"0","speed":"5","travel_time":"100","data_as_of":"2026-12-25T12:20:00.000","link_points":"40.63,-74.14"}
        ]
        """
        let jams = await events(NycSpeedSource(http: serving(body), clock: { NOW }), NEW_YORK)
        XCTAssertEqual(jams.map(\.id), ["1"])
        XCTAssertEqual(jams.first?.delayS, 80)
        XCTAssertEqual(jams.first?.line.count, 2)
        let real = await events(NycSpeedSource(http: serving(try resource("nyc-speeds.json")), clock: { NOW }), NEW_YORK)
        XCTAssertTrue(real.isEmpty)
    }

    func testDgtReadsLinesAndClosures() async throws {
        let found = await events(DgtSource(http: serving(try resource("dgt-situations.xml")), clock: { NOW }), SPAIN)
        XCTAssertEqual(found.count, 3)
        XCTAssertTrue(found.contains { $0.closed && $0.kind == .closure && $0.road != nil })
        // "from" stands behind "to" in the file and has to end up in front.
        XCTAssertEqual(found.first { $0.closed }?.line.first?[0] ?? 0, 41.34348, accuracy: 1e-5)
    }

    func testNdwReadsGzipAndSkipsRecordsWithoutCoordinates() async throws {
        let source = NdwSource(http: serving(try resource("ndw-actueel-beeld.xml.gz")), inflate: inflate, clock: { NOW })
        let found = await events(source, DUTCH)
        XCTAssertTrue(found.contains { $0.kind == .jam && $0.line.count > 2 })
        XCTAssertTrue(found.contains { $0.closed })
        XCTAssertEqual(found.count, 4)
    }

    func testBrokenEmptyHugeAndHostileAnswersFail() async {
        let hostile = """
        <?xml version="1.0"?><!DOCTYPE a [<!ENTITY x SYSTEM "file:///etc/hostname">]>
        <a><publicationTime>&x;</publicationTime></a>
        """
        for body in ["", "<broken", "<html></html>", hostile] {
            let reason = await failure(DgtSource(http: serving(body)), SPAIN)
            XCTAssertEqual(reason, .invalid, body)
        }
        let endless = Data("<a>".utf8) + Data(repeating: UInt8(ascii: " "), count: 16 << 20)
        let huge = await failure(DgtSource(http: serving(endless)), SPAIN)
        XCTAssertEqual(huge, .tooLarge)
        let error = await failure(DgtSource(http: serving(Data(), status: 500)), SPAIN)
        XCTAssertEqual(error, .http)
        let shape = await failure(TomTomSource(apiKey: { "k" }, http: serving("[]")), SPAIN)
        XCTAssertEqual(shape, .invalid)
    }

    func testCachesThreeMinutesThenRevalidates() async throws {
        let seen = Seen()
        let body = try resource("dgt-situations.xml")
        let source = DgtSource(http: { _, headers, _ in
            seen.headers.append(headers)
            return seen.headers.count == 1 ? HttpReply(status: 200, headers: ["etag": "v1"], body: body) : HttpReply(status: 304)
        }, clock: { seen.time })
        let first = await events(source, SPAIN)
        seen.time = NOW.addingTimeInterval(120)
        _ = await events(source, SPAIN)
        XCTAssertEqual(seen.headers.count, 1)
        seen.time = NOW.addingTimeInterval(200)
        let later = await events(source, SPAIN)
        XCTAssertEqual(later, first)
        XCTAssertEqual(seen.headers.last?["If-None-Match"], "v1")
    }

    func testTomtomSendsRoundedBoxAndKeyOnlyInHeader() async {
        let seen = Seen()
        _ = await events(TomTomSource(apiKey: { "my-key" }, http: { url, headers, _ in
            seen.urls.append(url)
            seen.headers.append(headers)
            return HttpReply(status: 200, body: Data(#"{"incidents":[]}"#.utf8))
        }), BBox(south: 40.01, west: -74.01, north: 40.09, east: -73.91))
        XCTAssertEqual(seen.headers.first?["TomTom-Api-Key"], "my-key")
        XCTAssertFalse(seen.urls.first?.contains("my-key") ?? true)
        XCTAssertTrue(seen.urls.first?.contains("bbox=-74.1,40.0,-73.9,40.1") ?? false)
        let missing = await failure(TomTomSource(apiKey: { "" }), SPAIN)
        XCTAssertEqual(missing, .missingKey)
    }

    private struct Fixed: LiveSource {
        let id: String
        let found: [LiveEvent]
        let seen: Seen
        func covers(_ box: BBox) -> Bool { true }
        func fetch(_ box: BBox) async -> FetchResult { seen.broken ? .failure(.network) : .data(found, at: NOW) }
    }

    @MainActor func testRepositoryMergesDoublesAndKeepsOldEventsOnFailure() async {
        func event(_ source: String, _ lat: Double) -> LiveEvent {
            LiveEvent(id: "\(source)-\(lat)", kind: .jam, line: [[lat, 0.5]], source: source)
        }
        let seen = Seen()
        let repository = LiveRepository([Fixed(id: "a", found: [event("a", 0.5)], seen: seen),
                                         Fixed(id: "b", found: [event("b", 0.5001), event("b", 0.6)], seen: seen)])
        let box = BBox(south: 0, west: 0, north: 1, east: 1)
        await repository.refresh(box)
        XCTAssertEqual(repository.events.map(\.id), ["a-0.5", "b-0.6"])
        seen.broken = true
        await repository.refresh(box)
        XCTAssertEqual(repository.events.count, 2)
        XCTAssertEqual(repository.state.sources["a"], SourceState(updated: NOW, failure: .network))
    }
}

// The two camera drives of LiveTest.kt are in DriveTests.
final class CameraLawTests: XCTestCase {
    func testLawIsOffWhereProhibitedOrUnknown() {
        for c in ["DE", "CH", "FR", "IT", "XX"] { XCTAssertFalse(CameraLaw.enabledByDefault(c)) }
        for c in ["ES", "GB", "NL", "US"] { XCTAssertTrue(CameraLaw.enabledByDefault(c)) }
        XCTAssertEqual(CameraLaw.forCountry("ZZ").use, .unsubstantiated)
        XCTAssertNotNil(CameraLaw.forCountry("de").source)
    }
}
