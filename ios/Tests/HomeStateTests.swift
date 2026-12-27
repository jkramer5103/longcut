// HomeStateTest of the Android app.
import XCTest
@testable import Longcut

final class HomeStateTests: XCTestCase {
    private let denia = [Meta(id: "denia", name: "Dénia", bbox: [38.50, -0.30, 39.02, 0.26])]
    private func fix(_ lat: Double, _ lon: Double, _ acc: Double = 10) -> Fix { Fix(at: [lat, lon], acc: acc, t: 0) }

    func testAccessOrder() {
        XCTAssertEqual(access(fine: false, coarse: false, blocked: false, enabled: false, hasFix: true), .ask)
        XCTAssertEqual(access(fine: false, coarse: false, blocked: true, enabled: true, hasFix: false), .blocked)
        XCTAssertEqual(access(fine: false, coarse: true, blocked: true, enabled: true, hasFix: false), .approximate)
        XCTAssertEqual(access(fine: true, coarse: true, blocked: false, enabled: false, hasFix: true), .off)
        XCTAssertEqual(access(fine: true, coarse: true, blocked: false, enabled: true, hasFix: false), .searching)
        XCTAssertEqual(access(fine: true, coarse: true, blocked: false, enabled: true, hasFix: true), .found)
    }

    func testLivePlanningDoesNotRequireDownloadsOrGPS() {
        XCTAssertNil(notice(.ask, nil, [], [], live: true))
        XCTAssertNil(notice(.blocked, nil, [], [], live: true))
        XCTAssertNil(notice(.found, fix(53.55, 9.99), denia, [], live: true))
        XCTAssertEqual(notice(.found, fix(53.55, 9.99, 500), [], [], live: true), .inaccurate)
    }

    func testOnlyTheMostImportantNotice() {
        XCTAssertEqual(notice(.ask, nil, [], []), .noRegion)
        XCTAssertEqual(notice(.ask, nil, [], [.noRegion]), .ask)
        XCTAssertEqual(notice(.found, fix(53.55, 9.99), denia, []), .outside)
        XCTAssertEqual(notice(.found, fix(38.84, 0.10, 500), denia, []), .inaccurate)
        XCTAssertEqual(notice(.found, fix(38.84, 0.10), denia, []), .longPress)
        XCTAssertNil(notice(.found, fix(38.84, 0.10), denia, [.longPress]))
        // While the regions are not read, no "no region" and no "outside".
        XCTAssertNil(notice(.found, fix(53.55, 9.99), nil, []))
    }
}
