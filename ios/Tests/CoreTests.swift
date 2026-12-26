// The Swift types against the real core: the fixture graph of wasm/src/bin/fixture.rs.
import XCTest
@testable import Longcut

final class CoreTests: XCTestCase {
    private struct Fixture: Decodable { let graph, search: Data; let requests, expected: [String] }

    func testAnswersOfTheCoreDecode() async throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "fixture", withExtension: "json"))
        // `Data` reads base64 by itself.
        let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let region = root.appending(path: "test", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: region, withIntermediateDirectories: true)
        try fixture.graph.write(to: region.appending(path: "graph.bin"))
        try fixture.search.write(to: region.appending(path: "search.bin"))
        let core = Core(root: root)

        let metas: [Meta] = try await core.call("regions", Nothing())
        XCTAssertEqual(metas.map(\.id), ["test"])

        let from = [53.55002, 9.99002], to = [53.55998, 10.0]
        let routes: Routes = try await core.call("route", RouteReq(from: from, to: to, profile: .foot, time: 1_782_040_000, only: .direct))
        let expected: Routes = try XCTUnwrap(Core.decode(Data(fixture.expected[1].utf8)))
        XCTAssertEqual(routes.routes, expected.routes)
        XCTAssertEqual(routes.routes.first?.kind, .direct)

        let hits: [Hit] = try await core.call("search", SearchReq(q: "Hamburg", limit: 5))
        XCTAssertEqual(hits.first?.name, "Hamburg")

        // The route goes back into the core: every field it needs has to survive Swift.
        let route = try XCTUnwrap(routes.routes.first)
        let started: NavView? = try core.ask("nav_start", NavStart(route: route, profile: .foot))
        // No view before the first fix: a plain null, not an error.
        XCTAssertNil(started)
        let moved: NavView? = try core.ask("nav_fix", Fix(at: from, acc: 5, t: 1_782_040_000_000))
        XCTAssertGreaterThan(try XCTUnwrap(moved).leftM, 1000)

        do {
            let _: Routes = try await core.call("route", RouteReq(from: [0, 0], to: to, profile: .foot, time: 0))
            XCTFail("outside every region")
        } catch let error as CoreError {
            XCTAssertEqual(error.code, "outside_region")
        }
    }

    func testCatalogRefusesPathsAsFileNames() throws {
        func catalog(_ name: String) -> Data {
            let sha = String(repeating: "0", count: 64)
            let files = [name, "x-graph.bin", "x-search.bin"].map { "{\"name\":\"\($0)\",\"size\":1,\"sha256\":\"\(sha)\"}" }
            return Data("{\"format\":1,\"regions\":[{\"id\":\"x\",\"name\":{},\"bbox\":[0,0,1,1],\"format\":2,\"files\":[\(files.joined(separator: ","))]}]}".utf8)
        }
        XCTAssertEqual(try Catalog.parse(catalog("x-NOTICE")).first?.files.first?.name, "NOTICE")
        for bad in ["x-../graph.bin", "../x-NOTICE", "x-region.json"] {
            XCTAssertThrowsError(try Catalog.parse(catalog(bad)), bad)
        }
    }
}
