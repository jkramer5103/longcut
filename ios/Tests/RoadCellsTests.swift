import Foundation
import XCTest
@testable import Longcut

/// The synthetic residential links from tools/online-test.mjs, including RD5 checksums.
/// The first link ends in a different cell. Neither record alone spans the trip.
private actor RoadFixture {
    enum Fault { case wholeFile, changed, wrongRange, corrupt }
    private var fault: Fault?
    private(set) var requests = 0

    init(_ fault: Fault? = nil) { self.fault = fault }

    func read(_ url: String, _ headers: [String: String], _ size: Int) throws -> HttpReply {
        requests += 1
        XCTAssertEqual(url, "https://brouter.de/brouter/segments4/E0_N0.rd5")
        XCTAssertEqual(headers["Accept-Encoding"], "identity")
        let span = try XCTUnwrap(headers["Range"]).dropFirst(6)
        var data = Data()
        switch span {
        case "0-199":
            XCTAssertNil(headers["If-Match"])
            data = Data(repeating: 0, count: 200)
            data[1] = 11
            data[6] = 0x10
            data[7] = 0xE8 // 200 header + 4096 index + two 16-byte cells
        case "200-4295":
            XCTAssertEqual(headers["If-Match"], "v1")
            data = Data([0, 0, 16, 16])
            for _ in 1..<1024 { data.append(contentsOf: [0, 0, 16, 32]) }
        case "4296-4311":
            data = Data([180, 63, 244, 35, 147, 6, 80, 248, 1, 96, 238, 12, 101, 190, 221, 25])
        case "4312-4327":
            data = Data([180, 63, 164, 98, 214, 86, 80, 248, 1, 96, 238, 12, 87, 235, 105, 43])
        default: throw HttpError()
        }
        XCTAssertEqual(data.count, size)
        if size == 16 {
            XCTAssertEqual(headers["If-Match"], "v1")
            defer { fault = nil }
            switch fault {
            case .wholeFile: return HttpReply(status: 200, body: data)
            case .changed: return HttpReply(status: 206, headers: ["etag": "v2", "content-range": "bytes \(span)/4328"], body: data)
            case .wrongRange: return HttpReply(status: 206, headers: ["etag": "v1", "content-range": "bytes 0-15/4328"], body: data)
            case .corrupt: data[2] ^= 1
            case nil: break
            }
        }
        return HttpReply(status: 206, headers: ["etag": "v1", "content-range": "bytes \(span)/4328"], body: data)
    }
}

final class RoadCellsTests: XCTestCase {
    private let from = [0.015, 0.0292], to = [0.015, 0.0348]

    func testCoverageAcrossFilesAndStops() throws {
        let cells = try RoadCell.corridor([[51.5, -0.003], [51.505, 0.003]])
        XCTAssertEqual(cells.count, 4)
        XCTAssertEqual(Set(cells.map(\.file)), ["W5_N50.rd5", "E0_N50.rd5"])
        let via = [0.1, 0.032]
        XCTAssertTrue(try RoadCell.corridor([from, via, to]).contains(RoadCell.containing(via)))
        XCTAssertGreaterThan(try RoadCell.corridor([from], loopRadius: 4000).count, 2)
        XCTAssertThrowsError(try RoadCell.corridor([from, [45, 10]]))
        XCTAssertThrowsError(try RoadCell.corridor([[.nan, 0], to]))
        XCTAssertThrowsError(try RoadCell.corridor([[]]))
    }

    func testJoinRouteAndReuseWithoutARegion() async throws {
        let fixture = RoadFixture()
        let planner = RoadPlanner(store: RoadStore { try await fixture.read($0, $1, $2) })
        let request = RouteReq(from: from, to: to, profile: .foot, taste: Array(repeating: 0, count: Feat.count), time: 1782040000)
        for _ in 0..<2 {
            let answer = try await planner.plan(points: [from, to], profile: .foot, country: "DE") { core in
                try await core.route(request)
            }
            XCTAssertEqual(answer.region, "corridor")
            XCTAssertEqual(try XCTUnwrap(answer.routes.first).lenM, 623, accuracy: 10)
        }
        let count = await fixture.requests
        XCTAssertEqual(count, 4, "one shared header, one shared index and two records")
    }

    func testRejectsUnusableResponsesAndCanRetry() async throws {
        for fault in [RoadFixture.Fault.wholeFile, .changed, .wrongRange, .corrupt] {
            let fixture = RoadFixture(fault)
            let store = RoadStore { try await fixture.read($0, $1, $2) }
            let id = try RoadCell.containing(from)
            do {
                _ = try await store.cell(id)
                XCTFail("Accepted \(fault)")
            } catch is HttpError {}
            let retry = try await store.cell(id)
            XCTAssertEqual(retry.count, 12)
        }
    }

    func testLivePlanningTime() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LONGCUT_LIVE_TEST"] == "1", "Requires public data services")
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let core = Core(root: root)
        let start = ContinuousClock.now
        func address(_ query: String, near: LatLon?) async throws -> Hit {
            let hits = try await online(query, near, "en")
            return try XCTUnwrap(enterTarget(query, [], hits))
        }
        let a = try await address("Pariser Platz 1 Berlin", near: nil)
        async let warm: Void = RoadPlanner.shared.warm(a.at)
        let b = try await address("Alexanderplatz 1 Berlin", near: a.at)
        let request = RouteReq(from: a.at, to: b.at, profile: .foot, taste: Array(repeating: 0, count: Feat.count), time: 1782040000)
        let first = try await core.route(request, online: true, country: "DE")
        let again = ContinuousClock.now
        let repeatTrip = try await core.route(request, online: true, country: "DE")
        print("Addresses and first routes \(start.duration(to: again)), repeat \(again.duration(to: .now))")
        _ = await warm
        XCTAssertFalse(first.routes.isEmpty)
        XCTAssertEqual(first.routes, repeatTrip.routes)
        XCTAssertTrue(try core.regions().isEmpty)
    }
}
