// RouteLogicTest of the Android app, and the changes to a `Plan`.
import XCTest
@testable import Longcut

final class RouteLogicTests: XCTestCase {
    func testPastTimeMeansTomorrow() {
        let noon = 12 * 3600
        let utc = TimeZone(identifier: "UTC")!
        XCTAssertEqual(nextAt(noon, hour: 13, minute: 0, zone: utc), 13 * 3600)
        XCTAssertEqual(nextAt(noon, hour: 11, minute: 0, zone: utc), 86_400 + 11 * 3600)
        XCTAssertEqual(nextAt(noon, hour: 12, minute: 0, zone: utc), 86_400 + noon)
    }

    private func route(_ kind: Kind, _ s: Double) -> Route {
        Route(kind: kind, durS: s, lenM: 0, upM: 0, downM: 0, beauty: 0, line: [], segs: [])
    }

    func testExtraMatchesShownMinutes() {
        let direct = route(.direct, 1593) // 27 min
        let scenic = route(.scenic, 2171) // 36 min
        XCTAssertEqual(extraMinutes(scenic, [scenic, direct]), 9)
        XCTAssertNil(extraMinutes(direct, [scenic, direct]))
        XCTAssertNil(extraMinutes(scenic, [scenic]))
    }

    func testSharesAddUp() {
        let segs = [20, 38, 64, 65, 98].map { Seg(i: 0, beauty: $0, lenM: 10, durS: 1, f: []) }
        let shares = beautyShares(segs)
        XCTAssertEqual(shares.great, 20)
        XCTAssertEqual(shares.nice, 20)
        XCTAssertEqual(shares.plain, 10)
    }

    func testLineKeepsAspectAndStaysInside() {
        let p = fitLine([[0, 0], [1, 0]], 100, 50)
        XCTAssertEqual(p.map(\.x), [50, 50])
        XCTAssertEqual(p.map(\.y), [50, 0])
        let one = fitLine([[1, 1]], 100, 50)
        XCTAssertEqual(one.map(\.x), [50])
        XCTAssertEqual(one.map(\.y), [25])
    }

    func testWishAndTripChoices() {
        let a = Hit(name: "A", at: [1, 1]), b = Hit(name: "B", at: [2, 2])
        let way = Plan(to: a, seed: 3, via: [a])
        let wished = way.wished(likes: [.sea], via: [], minutes: 10, now: 100)
        XCTAssertEqual(wished.likes, [.sea])
        XCTAssertEqual(wished.via, [a])
        XCTAssertEqual(wished.arriveBy, 700)
        XCTAssertEqual(way.wished(likes: [], via: [b], minutes: nil, now: 100).via, [b])
        let loop = Plan(roundMin: 30, seed: 3).wished(likes: [], via: [b], minutes: 60, now: 100)
        XCTAssertEqual(loop.roundMin, 60)
        XCTAssertEqual(loop.seed, 0)
        XCTAssertNil(loop.arriveBy)
        XCTAssertEqual(loop.toggling(.sea).toggling(.sea).likes, [])
        XCTAssertEqual(Plan(via: [a, b]).dropping(via: 0).via, [b])
    }

    func testRequests() {
        var settings = Settings()
        settings.avoid = [.toll, .ferry]
        var plan = Plan(to: Hit(name: "A", at: [1, 2]), arriveBy: 50, likes: [.sea])
        let r = plan.routeRequest(from: [0, 0], settings: settings, now: 100)
        XCTAssertEqual(r.to, [1, 2])
        XCTAssertEqual(r.maxS, 0) // already late
        XCTAssertEqual(r.avoid, [.ferry]) // toll is for cars only
        XCTAssertEqual(r.taste[Feat.sea], 0.6)
        plan.to = nil
        XCTAssertEqual(plan.routeRequest(from: [3, 4], settings: settings, now: 100).to, [3, 4])
        let loop = Plan(roundMin: 60, seed: 2).roundRequest(from: [0, 0], settings: settings, now: 100)
        XCTAssertEqual(loop.durS, 3600)
        XCTAssertEqual(loop.seed, 2)
    }
}
