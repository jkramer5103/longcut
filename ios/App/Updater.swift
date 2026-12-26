// Looks for new versions, the twin of Updater.kt without downloading and installing.
import Foundation
import Observation

enum UpdateState: Equatable {
    case idle, checking, current
    case available(Release)
    /// GitHub could not be reached.
    case failed
}

private let daySeconds = 24.0 * 3600

@MainActor @Observable
final class Updater {
    private(set) var state = UpdateState.idle
    /// "Later": not offered again until the next start.
    var dismissed = false
    /// Counts checks: what an earlier one still finds no longer matters.
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private let dir: URL
    @ObservationIgnored private let version: String
    @ObservationIgnored private let fetch: Fetch

    init(dir: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("update", isDirectory: true), version: String = APP_VERSION,
         fetch: @escaping Fetch = latestRelease) {
        self.dir = dir
        self.version = version
        self.fetch = fetch
    }

    var release: Release? {
        if case .available(let r) = state { return r }
        return nil
    }

    /// `manual` = on a tap; else at most once a day, only with "automatic" on. Never during guidance.
    @discardableResult
    func check(manual: Bool, auto: Bool, guiding: Bool) -> Task<Void, Never>? {
        if guiding || (!manual && (!auto || state == .checking)) { return nil }
        turn += 1
        let mine = turn
        if manual {
            dismissed = false
            state = .checking
        }
        return Task { await look(manual, mine) }
    }

    private func look(_ manual: Bool, _ mine: Int) async {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        // The last answer; its age says when GitHub was asked last.
        let cache = dir.appendingPathComponent("latest.json")
        let changed = (try? FileManager.default.attributesOfItem(atPath: cache.path))?[.modificationDate] as? Date
        var bytes = try? Data(contentsOf: cache)
        let fresh = changed.map { (0..<daySeconds).contains(Date().timeIntervalSince($0)) } ?? false
        if manual || bytes == nil || !fresh {
            do {
                bytes = try await fetch(LATEST_URL) ?? Data()
                try? bytes?.write(to: cache, options: .atomic)
            } catch {
                if manual && mine == turn { state = .failed }
                return
            }
        }
        if mine != turn { return }
        state = bytes.flatMap { parseRelease($0, version) }.map(UpdateState.available) ?? .current
    }
}
