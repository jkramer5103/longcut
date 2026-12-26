// WayWishTest of the Android app. The cases about places along the way and about reading the
// answer of an AI service come with the AI features.
import XCTest
@testable import Longcut

final class WayWishTests: XCTestCase {
    func testSimpleWishesInTheTenLanguages() {
        let cases = [
            ("en", "I'd rather walk along the coast"), ("de", "Ich möchte lieber am Meer entlanglaufen"), ("ca", "Millor vora la platja"),
            ("es", "Prefiero ir junto al mar"), ("fr", "Plutôt le long de la mer"), ("it", "Meglio sul lungomare"), ("nl", "Liever langs de zee"),
            ("pl", "Wolę iść wzdłuż morza"), ("pt", "Prefiro ir no passeio junto ao mar"), ("tr", "Deniz kenarından yürümek istiyorum"),
        ]
        for (lang, words) in cases { XCTAssertEqual(likesIn(words, lang), [.sea], words) }
        XCTAssertEqual(likesIn("durch den Wald, im Schatten", "de"), [.green, .shade])
        XCTAssertEqual(likesIn("through the old town with a view", "en"), [.historic, .view])
        XCTAssertEqual(likesIn("meer groen graag", "nl"), [.green])
        XCTAssertEqual(likesIn("lieber ohne Verkehr", "de"), [.quiet])
        XCTAssertEqual(likesIn("por favor sin coches", "es"), [.quiet])
    }

    func testWhatIsRefusedIsNotWished() {
        let refused = [
            "nicht am Meer", "bitte nicht am Meer entlang", "not by the sea", "I don't want the beach", "sin playa", "pas au bord de la mer",
            "denizden uzak", "weg vom Meer", "hello", "I want to see it", "natürlich schnell",
        ]
        for words in refused { XCTAssertEqual(likesIn(words, "en"), [], words) }
        XCTAssertEqual(likesIn("am Meer ohne Treppen", "de"), [.sea])
        XCTAssertEqual(likesIn("am Meer will ich nicht entlang", "de"), [])
        XCTAssertEqual(likesIn("nicht durch die Stadt, sondern am Meer", "de"), [.sea])
        XCTAssertEqual(likesIn("no por la ciudad sino por la playa", "es"), [.sea])
    }

    func testStopsAreOrderedAndDetoursDropped() {
        let line: [LatLon] = [[38.0, 0.0], [38.0, 0.1]]
        let got = fitVia(line, [Hit(name: "B", at: [38.01, 0.07]), Hit(name: "Far", at: [38.2, 0.05]), Hit(name: "A", at: [38.01, 0.03])])
        XCTAssertEqual(got.map(\.name), ["A", "B"])
    }

    func testFallsBackToTheSimpleWords() async throws {
        let broken: () async throws -> Wish = { throw AiError.net }
        let first = try await understandWay("am Meer", "de", broken)
        XCTAssertEqual(first?.likes, [.sea])
        let second = try await understandWay("am Meer", "de", nil)
        XCTAssertEqual(second?.likes, [.sea])
        let nothing = try await understandWay("überrasch mich", "de", nil)
        XCTAssertNil(nothing)
        do {
            _ = try await understandWay("überrasch mich", "de", broken)
            XCTFail("the error of the service is lost")
        } catch {
            XCTAssertEqual(error as? AiError, .net)
        }
    }
}
