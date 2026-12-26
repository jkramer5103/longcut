import XCTest
@testable import Longcut

final class SpeechRulesTests: XCTestCase {
    private func step(_ turn: Turn = .left, name: String = "Carrer de la Mar", cls: Int = 8, m: Double = 500, ref: String? = nil) -> Step {
        Step(i: 0, m: m, turn: turn, name: name, class: cls, exitRef: ref)
    }

    private func say(_ profile: Profile, _ s: Step? = nil, now: Bool = false, speed: Double? = nil) -> Wording {
        wording(profile, [s ?? step()], 0, now: now, speed: speed)
    }

    func testWarningsOnlyKeepsLeavingTheWayAndTheArrival() {
        XCTAssertTrue(["off_route", "weak_gps", "arrived"].allSatisfy { NavEvent(e: $0).warns })
        XCTAssertFalse(["turn", "back_on_route"].contains { NavEvent(e: $0).warns })
    }

    func testCarNamesStreetsInTownBeforeTheTurnOnly() {
        XCTAssertTrue(say(.car).onto)
        XCTAssertFalse(say(.car, now: true).onto)
        XCTAssertFalse(say(.car, speed: 25).onto)
        XCTAssertFalse(say(.car, step(cls: 9)).onto)
    }

    func testFootNamesOnlyWhereTheDirectionIsUnclear() {
        XCTAssertFalse(say(.foot).onto)
        XCTAssertTrue(say(.foot, step(.slightLeft)).onto)
        XCTAssertFalse(say(.bike, step(.slightLeft)).onto)
    }

    func testNamelessWaysKeepTheirKind() {
        XCTAssertTrue(say(.bike, step(name: "", cls: 5)).onto)
    }

    func testMotorwayGivesTheExitNumberAndNeverTheName() {
        let steps = [step(cls: 17, m: 0), step(.slightRight, m: 4000, ref: " 62 ")]
        XCTAssertEqual(wording(.car, steps, 1, now: false, speed: 30), Wording(exit: "62"))
        // Without a number the direction stays, the announcement is not dropped.
        let bare = say(.car, step(.slightRight, cls: 17))
        XCTAssertNil(bare.exit)
        XCTAssertFalse(bare.onto)
        // Off the motorway an `exit_ref` does not count.
        XCTAssertNil(say(.car, step(ref: "3")).exit)
    }

    func testCloseTurnsShareOneSentence() {
        func then(_ gap: Double, speed: Double? = nil, turn: Turn = .right) -> Turn? {
            wording(.bike, [step(m: 100), step(turn, m: 100 + gap)], 0, now: true, speed: speed).then?.turn
        }
        XCTAssertEqual(then(35), .right)
        XCTAssertNil(then(36))
        XCTAssertEqual(then(60, speed: 8), .right)
        XCTAssertNil(then(10, turn: .arrive))
    }
}
