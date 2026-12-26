// The twin of ReportTest.kt.
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import Longcut

/// The repository; the simulator shares the disk of the Mac.
func repoFile(_ path: String) throws -> String {
    #if os(Linux)
    let root = URL(fileURLWithPath: "/r")
    #else
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    #endif
    return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
}

private func query(_ url: String) -> [String: String] {
    var all: [String: String] = [:]
    for pair in url.drop(while: { $0 != "?" }).dropFirst().split(separator: "&") {
        let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
        all[String(parts[0])] = String(parts[1]).removingPercentEncoding
    }
    return all
}

private final class Seen: @unchecked Sendable { var request: URLRequest? }

final class ReportTests: XCTestCase {
    /// The forms are the contract: every parameter must be a field id of the chosen form.
    func testParametersAreFieldsOfTheForm() throws {
        for kind in ReportKind.allCases {
            let form = try repoFile(".github/ISSUE_TEMPLATE/\(kind.template)")
            let q = query(issueUrl(kind, "a", "b", "c"))
            XCTAssertEqual(q["template"], kind.template)
            for key in q.keys where key != "template" {
                XCTAssertNotNil(form.range(of: "\\bid: \(key)\\b", options: .regularExpression), "\(kind) \(key)")
            }
        }
    }

    func testTextArrivesAsWritten() {
        let q = query(issueUrl(.bug, "1 + 1 = 2 & more?\n#ü", "Longcut 1", "at a.b(C.kt:1)"))
        XCTAssertEqual(q["what"], "1 + 1 = 2 & more?\n#ü")
        XCTAssertEqual(q["log"], "at a.b(C.kt:1)")
        XCTAssertNil(query(issueUrl(.route, "x", "y", "trace"))["log"])
        XCTAssertEqual(Set(query(issueUrl(.idea, "x", "y", "trace")).keys), ["template", "what"])
    }

    func testALongAddressLosesTheLogBeforeTheText() throws {
        let log = String(repeating: "at a.b(C.kt:1)\n", count: 1000)
        let what = String(repeating: "Ö", count: 200)
        let url = issueUrl(.bug, what, "d", log)
        XCTAssertLessThanOrEqual(url.utf8.count, MAX_URL)
        XCTAssertGreaterThan(url.utf8.count, MAX_URL - 100)
        XCTAssertEqual(query(url)["what"], what)
        XCTAssertTrue(log.hasPrefix(try XCTUnwrap(query(url)["log"])))
        let text = issueUrl(.bug, String(repeating: "Ö", count: 3000), "d", log)
        XCTAssertLessThanOrEqual(text.utf8.count, MAX_URL)
        XCTAssertNil(query(text)["log"])
    }

    func testASentReportStaysSmallAndLosesTheLogFirst() {
        let log = String(repeating: "at a.b(C.kt:1)\n", count: 1000)
        let what = String(repeating: "Ö", count: 200)
        let short = reportBody(.bug, what, "details", log)
        XCTAssertTrue((MAX_REPORT - 10...MAX_REPORT).contains(short.utf8.count), "\(short.utf8.count)")
        XCTAssertTrue(short.hasPrefix(what + "\n\ndetails\n\nat a.b"))
        let long = reportBody(.bug, String(repeating: "\u{1F6B2}", count: 1500), "details", log)
        XCTAssertLessThanOrEqual(long.utf8.count, MAX_REPORT)
        XCTAssertTrue(long.hasSuffix("\u{1F6B2}\n\ndetails"))
        XCTAssertEqual(reportBody(.idea, " x ", "details", "trace"), "x")
        XCTAssertEqual(reportBody(.route, "x", "details", "trace"), "x\n\ndetails")
    }

    func testAReportIsPostedAsPlainTextAndFailureIsTold() async {
        let seen = Seen()
        let ok = await postReport(.route, "Über den Berg", url: "https://example.org/topic") { r in
            seen.request = r
            return 200
        }
        XCTAssertTrue(ok)
        XCTAssertEqual(seen.request?.httpMethod, "POST")
        XCTAssertEqual(seen.request?.value(forHTTPHeaderField: "Title"), "route")
        XCTAssertEqual(seen.request?.httpBody, Data("Über den Berg".utf8))
        let busy = await postReport(.bug, "x", send: { _ in 429 })
        XCTAssertFalse(busy)
        let gone = await postReport(.bug, "x", send: { _ in throw HttpError() })
        XCTAssertFalse(gone)
    }

    func testDetailsNameNoPlaceButTheRegions() {
        XCTAssertEqual(reportDetails("1.3.0 debug", "iPhone15,2", "18.2", "de-DE", ["Hamburg"], "foot, scenic"),
                       "Longcut 1.3.0 debug\niPhone15,2\niOS 18.2\nLanguage: de-DE\nRegions: Hamburg\nRoute: foot, scenic")
        XCTAssertTrue(reportDetails("1", "m", "17", "en", [], nil).hasSuffix("Regions: none"))
    }

    func testACrashIsKeptWithoutItsMessages() {
        // The reason of the exception is never handed in: only its name and the frames.
        let trace = crashTrace("NSRangeException", [
            "0   CoreFoundation                      0x000000018a1b2c3d __exceptionPreprocess + 164",
            "1   Longcut                             0x0000000104000000 $s7Longcut4PlanV + 12",
        ])
        XCTAssertEqual(trace, "NSRangeException\n  at CoreFoundation __exceptionPreprocess + 164\n  at Longcut $s7Longcut4PlanV + 12\n")
        let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        XCTAssertNil(lastCrash(dir))
        keepCrash(dir, trace, version: "1.3.0")
        XCTAssertEqual(lastCrash(dir), "Longcut 1.3.0\n" + trace)
        forgetCrash(dir)
        XCTAssertNil(lastCrash(dir))
    }

    func testAMetricKitCrashBecomesTheSameKindOfTrace() {
        let tree = #"{"callStacks":[{"threadAttributed":false,"callStackRootFrames":[{"binaryName":"other"}]},{"threadAttributed":true,"callStackRootFrames":[{"binaryName":"libswiftCore.dylib","offsetIntoBinaryTextSegment":7,"subFrames":[{"binaryName":"Longcut","binaryUUID":"AB","offsetIntoBinaryTextSegment":99}]}]}]}"#
        XCTAssertEqual(metricTrace(1, 1, 5, Data(tree.utf8)),
                       "Crash: exception 1, code 1, signal 5\n  at libswiftCore.dylib+7\n  at Longcut+99\nLongcut build AB\n")
        XCTAssertEqual(metricTrace(nil, nil, nil, Data()), "Crash: exception 0, code 0, signal 0\n")
    }
}
