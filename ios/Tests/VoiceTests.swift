import XCTest
@testable import Longcut

/// The cases of VoiceTest.kt that are not about the model download of the natural voice.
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
