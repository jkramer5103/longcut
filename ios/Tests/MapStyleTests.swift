// MapStyleTest of the Android app, and that every variant of the style holds together.
import XCTest
@testable import Longcut

final class MapStyleTests: XCTestCase {
    private let regions = [
        MapFiles(id: "hh", map: URL(fileURLWithPath: "/a.pmtiles"), relief: URL(fileURLWithPath: "/r.pmtiles")),
        MapFiles(id: "d", map: URL(fileURLWithPath: "/b.pmtiles")),
    ]

    private func parse(_ json: String) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    }
    private func layers(_ json: String) throws -> [[String: Any]] { try XCTUnwrap(try parse(json)["layers"] as? [[String: Any]]) }
    private func id(_ l: [String: Any]) -> String { l["id"] as? String ?? "" }

    func testOfflineStyleNamesNoServer() {
        let json = MapStyle.json(dark: false, regions: regions, lang: "de")
        XCTAssertFalse(json.contains("http"))
        XCTAssertFalse(json.contains(onlineEnding))
        XCTAssertFalse(json.contains("sprite"))
    }

    func testOnlineLayersStartHiddenAndLookLikeTheRegions() throws {
        let json = MapStyle.json(dark: false, regions: regions, lang: "de", online: true)
        XCTAssertTrue(json.contains(onlineTiles))
        let all = try layers(json)
        XCTAssertEqual(Set(all.map(id)).count, all.count)
        let net = all.filter { id($0).hasSuffix(onlineEnding) }
        XCTAssertTrue(net.allSatisfy { ($0["layout"] as? [String: Any])?["visibility"] as? String == "none" })
        // Every layer from the net has a twin in the region that is painted the same.
        func look(_ l: [String: Any]) -> NSDictionary {
            let paint = l["paint"] as? [String: Any] ?? [:]
            // The fields of the heights are named by schema; what counts is what decides the look.
            return paint.filter { !$0.key.hasSuffix("-height") && !$0.key.hasSuffix("-base") } as NSDictionary
        }
        for l in net {
            let name = String(id(l).dropLast(onlineEnding.count)) + "@hh"
            guard let twin = all.first(where: { id($0) == name }) else { continue }
            XCTAssertEqual(look(twin), look(l), id(l))
        }
        XCTAssertGreaterThan(net.count, 20)
    }

    func testFarOutTheWorldTileFillsInForTheMissingOnes() throws {
        let json = MapStyle.json(dark: false, regions: regions, lang: "de", online: true)
        let sources = try XCTUnwrap(try parse(json)["sources"] as? [String: Any])
        XCTAssertEqual((sources["world"] as? [String: Any])?["maxzoom"] as? Int, 0)
        // Coarse sea, then the region's own land over it, then the net, then the region.
        XCTAssertEqual(try layers(json).prefix(4).map(id), ["bg", "world", "earth@hh", "earth@d"])
        // Relief ends with the region's tiles: not drawn far out, where that edge would show.
        XCTAssertTrue(try layers(json).filter { $0["type"] as? String == "hillshade" }.allSatisfy { $0["minzoom"] as? Int == 7 })
        XCTAssertFalse(MapStyle.json(dark: false, regions: [], lang: "de").contains("world"))
    }

    func testRegionsWinOverTheNet() {
        let box = [53.0, 9.0, 54.0, 11.0]
        XCTAssertFalse(needsOnline([53.5, 9.9, 53.6, 10.0], [box]))
        XCTAssertTrue(needsOnline([53.9, 9.9, 54.1, 10.0], [box]))
        XCTAssertTrue(needsOnline([52.5, 13.3, 52.6, 13.4], [box]))
        XCTAssertTrue(touches([53.9, 9.9, 54.1, 10.0], [box]))
        XCTAssertFalse(touches([52.5, 13.3, 52.6, 13.4], [box]))
    }

    func testBoundsComeFromTheTileHeader() throws {
        var head = [UInt8](repeating: 0, count: 127)
        head.replaceSubrange(0..<7, with: Array("PMTiles".utf8))
        head[7] = 3
        for (i, v) in [Int32(95_500_000), 533_600_000, 104_200_000, 538_000_000].enumerated() {
            for n in 0..<4 { head[102 + 4 * i + n] = UInt8(truncatingIfNeeded: v >> (8 * n)) }
        }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("bounds-\(UUID().uuidString).pmtiles")
        try Data(head).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let box = try XCTUnwrap(tileBounds(file))
        for (a, b) in zip(box, [53.36, 9.55, 53.8, 10.42]) { XCTAssertEqual(a, b, accuracy: 1e-9) }
        XCTAssertNil(tileBounds(URL(fileURLWithPath: "/not/there")))
    }

    func testEveryVariantHoldsTogether() throws {
        let names = Set(mapImageNames)
        for dark in [false, true] {
            for satellite in [false, true] {
                for online in [false, true] {
                    for n in 0...2 {
                        let used = Array(regions.prefix(n))
                        let json = MapStyle.json(dark: dark, regions: used, online: online, boxes: used.map { _ in [53.0, 9, 54, 11] }, satellite: satellite)
                        XCTAssertEqual(json.contains("http"), online || satellite)
                        let sources = try XCTUnwrap(try parse(json)["sources"] as? [String: Any])
                        let all = try layers(json)
                        XCTAssertEqual(Set(all.map(id)).count, all.count)
                        XCTAssertTrue(all.compactMap { $0["source"] as? String }.allSatisfy { sources[$0] != nil })
                        for icon in all.compactMap({ ($0["layout"] as? [String: Any])?["icon-image"] as? String }) {
                            XCTAssertTrue(names.contains(icon), icon)
                        }
                    }
                }
            }
        }
        // The icons that come with the data.
        let at = [0.0, 0.0]
        let me = [Me(at: at, acc: 1, bearing: nil), Me(at: at, acc: 1, bearing: 1), Me(at: at, acc: 1, bearing: 1, vehicle: true)]
        let marks = routeMarks(POI_KINDS.map { RoutePoi(at: at, m: 1, offM: 0, kind: $0, name: "", rank: 0) }, passed: 2)
        for icon in me.map({ icon(meJson($0)) }) + marks.map(\.icon) + [Mark(at: at, icon: "pin", pin: true).icon] {
            XCTAssertTrue(names.contains(icon), icon)
        }
        #if canImport(UIKit)
        XCTAssertEqual(Set(mapImages(dark: false).map(\.0) + [vehicleImageName]), names)
        #endif
    }

    func testAroundTheRoadsOnSatellite() throws {
        let ids = try layers(MapStyle.json(dark: false, regions: regions, online: true, satellite: true)).map(id)
        XCTAssertTrue(ids.contains("minor+@hh"))
        XCTAssertTrue(ids.contains("minor+" + onlineEnding))
        XCTAssertFalse(ids.contains("building+@hh"))
        XCTAssertFalse(ids.contains("relief@hh"))
    }

    func testHighlightsLightUpWhenPassed() {
        let pois = [100.0, 300.0].map { RoutePoi(at: [0, 0], m: $0, offM: 0, kind: "park", name: "", rank: 0) }
        XCTAssertEqual(routeMarks(pois, passed: nil).map(\.icon), ["poi-park", "poi-park"])
        XCTAssertEqual(routeMarks(pois, passed: 100).map(\.icon), ["poi-park-done", "poi-park"])
    }

    private func icon(_ data: Data) -> String {
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let features = json?["features"] as? [[String: Any]] ?? []
        return features.compactMap { ($0["properties"] as? [String: Any])?["icon"] as? String }.first ?? ""
    }
}
