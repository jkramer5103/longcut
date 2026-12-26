// The part of UpdateTest.kt that applies: iOS only shows a newer release. Channels, variants and checksums of APKs
// have no counterpart.
import Foundation
import XCTest
@testable import Longcut

private func answer(_ tag: String, _ url: String = "https://github.com/norobb/longcut/releases/tag/v1.2.0") -> Data {
    Data(#"{"tag_name":"\#(tag)","body":"Neu:\r\n- alles","html_url":"\#(url)"}"#.utf8)
}

private final class Asked: @unchecked Sendable { var count = 0 }

final class UpdateTests: XCTestCase {
    func testVersionsCompareByNumber() {
        XCTAssertTrue(isNewer("v1.10.0", "1.9.3"))
        XCTAssertFalse(isNewer("v1.1.0", "1.1.0"))
        XCTAssertFalse(isNewer("v1.0.9", "1.1.0"))
        XCTAssertFalse(isNewer("nightly", "1.1.0"))
        XCTAssertFalse(isNewer("v1.1.0", "1.1.0-ci.7"))
    }

    func testOnlyANewerReleaseOfThisRepository() {
        let r = parseRelease(answer("v1.2.0"), "1.1.0")
        XCTAssertEqual(r?.version, "1.2.0")
        XCTAssertEqual(r?.notes, "Neu:\n- alles")
        XCTAssertNil(parseRelease(answer("v1.2.0"), "1.2.0"))
        XCTAssertNil(parseRelease(answer("v1.2.0"), "1.3.0"))
        XCTAssertNil(parseRelease(answer("ci"), "1.1.0"))
        XCTAssertNil(parseRelease(answer("v1.2.0", "https://evil.example/releases/"), "1.1.0"))
        XCTAssertNil(parseRelease(Data("{}".utf8), "1.1.0"))
    }

    /// Once a day by itself, at once on a tap, never during guidance or when switched off.
    @MainActor func testWhenGitHubIsAsked() async {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let asked = Asked()
        let updater = Updater(dir: dir, version: "1.1.0") { _ in
            asked.count += 1
            return answer("v1.2.0")
        }
        XCTAssertNil(updater.check(manual: false, auto: false, guiding: false))
        XCTAssertNil(updater.check(manual: true, auto: true, guiding: true))
        await updater.check(manual: false, auto: true, guiding: false)?.value
        await updater.check(manual: false, auto: true, guiding: false)?.value
        XCTAssertEqual(asked.count, 1)
        XCTAssertEqual(updater.release?.version, "1.2.0")
        updater.dismissed = true
        await updater.check(manual: true, auto: false, guiding: false)?.value
        XCTAssertEqual(asked.count, 2)
        XCTAssertFalse(updater.dismissed)

        let offline = Updater(dir: dir.appendingPathComponent("none"), version: "1.1.0") { _ in throw HttpError() }
        await offline.check(manual: false, auto: true, guiding: false)?.value
        XCTAssertEqual(offline.state, .idle)
        await offline.check(manual: true, auto: true, guiding: false)?.value
        XCTAssertEqual(offline.state, .failed)

        // No release yet is nothing to offer.
        let empty = Updater(dir: dir.appendingPathComponent("empty"), version: "1.1.0") { _ in nil }
        await empty.check(manual: true, auto: true, guiding: false)?.value
        XCTAssertEqual(empty.state, .current)
    }
}
