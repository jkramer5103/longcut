import XCTest
@testable import Longcut

/// The order of the voices, from VoiceTest.kt.
// Async, as XCTest on Linux cannot run synchronous tests of the main actor.
@MainActor final class VoiceTests: XCTestCase {
    /// Instead of sound: what would be spoken lands in the log.
    private final class Studio: SystemOutput, NeuralOutput {
        var log: [String] = []
        var end: (@MainActor () -> Void)?
        var systemWorks = true
        var ready: Set<String> = []
        var computing: (@MainActor () -> Void)?
        var call = false

        func play(_ line: VoiceLine, _ done: @escaping @MainActor (Bool) -> Void) {
            if !systemWorks { return done(false) }
            log.append("system \(line.text)")
            end = { done(true) }
        }
        func prepare(_ line: VoiceLine, _ then: @escaping @MainActor () -> Void) {
            computing = {
                self.ready.insert(line.text)
                then()
            }
        }
        func play(_ line: VoiceLine, _ done: @escaping @MainActor () -> Void) -> Bool {
            if !ready.contains(line.text) { return false }
            log.append("neural \(line.text)")
            end = done
            return true
        }
        func stop() { log.append("stop") }
        func close() { log.append("closed") }
        var spoken: [String] { log.filter { $0.hasPrefix("system ") || $0.hasPrefix("neural ") } }
    }

    private let studio = Studio()
    private lazy var speaker: Speaker = {
        let s = studio
        return Speaker(system: s, neural: s, duck: { s.log.append($0 ? "duck" : "unduck") }, allowed: { !s.call })
    }()
    private let german = Locale(identifier: "de_DE")

    private func say(_ text: String, urgent: Bool = false) { speaker.speak(text, german, urgent: urgent) }

    func testPreparedLineUsesNeuralVoice() async {
        speaker.prepare("links", german)
        studio.computing!()
        say("links")
        XCTAssertEqual(studio.spoken, ["neural links"])
    }

    func testUnpreparedLineSpeaksAtOnceWithSystemVoice() async {
        speaker.prepare("links", german)
        say("links")
        XCTAssertEqual(studio.spoken, ["system links"])
    }

    func testNewLineReplacesTheWaitingOne() async {
        say("eins")
        say("zwei")
        say("drei")
        studio.end!()
        XCTAssertEqual(studio.spoken, ["system eins", "system drei"])
        studio.end!()
        XCTAssertEqual(speaker.state, .idle)
        XCTAssertEqual(studio.log.last, "unduck")
    }

    func testUrgentLineCutsInAndDropsTheWaitingOne() async {
        say("eins")
        say("zwei")
        let old = studio.end!
        say("halt", urgent: true)
        XCTAssertTrue(studio.log.contains("stop"))
        old()
        XCTAssertEqual(speaker.state, .speaking)
        studio.end!()
        XCTAssertEqual(studio.spoken, ["system eins", "system halt"])
        XCTAssertEqual(speaker.state, .idle)
    }

    func testWithoutSystemVoiceItWaitsForTheNeuralOne() async {
        studio.systemWorks = false
        say("links")
        XCTAssertEqual(studio.spoken, [])
        studio.computing!()
        XCTAssertEqual(studio.spoken, ["neural links"])
    }

    func testStaysQuietDuringCalls() async {
        say("eins")
        say("zwei")
        studio.call = true
        studio.end!()
        say("drei")
        XCTAssertEqual(studio.spoken, ["system eins"])
        XCTAssertEqual(speaker.state, .idle)
    }

    func testCloseLetsTheLastLineFinish() async {
        say("da")
        speaker.close()
        XCTAssertFalse(studio.log.contains("closed"))
        studio.end!()
        XCTAssertTrue(studio.log.contains("closed"))
    }

    private func voice(_ name: String, _ locale: String, _ quality: Int = 300, network: Bool = false, features: Set<String> = []) -> VoiceInfo {
        VoiceInfo(name: name, locale: Locale(identifier: locale), quality: quality, latency: 300, network: network, features: features)
    }

    func testPicksOfflineVoiceByGenderThenCountryThenQuality() async {
        var all = [
            voice("de-de-x-online", "de_DE", 500, network: true),
            voice("de-de-x-missing", "de_DE", 500, features: ["notInstalled"]),
            voice("de-de-female-1", "de_DE", 400),
            voice("de-de-x-plain", "de_DE", 500),
            voice("de-at-x", "de-AT", 500, features: ["gender=male"]),
            voice("en-us-male", "en_US", 500),
        ]
        XCTAssertEqual(pickVoice(all, german, .female)?.name, "de-de-female-1")
        XCTAssertEqual(pickVoice(all, german, .male)?.name, "de-at-x")
        XCTAssertNil(pickVoice(all, Locale(identifier: "fr_FR"), .male))
        all.remove(at: 4)
        XCTAssertEqual(pickVoice(all, german, .male)?.name, "de-de-x-plain")
    }
}

/// The download cases of VoiceTest.kt, with the transfer handed in; bzip2 is left out, so the archive is a plain tar.
final class VoiceModelTests: XCTestCase {
    private var root: URL!

    override func setUp() {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    /// What the server was asked for: how much of the part was already there.
    private final class Server: @unchecked Sendable {
        var from: [Int64] = []
    }

    private func tar(_ paths: [String]) -> Data {
        var out = Data()
        for path in paths {
            let body = Data(path.utf8)
            var header = [UInt8](repeating: 0, count: 512)
            header.replaceSubrange(0..<path.utf8.count, with: Array(path.utf8))
            let size = String(body.count, radix: 8)
            header.replaceSubrange(124..<(124 + size.utf8.count), with: Array(size.utf8))
            header[156] = 0x30
            out.append(contentsOf: header)
            out.append(body)
            out.append(Data(count: (512 - body.count % 512) % 512))
        }
        out.append(Data(count: 1024))
        return out
    }

    private var archive: Data { tar(VoiceModel.files.sorted().map { "model/\($0)" } + ["model/../evil", "/etc/other"]) }

    private func load(_ data: Data, _ server: Server, sha: String = "right", free: Int64 = .max) async throws {
        try await VoiceModel.download(
            root, size: Int64(data.count), sha: sha, free: { _ in free },
            fetch: { _, part, _, at in
                let have = fileLength(part)
                server.from.append(have)
                var all = (try? Data(contentsOf: part)) ?? Data()
                all.append(data.dropFirst(Int(have)))
                try all.write(to: part)
                at(Int64(all.count))
            },
            hash: { url in (try? Data(contentsOf: url)) == data ? "right" : "wrong" },
            // Small pieces, so that headers and bodies are cut.
            bunzip: { url, sink in
                let all = try Data(contentsOf: url)
                for i in stride(from: 0, to: all.count, by: 700) { try sink(all[i..<min(i + 700, all.count)]) }
            })
    }

    private func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: root.appendingPathComponent(path).path) }

    private func failure(_ run: () async throws -> Void) async -> LoadError? {
        do { try await run() } catch { return error as? LoadError }
        return nil
    }

    func testInstallsOnlyWithMatchingChecksumAndResumes() async throws {
        let data = archive
        let server = Server()
        let error = await failure { try await self.load(data, server, sha: String(repeating: "0", count: 64)) }
        XCTAssertEqual(error, .corrupt)
        XCTAssertFalse(VoiceModel.installed(root))
        XCTAssertFalse(exists("voice/model.part"))

        try data.prefix(10).write(to: root.appendingPathComponent("voice/model.part"))
        try await load(data, server)
        XCTAssertEqual(server.from.last, 10)
        XCTAssertTrue(VoiceModel.installed(root))
        XCTAssertFalse(exists("voice/model.part"))
        XCTAssertFalse(exists("voice/model.tmp"))
        XCTAssertFalse(exists("voice/evil"))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: VoiceModel.dir(root).path).sorted(), VoiceModel.files.sorted())
        XCTAssertEqual(try Data(contentsOf: VoiceModel.dir(root).appendingPathComponent("voice.bin")), Data("model/voice.bin".utf8))

        VoiceModel.delete(root)
        XCTAssertFalse(VoiceModel.installed(root))
    }

    func testNoSpaceFetchesNothing() async {
        let server = Server()
        let error = await failure { try await self.load(self.archive, server, free: VoiceModel.installedBytes) }
        XCTAssertEqual(error, .space)
        XCTAssertEqual(server.from, [])
    }

    func testAnArchiveThatLacksAFileIsNotInstalled() async {
        let data = tar(["model/voice.bin", "model/voice.bin.exe"])
        let error = await failure { try await self.load(data, Server()) }
        XCTAssertEqual(error, .corrupt)
        XCTAssertFalse(VoiceModel.installed(root))
        XCTAssertFalse(exists("voice/model.tmp"))
    }

    func testRangeAnswers() {
        XCTAssertEqual(try partStart(status: 200, range: nil, have: 10), 0)
        XCTAssertEqual(try partStart(status: 206, range: "bytes 10-19/20", have: 10), 10)
        for (status, range, want) in [(206, "bytes 0-19/20", LoadError.corrupt), (416, "", .corrupt), (503, "", .net)] {
            XCTAssertThrowsError(try partStart(status: status, range: range, have: 10)) { XCTAssertEqual($0 as? LoadError, want) }
        }
    }

    #if !os(Linux)
    /// The system's libbz2 with a real stream: "natural voice" and a new line.
    func testBunzip() throws {
        let packed = Data(base64Encoded: "QlpoOTFBWSZTWfXgbxsAAARRgAAQQAAqJZcAIAAimmJsjQgGgCPkAEhJ0tF3JFOFCQ9eBvGw")!
        let file = root.appendingPathComponent("a.bz2")
        try packed.write(to: file)
        var out = Data()
        try bunzip2(file) { out.append($0) }
        XCTAssertEqual(String(decoding: out, as: UTF8.self), "natural voice\n")
        try packed.dropLast(6).write(to: file)
        XCTAssertThrowsError(try bunzip2(file) { _ in })
    }
    #endif
}
