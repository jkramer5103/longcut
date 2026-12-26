// The twin of ShareTest.kt.
import XCTest
#if canImport(FoundationXML)
import FoundationXML
#endif
@testable import Longcut

final class ShareTests: XCTestCase {
    /// About 1.1 km to the north.
    private let line: [LatLon] = (0...10).map { [38.84 + Double($0) * 0.001, 0.1] }
    private var len: Double { running(line).last! }

    func testTrimCutsTwoHundredMetres() {
        let t = trim(line, true, false)
        XCTAssertEqual(meters(line[0], t[0]), 200, accuracy: 1)
        XCTAssertEqual(line.last![0], t.last![0], accuracy: 1e-9)
        XCTAssertEqual(running(trim(line, true, true)).last!, len - 400, accuracy: 1)
        XCTAssertEqual(trim(line, false, false), line)
    }

    func testLoopHidesBothEnds() {
        let loop = line + line.reversed()
        let t = trim(loop, true, false)
        XCTAssertTrue(meters(loop.first!, t.first!) > 199)
        XCTAssertTrue(meters(loop.last!, t.last!) > 199)
    }

    /// Zigzag in front of the door: 600 m of way, but never 200 m away.
    func testTrimGoesByDistanceNotByPathLength() {
        let home = line[0]
        let near: [LatLon] = [home, [38.841, 0.1], home, [38.841, 0.1], home, [38.841, 0.1]]
        let t = trim(near + line, true, false)
        XCTAssertEqual(meters(home, t[0]), 200, accuracy: 1)
        XCTAssertTrue(t.allSatisfy { meters(home, $0) > 199 })
    }

    func testShortRoutesAreNotTrimmed() {
        let short = Array(line.prefix(3))
        XCTAssertFalse(canTrim(short))
        XCTAssertEqual(trim(short, true, true), short)
    }

    private func route(_ pois: [RoutePoi] = [], _ points: [LatLon]? = nil) -> Route {
        Route(kind: .scenic, durS: 1, lenM: len, upM: 0, downM: 0, beauty: 1, line: points ?? line, segs: [], pois: pois)
    }

    private func poi(_ at: LatLon, _ m: Double, _ name: String, _ kind: String = "beach") -> RoutePoi {
        RoutePoi(at: at, m: m, offM: 0, kind: kind, name: name, rank: 1)
    }

    func testHiddenPartsKeepNoWaypoints() {
        let r = route([poi(line[0], 50, "Home"), poi(line[5], 550, "Middle")])
        XCTAssertEqual(visiblePois(r, true, false).map(\.name), ["Middle"])
        XCTAssertEqual(visiblePois(r, false, false).count, 2)
    }

    /// The line the core puts into a link (`share::crop`), with its coordinates rounded to 1e-5 degrees.
    private func linked(_ r: Route, _ req: ShareReq) -> [LatLon] {
        let at = running(r.line)
        return cut(r.line, at, req.fromM ?? 0, req.toM ?? at.last!).map { p in p.map { ($0 * 1e5).rounded() / 1e5 } }
    }

    func testAHiddenLinkHasNoPointNearTheHiddenEnd() {
        // Slanted, so that rounding moves the points.
        var slant: [LatLon] = []
        for i in 0...30 {
            let k = Double(i)
            let lat: Double = 38.84 + k * 0.000371
            let lon: Double = 0.1 + k * 0.000293
            slant.append([lat, lon])
        }
        let r = route([poi(slant[0], 0, "Home"), poi(slant[15], running(slant)[15], "Middle")], slant)
        for (start, end) in [(true, true), (true, false), (false, true)] {
            let req = linkRequest(r, .foot, "Grandma's house", start, end)
            let sent = linked(r, req)
            if start { XCTAssertTrue(sent.allSatisfy { meters(slant.first!, $0) >= TRIM_M }) }
            if end { XCTAssertTrue(sent.allSatisfy { meters(slant.last!, $0) >= TRIM_M }) }
            XCTAssertEqual(req.title, end ? "" : "Grandma's house")
            XCTAssertEqual(req.route.pois.map(\.name), start ? ["Middle"] : ["Home", "Middle"])
        }
        let open = linkRequest(r, .bike, "Platja", false, false)
        XCTAssertEqual(open, ShareReq(route: r, profile: .bike, title: "Platja"))
    }

    func testAHiddenLoopLosesBothEndsAndItsTitle() {
        let loop = line + line.reversed()
        let r = route([], loop)
        let req = linkRequest(r, .foot, "Home", true, false)
        XCTAssertTrue(linked(r, req).allSatisfy { meters(loop.first!, $0) >= TRIM_M })
        XCTAssertEqual(req.title, "")
    }

    func testLinksAreRecognised() {
        let code = "AXic-_09"
        for s in ["longcut://go/#\(code)", "longcut://go#\(code)", tripLink(code), "https://norobb.github.io/longcut/go#\(code)",
                  "Route to the beach\n\(tripLink(code))\n", "HTTPS://Norobb.github.io/longcut/go/?utm=x#\(code)."] {
            XCTAssertEqual(linkCode(s), code, s)
        }
        // A trip link that lost its code is damaged, not something else.
        XCTAssertEqual(linkCode("https://norobb.github.io/longcut/go/"), "")
        XCTAssertEqual(linkCode("longcut://go"), "")
        for s in ["geo:38.8,0.1", "https://norobb.github.io/longcut/", "https://norobb.github.io/longcut/gopher#x",
                  "https://example.org/longcut/go/#x", "Platja"] {
            XCTAssertNil(linkCode(s), s)
        }
    }

    private final class Gpx: NSObject, XMLParserDelegate {
        var points = 0
        var names: [String] = []
        private var name: String?
        func parser(_ parser: XMLParser, didStartElement element: String, namespaceURI: String?, qualifiedName: String?,
                    attributes: [String: String] = [:]) {
            if element == "trkpt" { points += 1 }
            if element == "name" { name = "" }
        }
        func parser(_ parser: XMLParser, foundCharacters string: String) { name? += string }
        func parser(_ parser: XMLParser, didEndElement element: String, namespaceURI: String?, qualifiedName: String?) {
            if element == "name", let name { names.append(name) }
            if element == "name" { name = nil }
        }
    }

    func testGpxIsEscapedXmlWithRootNumbers() {
        let name = "A & <B> \"C\"\u{1}"
        let x = gpx(name, line, [poi(line[1], 1, name, "cafe")])
        let read = Gpx()
        let parser = XMLParser(data: Data(x.utf8))
        parser.delegate = read
        XCTAssertTrue(parser.parse())
        XCTAssertEqual(read.points, line.count)
        XCTAssertEqual(read.names.first, "A & <B> \"C\"")
        XCTAssertTrue(x.contains("lat=\"38.840000\" lon=\"0.100000\""))
        XCTAssertFalse(x.contains("<time"))
    }
}
