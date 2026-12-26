// The twin of data/Report.kt: what a report says, where it goes, and the last crash kept on the phone.
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The issue forms in `.github/ISSUE_TEMPLATE`; their field ids are the query parameters.
enum ReportKind: String, CaseIterable, Sendable {
    case bug, route, idea
    var template: String { "\(rawValue).yml" }
}

private let NEW_ISSUE = "https://github.com/norobb/longcut/issues/new"
/// GitHub turns longer addresses away.
let MAX_URL = 7000

/// What is added to a report: nothing about where one is, only what helps to reproduce it.
func reportDetails(_ version: String, _ model: String, _ system: String, _ language: String, _ regions: [String], _ route: String?) -> String {
    let names = regions.joined(separator: ", ")
    var lines = ["Longcut \(version)", model, "iOS \(system)", "Language: \(language)", "Regions: \(names.isEmpty ? "none" : names)"]
    if let route { lines.append("Route: \(route)") }
    return lines.joined(separator: "\n")
}

private func encoded(_ s: String) -> String { enc(s).replacingOccurrences(of: "+", with: "%20") }

private func shorter(_ s: String, _ n: Int) -> String { String(String.UnicodeScalarView(s.unicodeScalars.dropLast(n))) }

/// The new-issue page with the form filled in. `idea.yml` only has `what`, only `bug.yml` has `log`.
func issueUrl(_ kind: ReportKind, _ what: String, _ details: String, _ log: String) -> String {
    var text = what
    var trace = kind == .bug ? log : ""
    while true {
        var url = "\(NEW_ISSUE)?template=\(kind.template)&what=\(encoded(text))"
        if kind != .idea { url += "&details=\(encoded(details))" }
        if !trace.isEmpty { url += "&log=\(encoded(trace))" }
        if url.utf8.count <= MAX_URL || text.isEmpty && trace.isEmpty { return url }
        // A scalar takes at most 12 in the address: never cuts more than needed. The log goes first.
        let cut = max(1, (url.utf8.count - MAX_URL) / 12)
        if !trace.isEmpty { trace = shorter(trace, cut) } else { text = shorter(text, cut) }
    }
}

/// The public ntfy topic that `.github/workflows/reports.yml` turns into issues: for people without a GitHub account.
let REPORTS = "https://ntfy.sh/longcut-app-reports"
/// ntfy makes an attachment of anything over 4,096 bytes, and the workflow never reads those.
let MAX_REPORT = 3900

/// The report as plain text, at most `MAX_REPORT` bytes: the log is cut first, then the text.
func reportBody(_ kind: ReportKind, _ what: String, _ details: String, _ log: String) -> String {
    var text = what.trimmingCharacters(in: .whitespacesAndNewlines)
    var trace = kind == .bug ? log.trimmingCharacters(in: .whitespacesAndNewlines) : ""
    while true {
        let body = [text, kind == .idea ? "" : details, trace]
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.joined(separator: "\n\n")
        let over = body.utf8.count - MAX_REPORT
        if over <= 0 || text.isEmpty && trace.isEmpty { return body }
        // A scalar takes at most 4 bytes: never cuts more than needed.
        let cut = max(1, over / 4)
        if !trace.isEmpty { trace = shorter(trace, cut) } else { text = shorter(text, cut) }
    }
}

/// False if it did not arrive. Only the text goes out, with the name of the app.
func postReport(_ kind: ReportKind, _ body: String, url: String = REPORTS, send: Send = send) async -> Bool {
    guard let address = URL(string: url) else { return false }
    var request = URLRequest(url: address)
    request.httpMethod = "POST"
    request.httpBody = Data(body.utf8)
    request.setValue(kind.rawValue, forHTTPHeaderField: "Title")
    request.setValue("text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type")
    request.setValue(AGENT, forHTTPHeaderField: "User-Agent")
    request.setValue("*", forHTTPHeaderField: "Accept-Language")
    return (try? await send(request)) == 200
}

// MARK: Crashes

/// Exception name and frames only: the reason of an exception can hold coordinates or what was searched for.
/// `symbols` are the lines of `callStackSymbols`: index, binary, address, symbol.
func crashTrace(_ name: String, _ symbols: [String]) -> String {
    let frames = symbols.prefix(16).map { line -> String in
        let parts = line.split(separator: " ", omittingEmptySubsequences: true)
        return parts.count > 3 ? "  at \(parts[1]) \(parts.dropFirst(3).joined(separator: " "))" : "  at \(line)"
    }
    return ([name] + frames).joined(separator: "\n") + "\n"
}

/// The same from a MetricKit call stack tree: the thread that crashed, as binary and offset.
func metricTrace(_ type: Int?, _ code: Int?, _ signal: Int?, _ tree: Data) -> String {
    let top = (try? JSONSerialization.jsonObject(with: tree)) as? [String: Any]
    let stacks = top?["callStacks"] as? [[String: Any]] ?? []
    let crashed = stacks.first { $0["threadAttributed"] as? Bool == true } ?? stacks.first
    var frame = (crashed?["callStackRootFrames"] as? [[String: Any]])?.first
    var lines = ["Crash: exception \(type ?? 0), code \(code ?? 0), signal \(signal ?? 0)"]
    var builds: [String] = []
    while let f = frame, lines.count <= 16 {
        let binary = f["binaryName"] as? String ?? "?"
        lines.append("  at \(binary)+\((f["offsetIntoBinaryTextSegment"] as? NSNumber)?.intValue ?? 0)")
        // Without it the offsets of our own code cannot be resolved.
        if binary == "Longcut", let id = f["binaryUUID"] as? String, !builds.contains(id) { builds.append(id) }
        frame = (f["subFrames"] as? [[String: Any]])?.first
    }
    return (lines + builds.map { "Longcut build \($0)" }).joined(separator: "\n") + "\n"
}

private func crashFile(_ dir: URL) -> URL { dir.appendingPathComponent("crash.txt") }

/// Keeps the last crash on the device; `version` is the app that crashed.
func keepCrash(_ dir: URL, _ trace: String, version: String = SHOWN_VERSION) {
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try? Data("Longcut \(version)\n\(trace)".utf8).write(to: crashFile(dir), options: .atomic)
}

func lastCrash(_ dir: URL) -> String? { try? String(contentsOf: crashFile(dir), encoding: .utf8) }
func forgetCrash(_ dir: URL) { try? FileManager.default.removeItem(at: crashFile(dir)) }
