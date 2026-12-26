// PlaceTest of the Android app.
import XCTest
@testable import Longcut

final class PlaceTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC")!
    /// 2026-12-14.
    private var monday: Int { localTime("2026-12-14T00:00")! / 86400 }

    private func place(_ open: Open, next: String? = nil) -> Place { Place(id: "x", at: [0, 0], open: open, next: next) }

    /// Plays the core: open within the spans, nothing after; `unknown` is an unreadable day.
    private func days(_ open: [(String, String)], unknown: Int? = nil) async -> [[HourSpan]?] {
        let spans = open.map { (from: localTime($0.0)!, to: localTime($0.1)!, next: $0.1, start: $0.0) }
        let w = await week(monday, utc) { t, _ -> Place? in
            let here = spans.first { t >= $0.from && t < $0.to }
            let next = here?.next ?? spans.first { $0.from > t }?.start
            if t / 86400 == unknown { return self.place(.unknown) }
            return self.place(here != nil ? .open : .closed, next: next)
        }
        return w.map(\.spans)
    }

    func testLunchBreakNightAndClosedDay() async {
        let w = await days([
            ("2026-12-14T09:00", "2026-12-14T13:00"), ("2026-12-14T16:00", "2026-12-14T20:00"),
            ("2026-12-15T18:00", "2026-12-16T02:00"),
        ])
        XCTAssertEqual(w[0], [HourSpan(540, 780), HourSpan(960, 1200)])
        XCTAssertEqual(w[1], [HourSpan(1080, 1560)])
        // The night stands with the day before, Wednesday itself is closed.
        XCTAssertEqual(w[2], [])
    }

    func testUnknownStaysUnknown() async {
        let w = await days([("2026-12-14T09:00", "2026-12-14T13:00")], unknown: monday + 1)
        XCTAssertEqual(w[0], [HourSpan(540, 780)])
        XCTAssertNil(w[1])
    }

    func testAroundTheClock() async {
        let w = await week(monday, utc) { _, _ -> Place? in self.place(.open) }
        XCTAssertEqual(w.map(\.spans), Array(repeating: [HourSpan(0, 1440)], count: 7))
    }

    func testRegionTime() {
        XCTAssertEqual(zoneFor("ES", 0.1, utc).identifier, "Europe/Madrid")
        XCTAssertEqual(zoneFor("ES", -15.4, utc).identifier, "Atlantic/Canary")
        XCTAssertEqual(zoneFor("US", -74.0, utc).identifier, "America/New_York")
        XCTAssertEqual(zoneFor("US", -122.4, utc).identifier, "America/Los_Angeles")
        XCTAssertEqual(zoneFor("JP", 139.7, utc), utc)
    }

    func testOnlyNumbersAndWebAddressesLeaveTheApp() {
        XCTAssertEqual(dialable("+34 965 78 00 00; +34 600"), "+34965780000")
        XCTAssertNil(dialable("*#06#"))
        XCTAssertNil(dialable("ring the bell"))
        XCTAssertNil(openable("javascript:alert(1)"))
        XCTAssertNil(openable("intent://x"))
        XCTAssertEqual(openable(" https://example.org"), "https://example.org")
    }
}
