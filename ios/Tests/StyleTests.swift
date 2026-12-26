// What of StyleTest applies: unique layers with a source, one font each, and its glyphs are there.
import XCTest
@testable import Longcut

final class StyleTests: XCTestCase {
    func testLayersAreUniqueAndHaveASourceAndGlyphs() throws {
        let files = [
            MapFiles(id: "denia", map: URL(fileURLWithPath: "/d/map.pmtiles"), relief: URL(fileURLWithPath: "/d/relief.pmtiles")),
            MapFiles(id: "hamburg", map: URL(fileURLWithPath: "/h/map.pmtiles")),
        ]
        for dark in [false, true] {
            let style = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(MapStyle.json(dark: dark, regions: files).utf8)) as? [String: Any])
            let sources = try XCTUnwrap(style["sources"] as? [String: Any])
            let layers = try XCTUnwrap(style["layers"] as? [[String: Any]])
            let ids = layers.compactMap { $0["id"] as? String }
            XCTAssertEqual(ids.count, layers.count)
            XCTAssertEqual(Set(ids).count, ids.count)
            XCTAssertTrue(layers.compactMap { $0["source"] as? String }.allSatisfy { sources[$0] != nil })
            XCTAssertNil(sources["relief-hamburg"])
            // Several fonts in one layer are looked up as one folder, which is missing offline.
            for font in layers.compactMap({ ($0["layout"] as? [String: Any])?["text-font"] as? [String] }) {
                XCTAssertEqual(font.count, 1)
                XCTAssertTrue(FileManager.default.fileExists(atPath: glyphs(font[0])), font[0])
            }
        }
    }

    private func glyphs(_ font: String) -> String {
        #if os(Linux)
        "/r/app/src/main/assets/fonts/\(font)/0-255.pbf"
        #else
        // The app bundle carries the same folder.
        Bundle.main.bundlePath + "/fonts/\(font)/0-255.pbf"
        #endif
    }
}
