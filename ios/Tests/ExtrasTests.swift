// ExtrasTest of the Android app; units are in SettingsTests, the rest belongs to later parts.
import XCTest
@testable import Longcut

final class ExtrasTests: XCTestCase {
    func testSavedPlacesByNameOrWord() {
        let names: [Spot: String] = [.home: "Zuhause zuhause daheim heim", .school: "Schule oder Uni schule uni"]
        XCTAssertEqual(matchSpots(" Zuh", names), [.home])
        XCTAssertEqual(matchSpots("heim", names), [.home])
        XCTAssertEqual(matchSpots("uni", names), [.school])
        XCTAssertTrue(matchSpots("zu", names).isEmpty)
        XCTAssertTrue(matchSpots("Hauptstraße", names).isEmpty)
    }

    func testTheTappedBuilding() {
        // An L: the mean of the corners would lie beside it, the centroid counts the area.
        let square = [[38.0, 0.0], [38.0, 0.001], [38.001, 0.001], [38.001, 0.0], [38.0, 0.0]]
        let c = centroid(square)
        XCTAssertEqual(c[0], 38.0005, accuracy: 1e-7)
        XCTAssertEqual(c[1], 0.0005, accuracy: 1e-7)
        XCTAssertTrue(inside(square, c))
        XCTAssertFalse(inside(square, [38.002, 0.0005]))
        XCTAssertEqual(centroid([[1.0, 2.0]]), [1.0, 2.0])
    }

    func testPassedStopsAreNotVisitedAgain() {
        // East and back: the first stop lies on the way out, the second at the turning point.
        let line = (0...10).map { [38.0, Double($0) * 0.001] } + (0...9).reversed().map { [38.0001, Double($0) * 0.001] }
        let vias = [[38.0, 0.003], [38.0, 0.010], [38.0001, 0.002]]
        XCTAssertEqual(remainingVias(line, vias, 0), vias)
        XCTAssertEqual(remainingVias(line, vias, 400), Array(vias.dropFirst()))
        XCTAssertEqual(remainingVias(line, vias, 1000), Array(vias.dropFirst(2)))
        XCTAssertTrue(remainingVias(line, vias, 1e6).isEmpty)
    }

    func testFavouritesAreFoundByAnyPartOfTheirName() {
        let all = [Hit(name: "Oma Ilse", kind: "point", at: [0, 0]), Hit(name: "Tennis", kind: "point", at: [1, 1])]
        XCTAssertEqual(matchFavourites(" ils", all).map(\.name), ["Oma Ilse"])
        XCTAssertEqual(matchFavourites("NN", all).map(\.name), ["Tennis"])
        XCTAssertEqual(matchFavourites("o", all), [])
    }

    func testEveryKindGetsATurn() {
        XCTAssertEqual(roundRobin([[1, 2, 3], [4, 5], [6]], 5), [1, 4, 6, 2, 5])
        XCTAssertTrue(roundRobin([[Int]](), 5).isEmpty)
    }

    func testTheMoonIsAlmostNineYearsAway() { XCTAssertEqual(walkingYears(384_400), 8.77, accuracy: 0.01) }

    /// The middle of space goes Earth, Sun, galaxy and back to the Sun.
    func testSpaceMovesItsMiddle() {
        XCTAssertEqual(spaceCentre(SPACE_FROM).x, 0)
        XCTAssertEqual(spaceCentre(12).x, SUN_X)
        XCTAssertEqual(spaceCentre(18).x, GALAXY_X)
        XCTAssertEqual(spaceCentre(22).x, SUN_X)
        // The back of the globe lands on the rim.
        let back = globePoint([0, 0], 0, 120)
        XCTAssertEqual(hypot(back.x, back.y), 1, accuracy: 1e-9)
    }

    func testPicturesAreCreditedWhereTheyLie() {
        let denia = imageryCredits([38.83, 0.09, 38.85, 0.11], 15)
        XCTAssertTrue(denia.contains { $0.contains("PNOA") })
        XCTAssertFalse(denia.contains { $0.contains("EOX") }, "hidden under the aerial picture")
        XCTAssertFalse(denia.contains { $0.contains("Geoportal") })
        XCTAssertEqual(imageryCredits([38.83, 0.09, 38.85, 0.11], 3), [IMAGERY[0].credit])
        XCTAssertTrue(imageryCredits([53.54, 9.98, 53.56, 10.0], 15).contains { $0.contains("Hamburg") })
    }
}
