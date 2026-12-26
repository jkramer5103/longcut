import XCTest
@testable import Longcut

final class RegionsTests: XCTestCase {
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
