import XCTest
@testable import Longcut
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

private final class Server: @unchecked Sendable {
    var sent = ""
    var title: String? = "unset"
    var status = 200
    var down = false

    var send: Send {
        { [self] request in
            if down { throw HttpError() }
            title = request.value(forHTTPHeaderField: "Title")
            sent = (request.httpMethod ?? "") + " " + String(decoding: request.httpBody ?? Data(), as: UTF8.self)
            return status
        }
    }
}

final class MapRequestTests: XCTestCase {
    func testAPlaceIsRoundedAndATownTrimmed() {
        XCTAssertEqual(placeRequest([64.14612, -21.94261]).body, "{\"at\":[64.15,-21.94]}")
        XCTAssertEqual(placeRequest([-0.001, -33.8688]).body, "{\"at\":[0.0,-33.87]}")
        XCTAssertEqual(townRequest("  Vik \"south\", Iceland \n")?.body, "{\"q\":\"Vik \\\"south\\\", Iceland\"}")
        XCTAssertEqual(townRequest("V\u{200B}ik\u{AD}")?.q, "Vik")
        XCTAssertNil(townRequest(" a "))
        XCTAssertEqual(townRequest(String(repeating: "x", count: 200))?.q?.count, 80)
    }

    func testTheSameMapIsNotAskedTwiceWithinADay() {
        let day = 24 * 60 * 60 * 1000
        var place = placeRequest([64.14612, -21.94261])
        place.time = 1_000
        var town = MapRequest(q: "Vik, Iceland")
        town.time = 1_000
        let both = [place, town]
        XCTAssertEqual(openRequests(both, now: 1_000 + day - 1, offers: []), both)
        XCTAssert(openRequests(both, now: 1_000 + day, offers: []).isEmpty)
        // The catalogue has the place now; nothing says where the town is.
        let iceland = RegionInfo(id: "iceland", bbox: [63, -25, 67, -13])
        XCTAssertEqual(openRequests(both, now: 2_000, offers: [iceland]), [town])
        XCTAssert(both.has(placeRequest([64.151, -21.939])))
        XCTAssert(both.has(townRequest("vik, iceland")!))
        XCTAssertFalse(both.has(townRequest("Vik, Norway")!))
        XCTAssertFalse(both.has(placeRequest([64.2, -21.94])))
    }

    func testOnlyTheBodyIsPosted() async {
        let server = Server()
        var request = MapRequest(q: "Vik, Iceland")
        request.time = 5
        var arrived = await postMapRequest(request, send: server.send)
        XCTAssert(arrived)
        XCTAssertEqual(server.sent, "POST {\"q\":\"Vik, Iceland\"}")
        XCTAssertNil(server.title)
        server.status = 429
        arrived = await postMapRequest(MapRequest(q: "Vik"), send: server.send)
        XCTAssertFalse(arrived)
        server.down = true
        arrived = await postMapRequest(MapRequest(q: "Vik"), send: server.send)
        XCTAssertFalse(arrived)
    }
}
