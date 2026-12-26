// MediaTest of the Android app.
import XCTest
@testable import Longcut

private func page(_ mime: String, _ host: String) -> String {
    """
    {"imageinfo":[{"mime":"\(mime)","thumburl":"https://\(host)/a.jpg","descriptionurl":"https://commons.wikimedia.org/wiki/File:A.jpg",
    "extmetadata":{"Artist":{"value":"<a href=\\"x\\">Ana &amp; Bo</a>"},"LicenseShortName":{"value":"CC BY-SA 4.0"}}}]}
    """
}

final class MediaTests: XCTestCase {
    func testOnlyJpegsFromWikimediaWithCredit() throws {
        let pages = [page("image/jpeg", "thumb.wikimedia.org"), page("image/png", "upload.wikimedia.org"), page("image/jpeg", "evil.example"),
                     page("image/jpeg", "wikimedia.org.evil.example"), "{}"]
        let photos = try parseCommons(Data(#"{"query":{"pages":[\#(pages.joined(separator: ","))]}}"#.utf8))
        XCTAssertEqual(photos.count, 1)
        XCTAssertEqual(photos.first?.author, "Ana & Bo")
        XCTAssertEqual(photos.first?.license, "CC BY-SA 4.0")
        XCTAssertTrue(try parseCommons(Data(#"{"batchcomplete":true}"#.utf8)).isEmpty)
        XCTAssertTrue(try parseCommons(Data("<html>".utf8)).isEmpty)
        XCTAssertThrowsError(try parseCommons(Data(#"{"error":{"code":"cirrussearch-too-busy-error"}}"#.utf8)))
    }

    func testPhotosThatNameThePlaceComeFirstAndMuseumPiecesGo() throws {
        func p(_ index: Int, _ title: String, _ categories: String = "") -> String {
            """
            {"index":\(index),"title":"File:\(title).jpg","imageinfo":[{"mime":"image/jpeg",
            "thumburl":"https://thumb.wikimedia.org/\(index).jpg","descriptionurl":"https://commons.wikimedia.org/\(index)",
            "extmetadata":{"Categories":{"value":"\(categories)"}}}]}
            """
        }
        let pages = [p(3, "Tower", "Castell de Dénia"), p(1, "Street near the port"), p(0, "Plate", "18th-century pottery in Spain"),
                     p(2, "Lunch at El Convent"), p(4, "Plaça del Convent")]
        let bytes = Data(#"{"query":{"pages":[\#(pages.joined(separator: ","))]}}"#.utf8)
        func last(_ photo: Photo) -> String { String(photo.page.split(separator: "/").last ?? "") }
        let castle = try parseCommons(bytes, "Castell de Dénia")
        XCTAssertEqual(castle.map(last), ["3", "1", "2", "4"])
        XCTAssertEqual(castle.map(\.match), [true, false, false, false])
        let convent = try parseCommons(bytes, "El Convent")
        XCTAssertEqual(convent.first { $0.match }.map(last), "2")
        XCTAssertEqual(convent.filter(\.match).count, 1)
        // Without a name nothing matches, and the order is by distance.
        XCTAssertFalse(try parseCommons(bytes).contains { $0.match })
    }

    func testReviewsOfTheNeighbourStayOut() {
        func r(_ name: String, _ rating: String, _ said: String) -> String {
            #"{"payload":{"sub":"geo:38.8,0.1?q=\#(name)&u=30","rating":\#(rating),"opinion":"\#(said)"}}"#
        }
        let all = [r("Castell%20de%20D%C3%A9nia", "80", "schön"), r("Bar Pepe", "20", "nein"), r("castell de denia", "60", ""), r("Castell de Dénia", "700", "")]
        let list = parseReviews(Data(#"{"reviews":[\#(all.joined(separator: ","))]}"#.utf8), "Castell de Dénia")
        XCTAssertEqual(list, [Review(rating: 80, text: "schön"), Review(rating: 60, text: "")])
        XCTAssertEqual(stars(list)!, 3.5, accuracy: 1e-9)
        XCTAssertNil(stars([Review(rating: nil, text: "x")]))
        XCTAssertTrue(parseReviews(Data("{}".utf8), "x").isEmpty)
    }
}
