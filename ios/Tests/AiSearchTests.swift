// AiSearchTest of the Android app.
import XCTest
@testable import Longcut

private let TOWN: LatLon = [38.827, 0.017]

private func hit(_ name: String, _ north: Double = 0, _ kind: String = "shop", id: String? = nil) -> Hit {
    Hit(name: name, area: "Ondara", kind: kind, at: [TOWN[0] + north, TOWN[1]], id: id)
}

private final class Seen: @unchecked Sendable {
    var asked: PlacesReq? = nil
    var tags: [String?] = []
}

final class AiSearchTests: XCTestCase {
    func testASentenceIsMoreThanAnAddressOrAName() {
        for q in [
            "Ich möchte eine Fleischerei in Andara suchen", "wo kann ich heute Abend gut Fisch essen in Dénia",
            "Apotheke offen?", "¿farmacia abierta?", "butcher open now nearby", "um 20 Uhr Fisch essen",
        ] { XCTAssertTrue(isSentence(q), q) }
        for q in [
            "", "Fleischerei", "carnicería Ondara", "Apotheke?", "Calle Marques de Campo 10", "Calle Marques de Campo",
            "Marienstraße 5 in Hamburg Altona", "38.8446, 0.1063", "38° 50' 40\" N 0° 6' 22\" E",
        ] { XCTAssertFalse(isSentence(q), q) }
    }

    func testWhatSeveralSourcesKnowLeadsThenTheWordsThenTheKind() {
        let merged = merge(
            [AiHit(hit: hit("Carns Pepe", 0.02))],
            [AiHit(hit: hit("Carnisseria Sol", 0.001), open: .open), AiHit(hit: hit("Carns Pépe", 0.0205), open: .closed)],
            [AiHit(hit: hit("Carnisseria Sol", 0.0011)), AiHit(hit: hit("Far", 0.05)), AiHit(hit: hit("Near", 0.001)), AiHit(hit: hit("Carns Pepe", 0.04))],
            TOWN
        )
        // Pepe: own map and kind. Sol: kind and web. Then the web alone by distance; the second Pepe is another house.
        XCTAssertEqual(merged.map(\.hit.name), ["Carns Pepe", "Carnisseria Sol", "Near", "Carns Pepe", "Far"])
        XCTAssertEqual(merged.prefix(2).map(\.open), [.closed, .open])
        XCTAssertEqual(merge([], [], (1...30).map { AiHit(hit: hit("p\($0)", Double($0) / 100)) }, TOWN).count, 20)
    }

    func testTheMapLooksAroundTheNamedTown() async throws {
        let seen = Seen()
        let from = AiSources(
            search: { r in
                r.q == "Ondara" ? [hit("Ondara", 0, "place")]
                    : [hit("Carrer Carnisseria", 0, "street"), hit("Carns Pepe", 0.01, id: "r:1"), hit("Elsewhere", 1.0)]
            },
            places: { r in
                seen.asked = r
                return [Place(id: "r:2", name: "Sol", kind: "shop", at: TOWN, open: .open)]
            },
            place: { _, _, _ in Place(id: "r:1", at: TOWN, open: .closed) },
            title: { $0.name },
            photon: { _, _, tag in
                seen.tags.append(tag)
                return [hit("Web", 0.002)]
            }
        )
        var u = Understood(queries: ["carnicería Ondara"], kind: "shop=butcher", place: "Ondara", openNow: true, say: "")
        let here: LatLon = [38.84, 0.106]
        let found = try await lookUp(u, here, nil, 1_000, { _ in 3600 }, from)
        // The street is not a butcher, the far one is not there, the closed one is out when it has to be open.
        XCTAssertEqual(found.map(\.hit.name), ["Web", "Sol"])
        XCTAssertEqual(seen.asked?.at, TOWN)
        XCTAssertEqual(seen.asked?.cat, "shop=butcher")
        XCTAssertEqual(seen.asked?.openAt, 1_000)
        XCTAssertEqual(seen.asked?.time, 1_000)
        XCTAssertEqual(seen.asked?.tzS, 3600)
        XCTAssertEqual(seen.asked?.limit, 20)
        XCTAssertNil(seen.asked?.bbox)
        XCTAssertEqual(seen.tags, ["shop:butcher"])
        // Distances are from where one is, not from the town.
        XCTAssertGreaterThan(found.first?.hit.distM ?? 0, 5_000)
        u.openNow = false
        let all = try await lookUp(u, here, nil, 1_000, { _ in 3600 }, from)
        XCTAssertEqual(all.map(\.hit.name), ["Carns Pepe", "Web", "Sol"])
    }

    func testCategoriesNarrowPhotonWhereOsmHasTheWord() {
        XCTAssertEqual(photonTag("restaurant"), ":restaurant")
        XCTAssertEqual(photonTag("bike_shop"), ":bicycle")
        XCTAssertEqual(photonTag("shop=seafood"), "shop:seafood")
        XCTAssertNil(photonTag("station"))
        XCTAssertNil(photonTag(""))
    }
}
