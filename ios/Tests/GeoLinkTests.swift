// The twin of GeoLinkTest.kt.
import XCTest
@testable import Longcut

final class GeoLinkTests: XCTestCase {
    private let denia: LatLon = [38.8404, 0.1057]

    func testPoints() {
        XCTAssertEqual(parseGeo("geo:38.8404,0.1057"), GeoTarget(at: denia))
        XCTAssertEqual(parseGeo("geo:38.8404,0.1057,12;u=35?z=15"), GeoTarget(at: denia))
        XCTAssertEqual(parseGeo("geo:0,0?q=38.8404,0.1057(Castell%20(Nord))"), GeoTarget(at: denia, text: "Castell (Nord)"))
        XCTAssertEqual(parseGeo("geo:0,0?z=3&q=38.8404%2C0.1057"), GeoTarget(at: denia))
        XCTAssertEqual(parseGeo("geo:-33.5,-70"), GeoTarget(at: [-33.5, -70]))
        XCTAssertEqual(parseGeo("google.navigation:q=38.8404,0.1057&mode=w"), GeoTarget(at: denia))
    }

    func testSearches() {
        XCTAssertEqual(parseGeo("geo:0,0?q=Planten+un+Blomen"), GeoTarget(text: "Planten un Blomen"))
        XCTAssertEqual(parseGeo("geo:53.5,9.9?q=Caf%C3%A9%20(Hafen)"), GeoTarget(text: "Café (Hafen)"))
        XCTAssertEqual(parseGeo("google.navigation:q=Carrer+de+la+Mar+3"), GeoTarget(text: "Carrer de la Mar 3"))
        XCTAssertEqual(parseGeo("geo:0,0?q=" + String(repeating: "a", count: 5000))?.text?.count, 200)
    }

    func testNonsense() {
        for s in ["", "geo:", "geo:0,0", "geo:abc", "geo:38.8", "geo:91,0", "geo:0,181", "geo:NaN,NaN",
                  "geo:0,0?q=", "geo:0,0?q=99,200", "geo:0,0?q=%zz", "google.navigation:", "https://example.org/?q=1,2"] {
            XCTAssertNil(parseGeo(s), s)
        }
    }
}
