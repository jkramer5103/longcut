// OnlineTest of the Android app.
import XCTest
@testable import Longcut

private let PHOTON = Data("""
{"features":[
 {"geometry":{"coordinates":[0.1064,38.8426]},"properties":{"name":"Castell de Dénia","osm_value":"castle","type":"house","city":"Dénia","country":"Spain"}},
 {"geometry":{"coordinates":[0.11,38.84]},"properties":{"street":"Carrer Major","housenumber":"3","type":"house","city":"Dénia"}},
 {"geometry":{"coordinates":[999,38.84]},"properties":{"name":"kaputt"}},
 {"geometry":{"coordinates":[0.1,38.8]},"properties":{}},
 7]}
""".utf8)

private func portal(_ number: Int, _ ext: String, lat: Double = 38.84, type: String = "portal") -> String {
    """
    {"type":"\(type)","address":"CALLE DE LA PRUEBA \(number)\(ext), Villa","portalNumber":\(number),"extension":"\(ext)","muni":"Villa","lat":\(lat),"lng":0.1}
    """
}

private final class Asked: @unchecked Sendable { var urls: [String] = [] }

final class OnlineTests: XCTestCase {
    func testTheAskedAddressFoundOnlineComesFirst() {
        let at = [53.55, 9.99]
        func web(_ name: String, _ area: String = "Hamburg", _ kind: String = "address") -> OnlineHit {
            OnlineHit(hit: Hit(name: name, area: area, kind: kind, at: at), source: .photon)
        }
        let local = [Hit(name: "Jungfernstieg 7", area: "Neustadt, Hamburg", kind: "address", at: at, missing: "3a")]
        let neighbour = web("Jungfernstieg 3")
        let exact = web("Jungfernstieg 3a")
        let shop = web("Laden", "Jungfernstieg 3a, Hamburg", "place")
        let elsewhere = web("Ballindamm 3a")
        let otherTown = OnlineHit(hit: Hit(name: "Jungfernstieg 3a", area: "Kiel", kind: "address", at: [54.32, 10.14]), source: .photon)
        let q = "Jungfernstieg 3a"

        let ordered = order(q, local, Web(q: q, hits: [neighbour, exact, elsewhere, shop]))
        XCTAssertEqual(ordered.top, [exact, shop])
        XCTAssertEqual(ordered.rest, [neighbour, elsewhere])
        XCTAssertEqual(ordered.local, local)
        // Nothing is presented while the web is asked, and without an exact address all stays as it was.
        XCTAssertEqual(order(q, local, Web(q: q, busy: true)), Ordered(top: [], local: [], rest: []))
        XCTAssertEqual(order(q, local, Web(q: q, hits: [neighbour])), Ordered(top: [], local: local, rest: [neighbour]))
        XCTAssertEqual(order(q, local, nil), Ordered(top: [], local: local, rest: []))
        // A map that has the number needs no rearranging.
        var found = local[0]
        found.missing = nil
        XCTAssertTrue(exactOnline(q, found, [exact]).isEmpty)
        XCTAssertTrue(exactOnline(q, local[0], [otherTown]).isEmpty)
    }

    func testOnlyTheRoughAreaAndKnownLanguagesGoOut() {
        let url = photonUrl("Burg & Meer", [38.84267, 0.10643], "es")
        XCTAssertEqual(url, "https://photon.komoot.io/api?q=Burg+%26+Meer&limit=6&lat=38.8&lon=0.1")
        XCTAssertTrue(photonUrl("x", nil, "de").hasSuffix("&lang=de"))
        XCTAssertTrue(cartoUrl("Calle  Mayor, 3,Villa").hasSuffix("q=Calle+Mayor+3+Villa"))
    }

    func testHouseNumbersWithSuffix() {
        XCTAssertEqual(houseNumber("Calle Mayor 10d"), HouseNumber(number: 10, suffix: "D"))
        XCTAssertEqual(houseNumber("Calle Mayor 10 A, Villa"), HouseNumber(number: 10, suffix: "A"))
        XCTAssertEqual(houseNumber("Calle 9 de Octubre 3"), HouseNumber(number: 3, suffix: ""))
        XCTAssertNil(houseNumber("Calle Mayor"))
        XCTAssertNil(houseNumber("B12345"))
    }

    func testPhotonHitsAreCheckedAndNamed() {
        let hits = parsePhoton(PHOTON)
        XCTAssertEqual(hits.map(\.name), ["Castell de Dénia", "Carrer Major 3"])
        XCTAssertEqual(hits.map(\.kind), ["castle", "address"])
        XCTAssertEqual(hits.first?.area, "Dénia, Spain")
        for junk in ["", "<html>", "[]", #"{"features":"x"}"#] { XCTAssertTrue(parsePhoton(Data(junk.utf8)).isEmpty, junk) }
    }

    func testCartoKeepsOnlyTheAskedNumber() {
        let bytes = Data("[\(portal(10, "A")),\(portal(10, "", lat: 38.85)),\(portal(41, "D")),\(portal(10, "D", type: "callejero"))]".utf8)
        XCTAssertEqual(parseCarto(bytes, HouseNumber(number: 10, suffix: "A"), nil).map { $0.name.replacingOccurrences(of: "10a", with: "10A") },
                       ["Calle de la Prueba 10A"])
        // There is no suffix D: 10 and 10 A remain to choose from, 41 D does not.
        XCTAssertEqual(parseCarto(bytes, HouseNumber(number: 10, suffix: "D"), nil).count, 2)
        XCTAssertTrue(parseCarto(bytes, HouseNumber(number: 11, suffix: ""), nil).isEmpty)
        XCTAssertTrue(parseCarto(Data("{}".utf8), HouseNumber(number: 10, suffix: ""), nil).isEmpty)
    }

    func testCartoOnlyForNumbersInSpain() async throws {
        let asked = Asked()
        let fetch: Fetch = { url in
            asked.urls.append(url)
            return url.contains("cartociudad") ? Data("[\(portal(3, ""))]".utf8) : PHOTON
        }
        let here = [38.84, 0.1]
        // Only the municipality goes along: the district before it led the service to another end of the street.
        let local = [Hit(name: "Calle Mayor", area: "Raval, Villa", kind: "street", at: here, missing: "3")]
        let hits = try await online("Calle Mayor 3", here, "de", local, fetch: fetch)
        XCTAssertEqual(hits.first?.source, .carto)
        XCTAssertTrue(asked.urls.last?.hasSuffix("Calle+Mayor+3+Villa") == true)
        asked.urls = []
        _ = try await online("Burg", here, "de", fetch: fetch)
        _ = try await online("Hauptstraße 3", [53.55, 9.99], "de") { url in
            asked.urls.append(url)
            return Data(#"{"features":[]}"#.utf8)
        }
        XCTAssertFalse(asked.urls.contains { $0.contains("cartociudad") })
    }

    func testExactAddressBeatsNamedBusinessesAndKeepsCountry() async throws {
        let data = Data("""
        {"features":[
         {"geometry":{"coordinates":[13.41,52.52]},"properties":{"name":"Alexanderplatz","street":"Dircksenstraße","housenumber":"2","city":"Berlin"}},
         {"geometry":{"coordinates":[13.42,52.52]},"properties":{"street":"Alexanderplatz","housenumber":"1","name":"Shop","countrycode":"DE","city":"Berlin"}}
        ]}
        """.utf8)
        let q = "Alexanderplatz 1 Berlin"
        let hits = try await online(q, nil, "de") { _ in data }
        XCTAssertEqual(hits.first?.hit.name, "Alexanderplatz 1")
        XCTAssertEqual(enterTarget(q, [], hits)?.countryCode, "DE")
        XCTAssertNil(enterTarget(q, [], Array(hits.dropFirst())))
    }

    func testStreetSectionsAppearOnce() async throws {
        let street = #"{"geometry":{"coordinates":[0.1,38.8]},"properties":{"name":"Calle Mayor","type":"street","city":"Villa"}}"#
        let answer = Data(#"{"features":[\#(street),\#(street.replacingOccurrences(of: "38.8", with: "38.9"))]}"#.utf8)
        let hits = try await online("Calle Mayor", nil, "de") { _ in answer }
        XCTAssertEqual(hits.count, 1)
    }

    func testNoAnswerAtAllIsAnError() async throws {
        do {
            _ = try await online("x y z", nil, "de") { _ in throw HttpError() }
            XCTFail("no error")
        } catch {}
        let hits = try await online("Burg", nil, "de") { _ in nil }
        XCTAssertTrue(hits.isEmpty)
    }

    func testOnlineOnlyWhenTheMapsFallShort() {
        func hit(_ name: String, _ kind: String = "place", _ missing: String? = nil) -> Hit {
            Hit(name: name, area: "Dénia", kind: kind, at: [0, 0], missing: missing)
        }
        XCTAssertTrue(needsOnline("x", []))
        XCTAssertTrue(needsOnline("Calle Mayor 10d", [hit("Calle Mayor", "street", "10D")]))
        XCTAssertFalse(needsOnline("castell denia", [hit("Castell de Dénia", "castle")]))
        XCTAssertFalse(needsOnline("calle campo 3", [hit("Carrer Campo 3", "address")]))
        XCTAssertFalse(needsOnline("Strand", [hit("Platja A", "beach"), hit("Platja B", "beach")]))
        XCTAssertFalse(needsOnline("38.8426, 0.1064", [hit("38.8426, 0.1064", "coordinate")]))
        // Fuzzy hits that have nothing to do with the input.
        XCTAssertTrue(needsOnline("Brandenburger Tor", [hit("Torre del Consell", "peak"), hit("Carrer Campo Torres", "street")]))
        // The core says that a word found nothing: ask, whatever the hit looks like.
        var partial = hit("Rathaus")
        partial.partial = true
        XCTAssertTrue(needsOnline("Hamburg Rathaus", [partial]))
    }

    func testEnterNeedsEveryWordOfTheQuery() {
        XCTAssertTrue(covers("Madrid Prado", Hit(name: "Museo Nacional del Prado", area: "Madrid, Spain", kind: "museum", at: [0, 0])))
        XCTAssertFalse(covers("Hamburg Rathaus", Hit(name: "Rathaus", area: "Dénia", kind: "place", at: [0, 0])))
    }
}
