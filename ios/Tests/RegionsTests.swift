import XCTest
@testable import Longcut

private func graphFile(_ size: Int, _ fill: (Int) -> UInt8, format: Int = Catalog.graphFormat) -> Data {
    var d = Data("LONGCUT".utf8)
    d.append(UInt8(format))
    d.append(contentsOf: (0..<size).map(fill))
    return d
}

/// Stands for SHA-256, which the app gets from CryptoKit: 64 hex digits of the content.
private func digest(_ d: Data) -> String {
    var h: UInt64 = 0xcbf29ce484222325
    for b in d { h = (h ^ UInt64(b)) &* 0x100000001b3 }
    return String(repeating: String(format: "%016llx", h), count: 4)
}

/// The release, answering like the server: ranges, 404, a body cut short.
private final class FakeRelease: RegionTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var files: [String: Data] = [:]
    private var asked: [String?] = []
    private var closed = false
    private var breakAt = Int.max
    private var gone = false

    private func locked<T>(_ f: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return f()
    }

    func serve(_ name: String, _ d: Data?) { locked { files[name] = d } }
    /// The `Range` of every request for a graph file.
    var ranges: [String?] { locked { asked } }
    func forget() { locked { asked = [] } }
    /// Holds the graph file back until it is opened again.
    var gate: Bool { get { locked { closed } } set { locked { closed = newValue } } }
    /// So many bytes of the graph file arrive before the connection breaks.
    var cut: Int { get { locked { breakAt } } set { locked { breakAt = newValue } } }
    var down: Bool { get { locked { gone } } set { locked { gone = newValue } } }

    var fetch: CatalogFetch {
        { [self] url in
            if down { throw HttpError() }
            return locked { files[url.lastPathComponent] }
        }
    }

    func listen(_ arrived: @escaping @Sendable (String) -> Void) {}
    func pending() async -> Set<String> { [] }
    func queue(_ wants: [Want]) async {}
    func cancel(_ id: String) async {}

    func fetch(_ want: Want, at: @escaping @Sendable (Int64) -> Void) async throws {
        let have = Int(fileLength(want.target))
        let graph = want.url.lastPathComponent.hasSuffix("graph.bin")
        if graph {
            locked { asked.append(have > 0 ? "bytes=\(have)-" : nil) }
            while gate { try await Task.sleep(nanoseconds: 5_000_000) }
        }
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: tmp) }
        guard let body = locked({ files[want.url.lastPathComponent] }) else {
            try Data().write(to: tmp)
            return try acceptDownload(tmp, status: 404, range: nil, target: want.target, size: want.size)
        }
        let rest = body.dropFirst(have).prefix(graph ? cut : Int.max)
        try Data(rest).write(to: tmp)
        try acceptDownload(tmp, status: have > 0 ? 206 : 200, range: have > 0 ? "bytes \(have)-\(body.count - 1)/\(body.count)" : nil,
                           target: want.target, size: want.size)
        at(want.size)
    }
}

/// A ZIP with stored entries.
private func zip(_ files: [(String, Data)]) -> Data {
    func le(_ values: [(Int, Int)]) -> Data {
        var d = Data()
        for (v, bytes) in values {
            for i in 0..<bytes { d.append(UInt8(truncatingIfNeeded: v >> (8 * i))) }
        }
        return d
    }
    var out = Data()
    var dir = Data()
    for (name, body) in files {
        let n = Data(name.utf8)
        let offset = out.count
        out.append(le([(0x04034b50, 4), (20, 2), (0, 2), (0, 2), (0, 4), (0, 4), (body.count, 4), (body.count, 4), (n.count, 2), (0, 2)]))
        out.append(n)
        out.append(body)
        dir.append(le([(0x02014b50, 4), (20, 2), (20, 2), (0, 2), (0, 2), (0, 4), (0, 4), (body.count, 4), (body.count, 4),
                       (n.count, 2), (0, 2), (0, 2), (0, 2), (0, 2), (0, 4), (offset, 4)]))
        dir.append(n)
    }
    let start = out.count
    out.append(dir)
    out.append(le([(0x06054b50, 4), (0, 4), (files.count, 2), (files.count, 2), (dir.count, 4), (start, 4), (0, 2)]))
    return out
}

@MainActor
final class RegionsTests: XCTestCase {
    private let graph = graphFile(300_000) { UInt8(truncatingIfNeeded: $0) }
    private let search = Data([1, 2, 3])
    private let release = FakeRelease()
    private let url = URL(string: "https://example.org/release/catalog.json")!
    private var base = URL(fileURLWithPath: "/")
    private var root = URL(fileURLWithPath: "/")
    private let hashing: FileHash = { digest(try Data(contentsOf: $0)) }
    private let noInflate: Inflate = { _, _ in throw LoadError.corrupt }

    override func setUp() async throws {
        base = FileManager.default.temporaryDirectory.appendingPathComponent("regions-\(UUID().uuidString)")
        root = base.appendingPathComponent("regions")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        publish(graph)
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: base) }

    private func entry(_ files: [(String, Data)], id: String = "denia", date: String = "2026-12-01", prefix: String? = nil,
                       format: Int = Catalog.graphFormat) -> String {
        let list = files.map { n, b in "{\"name\":\"\(prefix ?? "\(id)-")\(n)\",\"size\":\(b.count),\"sha256\":\"\(digest(b))\"}" }
        let head = "{\"id\":\"\(id)\",\"name\":{\"en\":\"Test\",\"de\":\"Probe\"},\"country\":\"ES\",\"bbox\":[0,0,1,1],"
        let rest = "\"osm_date\":\"\(date)\",\"format\":\(format),\"size\":0,\"files\":[\(list.joined(separator: ","))]}"
        return head + rest
    }

    private func publish(_ graph: Data, date: String = "2026-12-01", served: Data? = nil) {
        let files = [("graph.bin", graph), ("search.bin", search)]
        release.serve("catalog.json", Data("{\"format\":1,\"regions\":[\(entry(files, date: date))]}".utf8))
        release.serve("denia-graph.bin", served ?? graph)
        release.serve("denia-search.bin", search)
    }

    private func download(_ id: String = "denia", free: @escaping FreeSpace = systemFree) async throws {
        try await downloadRegion(url, id, root, fetch: release.fetch, transport: release, hash: hashing, free: free)
    }

    private func failure(_ f: () async throws -> Void) async -> LoadError? {
        do {
            try await f()
            return nil
        } catch {
            return error as? LoadError
        }
    }

    private func read(_ path: String) -> Data? { try? Data(contentsOf: root.appendingPathComponent(path)) }
    private func names(_ dir: URL) -> [String] { (try? FileManager.default.contentsOfDirectory(atPath: dir.path))?.sorted() ?? [] }

    private func store() -> RegionStore {
        RegionStore(dir: root, url: url, fetch: release.fetch, transport: release, hash: hashing, inflate: noInflate)
    }

    private func eventually(_ what: () -> Bool) async throws {
        for _ in 0..<1000 where !what() { try await Task.sleep(nanoseconds: 5_000_000) }
        XCTAssert(what(), "in time")
    }

    func testResumesAfterABreak() async throws {
        release.cut = 100_000
        var e = await failure { try await download() }
        XCTAssertEqual(e, .net)
        XCTAssertNil(read("denia/graph.bin"))
        // Half downloads must never look like a region.
        XCTAssertNil(read(".denia.part/graph.bin"))
        XCTAssertEqual(recoverRegions(root)["denia"]?.done, 100_000)
        release.cut = Int.max
        e = await failure { try await download() }
        XCTAssertNil(e)
        XCTAssertEqual(release.ranges.last ?? nil, "bytes=100000-")
        XCTAssertEqual(read("denia/graph.bin"), graph)
        XCTAssertEqual(names(root), ["denia"])
    }

    func testDamagedUpdateKeepsOldRegion() async throws {
        try await download()
        let newer = graphFile(1000) { _ in 7 }
        publish(newer, date: "2026-12-24", served: graphFile(1000) { _ in 8 })
        let e = await failure { try await download() }
        XCTAssertEqual(e, .corrupt)
        XCTAssertEqual(read("denia/graph.bin"), graph)
        publish(newer, date: "2026-12-24")
        try await download()
        XCTAssertEqual(read("denia/graph.bin"), newer)
        removeRegion(root, "denia")
        XCTAssertEqual(names(root), [])
    }

    func testNamesEveryFailure() async throws {
        var e = await failure { try await download(free: { _ in 1000 }) }
        XCTAssertEqual(e, .space)
        XCTAssert(release.ranges.isEmpty)
        e = await failure { try await download("hamburg") }
        XCTAssertEqual(e, .gone)
        publish(graphFile(10, { _ in 0 }, format: Catalog.graphFormat + 1))
        e = await failure { try await download() }
        XCTAssertEqual(e, .newer)
        release.serve("catalog.json", Data("{\"format\":2}".utf8))
        e = await failure { _ = try await regionCatalog(url, release.fetch) }
        XCTAssertEqual(e, .newer)
        release.serve("catalog.json", Data("<html>".utf8))
        e = await failure { _ = try await regionCatalog(url, release.fetch) }
        XCTAssertEqual(e, .corrupt)
        release.serve("catalog.json", nil)
        let none = try await regionCatalog(url, release.fetch)
        XCTAssertEqual(none, [])
        release.down = true
        e = await failure { _ = try await regionCatalog(url, release.fetch) }
        XCTAssertEqual(e, .net)
    }

    func testAnswersThatDoNotFit() async throws {
        let tmp = base.appendingPathComponent("tmp")
        let target = base.appendingPathComponent("target")
        func answer(_ status: Int, _ range: String?, _ body: [UInt8]) -> LoadError? {
            do {
                try Data(body).write(to: tmp)
                try acceptDownload(tmp, status: status, range: range, target: target, size: 4)
                return nil
            } catch {
                return error as? LoadError
            }
        }
        XCTAssertEqual(answer(200, nil, [1, 2]), .net)
        XCTAssertEqual(fileLength(target), 2)
        XCTAssertEqual(answer(404, nil, [9]), .net)
        XCTAssertEqual(fileLength(target), 2)
        XCTAssertNil(answer(206, "bytes 2-3/4", [3, 4]))
        XCTAssertEqual(try Data(contentsOf: target), Data([1, 2, 3, 4]))
        // A resumed transfer of the system: 206, but the whole file.
        XCTAssertNil(answer(206, "bytes 2-3/4", [5, 6, 7, 8]))
        XCTAssertEqual(try Data(contentsOf: target), Data([5, 6, 7, 8]))
        for (status, range, body) in [(206, "bytes 0-1/4", [1, 2]), (416, "", []), (200, "", [1, 2, 3, 4, 5])] as [(Int, String, [UInt8])] {
            try Data([1]).write(to: target)
            XCTAssertEqual(answer(status, range, body), .corrupt)
            XCTAssertFalse(FileManager.default.fileExists(atPath: target.path))
        }
    }

    func testCatalogIsStrict() async throws {
        func read(_ entries: String...) throws -> [RegionInfo] {
            try Catalog.parse(Data("{\"format\":1,\"regions\":[\(entries.joined(separator: ","))]}".utf8))
        }
        let good = [("graph.bin", graph), ("search.bin", search)]
        XCTAssertEqual(try read(entry(good)).first?.label("de"), "Probe")
        XCTAssertEqual(try read(entry(good)).first?.label("fr"), "Test")
        for bad in [
            entry(good, prefix: ""),
            entry(good, prefix: "denia-../"),
            entry(good + [("run.sh", search)]),
            entry(good + [("region.json", search)]),
            entry([("graph.bin", graph)]),
            entry(good, id: "../x"),
        ] {
            XCTAssertThrowsError(try read(bad), bad) { XCTAssertEqual($0 as? LoadError, .corrupt) }
        }
        XCTAssertThrowsError(try read(entry(good), entry(good))) { XCTAssertEqual($0 as? LoadError, .corrupt) }
        // A newer package with unknown files does not make the list unreadable.
        let newer = try read(entry(good + [("cameras.bin", search)], format: Catalog.graphFormat + 1))
        XCTAssert(newer[0].tooNew && newer[0].files.isEmpty)
    }

    func testDeletingStopsARunningUpdate() async throws {
        try await download()
        publish(graphFile(300_000) { _ in 3 }, date: "2026-12-24")
        release.gate = true
        release.forget()
        let loader = store()
        var changes = 0
        loader.onChange = { changes += 1 }
        loader.start("denia")
        try await eventually { !release.ranges.isEmpty }
        loader.delete("denia")
        release.gate = false
        await loader.wait("denia")
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(changes, 1)
        XCTAssertEqual(names(root), [])
        XCTAssertEqual(loader.catalog, .idle)
    }

    func testInstalledRegionsUpdateThemselvesOnceADay() async throws {
        let stamp = base.appendingPathComponent("checked")
        let loader = store()
        var held = false
        loader.hold = { held }
        func date() -> String? { read("denia/region.json").flatMap { try? Catalog.parseInfo($0).osmDate } }
        // Nothing installed: nothing is asked or loaded.
        await loader.autoUpdate(stamp: stamp)?.value
        XCTAssertEqual(loader.catalog, .idle)
        XCTAssertEqual(names(root), [])

        try await download()
        publish(graphFile(300_000) { _ in 3 }, date: "2026-12-24")
        held = true
        XCTAssertNil(loader.autoUpdate(stamp: stamp))
        XCTAssertEqual(date(), "2026-12-01")

        // Leaving the Wi-Fi halfway stops it without a fault, and the day does not count.
        held = false
        release.gate = true
        release.forget()
        let first = loader.autoUpdate(stamp: stamp)
        try await eventually { !release.ranges.isEmpty }
        held = true
        release.gate = false
        await first?.value
        try await eventually { loader.loads["denia"]?.running == false }
        XCTAssertNil(loader.loads["denia"]?.error)
        XCTAssertEqual(date(), "2026-12-01")
        XCTAssertFalse(FileManager.default.fileExists(atPath: stamp.path))

        held = false
        await loader.autoUpdate(stamp: stamp)?.value
        XCTAssert(FileManager.default.fileExists(atPath: stamp.path))
        XCTAssertEqual(date(), "2026-12-24")
        XCTAssert(loader.loads.isEmpty)

        publish(graph, date: "2026-12-25")
        XCTAssertNil(loader.autoUpdate(stamp: stamp))
        XCTAssertEqual(date(), "2026-12-24")
    }

    private func imported(_ files: [(String, Data)]?) throws -> String {
        let file = base.appendingPathComponent("in.longcut")
        try (files.map(zip) ?? Data("kein zip".utf8)).write(to: file)
        return try importRegion(file, root, inflate: noInflate, hash: hashing)
    }

    func testImportsOnlyCleanArchives() async throws {
        let json = Data(entry([("graph.bin", graph)], id: "hamburg", prefix: "").utf8)
        XCTAssertEqual(try imported([("region.json", json), ("graph.bin", graph), ("NOTICE", Data([1]))]), "hamburg")
        XCTAssertEqual(read("hamburg/graph.bin"), graph)
        let bad: [[(String, Data)]?] = [
            [("region.json", json), ("graph.bin", graph), ("../evil", Data([1]))],
            [("region.json", json), ("graph.bin", Data(count: graph.count))],
            [("region.json", json)],
            [("graph.bin", graph)],
            nil,
        ]
        for files in bad {
            XCTAssertThrowsError(try imported(files)) { XCTAssertEqual($0 as? LoadError, .corrupt) }
        }
        let newer = Data(entry([("graph.bin", graph)], id: "hamburg", prefix: "", format: Catalog.graphFormat + 1).utf8)
        XCTAssertThrowsError(try imported([("cameras.bin", search), ("region.json", newer)])) { XCTAssertEqual($0 as? LoadError, .newer) }
        XCTAssertEqual(names(root), ["hamburg"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: base.appendingPathComponent("evil").path))
    }

    #if !os(Linux)
    func testInflatesADeflatedEntry() async throws {
        let packed = "UEsDBBQAAAAIAE25ml1g1OAvFwAAAEAGAAAGAAAATk9USUNFy8nPS08uLVHIGaVH6VF6lB6lR2kSaABQSwECFAMUAAAACABNuZpdYNTgLxcAAABABgAABgAAAAAAAAAAAAAAgAEAAAAATk9USUNFUEsFBgAAAAABAAEANAAAADsAAAAAAA=="
        let file = base.appendingPathComponent("deflated.zip")
        try XCTUnwrap(Data(base64Encoded: packed)).write(to: file)
        let handle = try FileHandle(forReadingFrom: file)
        var out = Data()
        try zipRead(handle, try XCTUnwrap(zipEntries(handle).first), inflateRaw) { out.append($0) }
        XCTAssertEqual(out, Data(String(repeating: "longcut ", count: 200).utf8))
    }
    #endif

    func testRejectsBadNames() async {
        for bad in ["{\"id\":\"../x\"}", "{\"id\":\"Denia\"}", "{\"id\":\"a\",\"files\":[{\"name\":\"../graph.bin\",\"size\":1}]}", "nix"] {
            XCTAssertThrowsError(try Catalog.parseInfo(Data(bad.utf8)), bad) { XCTAssertEqual($0 as? LoadError, .corrupt) }
        }
        XCTAssertEqual(try Catalog.parseInfo(Data("{\"id\":\"a\",\"files\":[{\"name\":\"map-2026-12-24.pmtiles\",\"size\":1}]}".utf8)).id, "a")
    }

    func testRowsAreOrderedByWhereOneIs() async {
        func offer(_ id: String, _ country: String, _ lat: Double) -> RegionInfo {
            RegionInfo(id: id, bbox: [lat - 0.2, 9, lat + 0.2, 10], country: country)
        }
        let offers = [offer("amsterdam", "NL", 52.3), offer("denia", "ES", 38.8), offer("hamburg", "DE", 53.5)]
        func ids(_ at: LatLon?, _ country: String) -> [String] {
            regionRows([], sizeOf: { _ in 0 }, offers: offers, loads: [:], at: at, country: country).map(\.id)
        }
        XCTAssertEqual(ids([53.55, 9.99], ""), ["hamburg", "amsterdam", "denia"])
        XCTAssert(regionRows([], sizeOf: { _ in 0 }, offers: offers, loads: [:], at: [53.55, 9.99])[0].here)
        XCTAssertEqual(ids(nil, "ES"), ["denia", "amsterdam", "hamburg"])
        // Neither position nor a known country: by name, and nothing is marked.
        XCTAssertEqual(ids(nil, "XX"), ["amsterdam", "denia", "hamburg"])
        XCTAssertFalse(regionRows([], sizeOf: { _ in 0 }, offers: offers, loads: [:]).contains { $0.here })
    }

    func testRowsMarkNewerData() async {
        let have = [Meta(id: "denia", name: "Dénia", bbox: [0, 0, 0, 0], osmDate: "2026-12-01")]
        let offers = [RegionInfo(id: "denia", osmDate: "2026-12-24"),
                      RegionInfo(id: "hamburg", name: ["en": "Hamburg"], format: Catalog.graphFormat + 1)]
        let rows = regionRows(have, sizeOf: { _ in 5 }, offers: offers, loads: [:])
        XCTAssertEqual(rows.map(\.id), ["denia", "hamburg"])
        XCTAssert(rows[0].installed && rows[0].newer)
        XCTAssert(!rows[1].installed && rows[1].needsApp)
        XCTAssertNil(rows[1].load)
        // The same map date with other files, e.g. a better search.bin, is newer too; an older offer never is.
        func newer(_ date: String, _ changed: Bool) -> Bool {
            regionRows(have, sizeOf: { _ in 5 }, offers: [RegionInfo(id: "denia", osmDate: date)], loads: [:], changed: { _ in changed })[0].newer
        }
        XCTAssert(newer("2026-12-01", true))
        XCTAssert(!newer("2026-12-01", false) && !newer("2026-11-01", true))
    }
}
