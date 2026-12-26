// FollowLogicTest of the Android app.
import XCTest
@testable import Longcut

private extension FollowLogic {
    func car(_ turnM: Double?, speed: Double = 15, heading: Double = 0, step: Int = 1) -> Shot {
        next(travel: .car, speed: speed, heading: heading, turnM: turnM, step: step, aheadPt: 300, lat: 53.55)
    }
}

final class FollowLogicTests: XCTestCase {
    func testFlatNorthUpAndOwnZoom() {
        let l = FollowLogic()
        func next(_ turnM: Double?) -> Shot {
            l.next(travel: .car, speed: 15, heading: 90, turnM: turnM, step: 1, aheadPt: 300, lat: 53.55, tilted: false, headingUp: false, autoZoom: false)
        }
        let first = next(nil)
        XCTAssertTrue(first.zooms)
        XCTAssertEqual(first.tilt, 0)
        XCTAssertEqual(first.bearing, 0)
        // Near a turn the camera neither looks from above nor moves the zoom.
        let near = next(50)
        XCTAssertFalse(near.overview)
        XCTAssertFalse(near.zooms)
    }

    func testOverviewStartsNineSecondsAheadAndCloses() {
        let l = FollowLogic()
        let far = l.car(200)
        XCTAssertFalse(far.overview)
        XCTAssertEqual(far.tilt, Travel.car.tilt)
        let near = l.car(130)
        XCTAssertTrue(near.overview)
        XCTAssertEqual(near.tilt, 0)
        XCTAssertGreaterThan(near.zoom, far.zoom)
        XCTAssertGreaterThan(l.car(40).zoom, near.zoom)
        // The turn is behind: back.
        XCTAssertFalse(l.car(600, step: 2).overview)
    }

    func testBrakingAndJitterKeepTheOverview() {
        let l = FollowLogic()
        _ = l.car(130)
        // The window shrinks to 90 m, the distance is noisy.
        var zoom = 0.0
        for d in [125.0, 132, 110, 118, 100] {
            let s = l.car(d, speed: 3)
            XCTAssertTrue(s.overview)
            XCTAssertGreaterThanOrEqual(s.zoom, zoom)
            zoom = s.zoom
        }
        XCTAssertFalse(l.car(400).overview)
    }

    func testNoiseDoesNotTurnOrZoomTheMap() {
        let l = FollowLogic()
        let first = l.car(nil, heading: 90)
        let next = l.car(nil, speed: 15.5, heading: 92)
        XCTAssertEqual(first.bearing, next.bearing)
        XCTAssertEqual(first.zoom, next.zoom)
        XCTAssertEqual(l.car(nil, heading: 120).bearing, 120)
        // Across north it is 2°, not 358°.
        let north = FollowLogic()
        _ = north.car(nil, heading: 359)
        XCTAssertEqual(north.car(nil, heading: 1).bearing, 359)
        // Standing still nothing turns.
        let stand = FollowLogic()
        _ = stand.car(nil, speed: 0, heading: 10)
        XCTAssertEqual(stand.car(nil, speed: 0, heading: 200).bearing, 10)
    }

    func testSpeedAndTravelShapeTheCamera() {
        func shot(_ t: Travel, _ v: Double) -> Shot {
            FollowLogic().next(travel: t, speed: v, heading: 0, turnM: nil, step: 0, aheadPt: 300, lat: 53.55)
        }
        XCTAssertLessThan(shot(.car, 30).zoom, shot(.car, 5).zoom)
        XCTAssertLessThan(shot(.foot, 1.4).tilt, shot(.car, 1.4).tilt)
        XCTAssertGreaterThan(shot(.foot, 1.4).zoom, shot(.car, 20).zoom)
    }
}
