// Download, check, install and import of regions, the twin of data/Regions.kt; the format is docs/CATALOG.md.
// Foundation only: the background session, SHA-256 and inflate are handed in (Data/Transfer.swift).
import Foundation
import Observation

/// Nil for 404, throws when nothing came.
typealias CatalogFetch = @Sendable (URL) async throws -> Data?
typealias FileHash = @Sendable (URL) throws -> String
typealias FreeSpace = @Sendable (URL) -> Int64

/// One file of a region to be brought to `target`; what is already there is kept.
struct Want: Sendable {
    let id: String
    let url: URL
    let target: URL
    let size: Int64
    /// An update that must not cost anything.
    var unmetered = false
    var key: String { "\(id)/\(target.lastPathComponent)" }
}

/// How files are fetched. The background session goes on without the app.
protocol RegionTransport: AnyObject, Sendable {
    /// `arrived` hears of files that came while nobody waited for them.
    func listen(_ arrived: @escaping @Sendable (String) -> Void)
    /// Regions with transfers that outlived the app.
    func pending() async -> Set<String>
    /// Everything up front, so that it goes on without the app.
    func queue(_ wants: [Want]) async
    /// Returns when `target` is complete; `at` hears how many bytes of it are there.
    func fetch(_ want: Want, at: @escaping @Sendable (Int64) -> Void) async throws
    /// Stops the transfers of a region and keeps what resumes them.
    func cancel(_ id: String) async
}

private let SPARE: Int64 = 64 << 20
private let INFO = "region.json"
private let MAX_INFO: Int64 = 64 * 1024
/// Marks a partial download that the automatic update started.
private let AUTO = ".auto"
private let installing = NSLock()

func fileLength(_ url: URL) -> Int64 {
    ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.int64Value ?? 0
}

private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }
private func remove(_ url: URL) { try? FileManager.default.removeItem(at: url) }
private func child(_ url: URL, _ name: String) -> URL { url.appendingPathComponent(name) }
private func list(_ url: URL) -> [String] { (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? [] }
func partDir(_ root: URL, _ id: String) -> URL { child(root, ".\(id).part") }

/// Something unfinished is never called `graph.bin`, else the core loads half a folder as a region.
private func partName(_ n: String) -> String { n == "graph.bin" ? "graph.bin.tmp" : n }

@Sendable func systemFree(_ root: URL) -> Int64 {
    let free = (try? FileManager.default.attributesOfFileSystem(forPath: root.path))?[.systemFreeSize] as? NSNumber
    return free?.int64Value ?? Int64.max
}

/// Puts a finished transfer (`tmp`, answered with `status`) in place: whole, or appended for a range.
/// Too short is kept for the next try; anything that cannot be right is removed.
func acceptDownload(_ tmp: URL, status: Int, range: String?, target: URL, size: Int64) throws {
    let fm = FileManager.default
    let have = fileLength(target)
    let n = fileLength(tmp)
    func corrupt() -> LoadError {
        remove(target)
        return .corrupt
    }
    switch status {
    // A transfer resumed by the system answers 206 but holds the whole file.
    case 200,
         206 where n == size:
        if n > size { throw corrupt() }
        remove(target)
        try fm.moveItem(at: tmp, to: target)
    case 206:
        guard range?.hasPrefix("bytes \(have)-") == true, have + n <= size else { throw corrupt() }
        let out = try FileHandle(forWritingTo: target)
        defer { try? out.close() }
        try out.seekToEnd()
        let input = try FileHandle(forReadingFrom: tmp)
        defer { try? input.close() }
        while let d = try input.read(upToCount: 1 << 20), !d.isEmpty { try out.write(contentsOf: d) }
    case 416: throw corrupt()
    default: throw LoadError.net
    }
    if fileLength(target) < size { throw LoadError.net }
}

/// What the release offers; empty while nothing is published yet.
func regionCatalog(_ url: URL, _ fetch: CatalogFetch) async throws -> [RegionInfo] {
    let data: Data?
    do { data = try await fetch(url) } catch { throw LoadError.net }
    guard let data else { return [] }
    return try Catalog.parse(data)
}

/// Id `LONGCUT` and the version in the eighth byte.
private func checkGraph(_ f: URL) throws {
    let h = try FileHandle(forReadingFrom: f)
    defer { try? h.close() }
    let head = [UInt8](try h.read(upToCount: 8) ?? Data())
    guard head.count == 8, head.starts(with: Array("LONGCUT".utf8)) else { throw LoadError.corrupt }
    if Int(head[7]) > Catalog.graphFormat { throw LoadError.newer }
    if Int(head[7]) != Catalog.graphFormat { throw LoadError.corrupt }
}

/// Replaces the region only when the new one is checked in full.
private func install(_ root: URL, _ id: String, _ part: URL) throws {
    installing.lock()
    defer { installing.unlock() }
    let fm = FileManager.default
    let tmp = child(part, partName("graph.bin"))
    try checkGraph(tmp)
    for name in list(part) where name == AUTO || name.hasSuffix(".resume") { remove(child(part, name)) }
    let target = child(root, id)
    let old = child(root, ".\(id).old")
    remove(old)
    try fm.moveItem(at: tmp, to: child(part, "graph.bin"))
    if exists(target) { try fm.moveItem(at: target, to: old) }
    do {
        try fm.moveItem(at: part, to: target)
    } catch {
        try? fm.moveItem(at: old, to: target)
        throw error
    }
    remove(old)
}

func removeRegion(_ root: URL, _ id: String) {
    installing.lock()
    defer { installing.unlock() }
    guard Catalog.validId(id) else { return }
    let old = child(root, ".\(id).old")
    remove(old)
    // Hidden before the files go, so that a half deleted region is never loaded.
    if (try? FileManager.default.moveItem(at: child(root, id), to: old)) != nil { remove(old) }
}

/// Downloads into `.<id>.part/`, goes on there, checks and installs. The files lie beside the catalogue.
/// `held` stops an automatic update right before the swap.
func downloadRegion(
    _ url: URL, _ id: String, _ root: URL, fetch: CatalogFetch, transport: RegionTransport, hash: @escaping FileHash,
    free: FreeSpace = systemFree, unmetered: Bool = false, held: @MainActor @Sendable () -> Bool = { false },
    progress: @escaping @Sendable (_ done: Int64, _ total: Int64) -> Void = { _, _ in }
) async throws {
    guard Catalog.validId(id) else { throw LoadError.corrupt }
    let part = partDir(root, id)
    let stored: RegionInfo? = (try? Data(contentsOf: child(part, INFO))).flatMap { try? Catalog.parseInfo($0) }
    let info: RegionInfo
    do {
        guard let offer = try await regionCatalog(url, fetch).first(where: { $0.id == id }) else { throw LoadError.gone }
        info = offer
    } catch LoadError.net {
        // Everything already arrived while the app was away: that installs without the net.
        guard let stored, stored.files.allSatisfy({ fileLength(child(part, partName($0.name))) == $0.size }) else { throw LoadError.net }
        info = stored
    }
    if info.tooNew { throw LoadError.newer }
    try Task.checkCancellation()
    do {
        // A new state in the release: leftovers of the old one do not fit it.
        if exists(child(part, INFO)) && stored != info {
            await transport.cancel(id)
            remove(part)
        }
        let fm = FileManager.default
        try fm.createDirectory(at: part, withIntermediateDirectories: true)
        try JSONEncoder().encode(info).write(to: child(part, INFO), options: .atomic)
        let marker = child(part, AUTO)
        if unmetered {
            try Data().write(to: marker)
        } else if exists(marker) {
            // What would resume the automatic update still refuses mobile data.
            await transport.cancel(id)
            for name in list(part) where name == AUTO || name.hasSuffix(".resume") { remove(child(part, name)) }
        }
        let missing = info.files.reduce(Int64(0)) { $0 + $1.size - min(fileLength(child(part, partName($1.name))), $1.size) }
        if free(root) < missing + SPARE { throw LoadError.space }
        let base = url.deletingLastPathComponent()
        let wants: [Want] = info.files.map { f in
            let target = child(part, partName(f.name))
            if fileLength(target) > f.size { remove(target) }
            return Want(id: id, url: child(base, "\(id)-\(f.name)"), target: target, size: f.size, unmetered: unmetered)
        }
        await transport.queue(wants.filter { !exists($0.target) || fileLength($0.target) != $0.size })
        var done: Int64 = 0
        let total = info.size
        for want in wants {
            try Task.checkCancellation()
            if !exists(want.target) || fileLength(want.target) != want.size {
                let before = done
                try await transport.fetch(want) { n in progress(before + n, total) }
            }
            done += want.size
            progress(done, total)
        }
        for f in info.files {
            try Task.checkCancellation()
            let file = child(part, partName(f.name))
            if try hash(file) != f.sha256 {
                remove(file)
                throw LoadError.corrupt
            }
        }
        if await held() { throw LoadError.net }
        try Task.checkCancellation()
        try install(root, id, part)
    } catch let error as LoadError {
        throw error
    } catch is CancellationError {
        throw CancellationError()
    } catch {
        throw free(root) < SPARE ? LoadError.space : LoadError.net
    }
}

/// Reads a `.longcut` file (ZIP with the files of a region) and returns the region id.
@discardableResult
func importRegion(_ file: URL, _ root: URL, inflate: Inflate, hash: FileHash, free: @escaping FreeSpace = systemFree) throws -> String {
    let fm = FileManager.default
    let dir = child(root, ".import~")
    remove(dir)
    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { remove(dir) }
    do {
        let zip = try FileHandle(forReadingFrom: file)
        defer { try? zip.close() }
        var total: Int64 = 0
        var unknown = false
        for e in try zipEntries(zip) {
            if e.name != INFO && !Catalog.validName(e.name) {
                unknown = true
                continue
            }
            let target = child(dir, partName(e.name))
            if exists(target) { throw LoadError.corrupt }
            try Data().write(to: target)
            let out = try FileHandle(forWritingTo: target)
            defer { try? out.close() }
            var size: Int64 = 0
            try zipRead(zip, e, inflate) { d in
                size += Int64(d.count)
                total += Int64(d.count)
                if total > Catalog.maxRegion || (e.name == INFO && size > MAX_INFO) { throw LoadError.corrupt }
                if free(root) < SPARE { throw LoadError.space }
                try out.write(contentsOf: d)
            }
        }
        guard let bytes = try? Data(contentsOf: child(dir, INFO)),
              let raw = try? JSONDecoder().decode(RegionInfo.self, from: bytes) else { throw LoadError.corrupt }
        if raw.tooNew { throw LoadError.newer }
        if unknown || !exists(child(dir, partName("graph.bin"))) { throw LoadError.corrupt }
        let info = try Catalog.parseInfo(bytes)
        for f in info.files {
            let part = child(dir, partName(f.name))
            guard exists(part), fileLength(part) == f.size else { throw LoadError.corrupt }
            if !f.sha256.isEmpty, try hash(part) != f.sha256 { throw LoadError.corrupt }
        }
        try install(root, info.id, dir)
        return info.id
    } catch let error as LoadError {
        throw error
    } catch {
        throw free(root) < SPARE ? LoadError.space : LoadError.corrupt
    }
}

struct Load: Equatable {
    var name: String
    var done: Int64
    var total: Int64
    var running: Bool
    var error: LoadError? = nil
}

/// Tidies up after the end of a process and reports the downloads that were begun.
func recoverRegions(_ root: URL) -> [String: Load] {
    let fm = FileManager.default
    var partial: [String: Load] = [:]
    for name in list(root) {
        let d = child(root, name)
        if name == ".import~" {
            remove(d)
        } else if name.hasPrefix("."), name.hasSuffix(".old") {
            let target = child(root, String(name.dropFirst().dropLast(4)))
            if exists(target) || (try? fm.moveItem(at: d, to: target)) == nil { remove(d) }
        } else if name.hasPrefix("."), name.hasSuffix(".part") {
            try? fm.moveItem(at: child(d, "graph.bin"), to: child(d, partName("graph.bin")))
            guard let i = (try? Data(contentsOf: child(d, INFO))).flatMap({ try? Catalog.parseInfo($0) }) else { continue }
            let done = i.files.reduce(Int64(0)) { $0 + min(fileLength(child(d, partName($1.name))), $1.size) }
            partial[i.id] = Load(name: i.label(), done: done, total: i.size, running: false)
        }
    }
    return partial
}

/// State of the list in the net; `idle` until someone asks for it.
enum CatalogState { case idle, loading, ok, offline, broken, newer }

/// Lives with the app, so that a download outlives leaving the page: RegionLoader of the Android app.
@MainActor @Observable
final class RegionStore {
    nonisolated static let root: URL = {
        var url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("regions", isDirectory: true)
        #if DEBUG
        if ProcessInfo.processInfo.environment["LONGCUT_RESET"] != nil { try? FileManager.default.removeItem(at: url) }
        #endif
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        #if canImport(Darwin)
        // Regions can be downloaded again: they do not belong in an iCloud backup.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
        #endif
        return url
    }()

    private(set) var installed: [Installed] = []
    /// Region id → bytes on the phone.
    private(set) var sizes: [String: Int64] = [:]
    private(set) var offers: [RegionInfo] = []
    private(set) var catalog = CatalogState.idle
    private(set) var loads: [String: Load] = [:]
    private(set) var importing = false
    private(set) var importError: LoadError?
    @ObservationIgnored private var jobs: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var stopping: [String: Task<Void, Never>] = [:]
    /// The core then loads the regions again.
    @ObservationIgnored var onChange: () -> Void = {}
    /// "Not now" for automatic updates: switched off, mobile data or guidance.
    @ObservationIgnored var hold: @MainActor () -> Bool = { false }

    @ObservationIgnored private let dir: URL
    @ObservationIgnored private let url: URL
    @ObservationIgnored private let fetch: CatalogFetch
    @ObservationIgnored private let transport: RegionTransport
    @ObservationIgnored private let hash: FileHash
    @ObservationIgnored private let inflate: Inflate
    @ObservationIgnored private let free: FreeSpace

    init(dir: URL, url: URL, fetch: @escaping CatalogFetch, transport: RegionTransport, hash: @escaping FileHash,
         inflate: @escaping Inflate, free: @escaping FreeSpace = systemFree) {
        self.dir = dir
        self.url = url
        self.fetch = fetch
        self.transport = transport
        self.hash = hash
        self.inflate = inflate
        self.free = free
        loads = recoverRegions(dir)
        scan()
        transport.listen { [weak self] id in
            Task { @MainActor in self?.arrived(id) }
        }
        Task { [weak self] in
            for id in await transport.pending() { self?.arrived(id) }
        }
    }

    private func scan() {
        var found: [Installed] = []
        var bytes: [String: Int64] = [:]
        for id in list(dir).sorted() where !id.hasPrefix(".") {
            let folder = child(dir, id)
            guard let data = try? Data(contentsOf: child(folder, INFO)), let info = try? Catalog.parseInfo(data) else { continue }
            let names = list(folder).sorted(by: >)
            func pmtiles(_ prefix: String) -> URL? {
                names.first { $0.hasPrefix(prefix) && $0.hasSuffix(".pmtiles") }.map { child(folder, $0) }
            }
            found.append(Installed(info: info, files: pmtiles("map-").map { MapFiles(id: id, map: $0, relief: pmtiles("relief-")) }))
            bytes[id] = names.reduce(Int64(0)) { $0 + fileLength(child(folder, $1)) }
        }
        installed = found
        sizes = bytes
    }

    /// Whether `offer` holds other files than the installed region.
    func outdated(_ offer: RegionInfo) -> Bool {
        guard let have = installed.first(where: { $0.info.id == offer.id }) else { return false }
        return Set(have.info.files) != Set(offer.files)
    }

    private func changed() {
        scan()
        onChange()
    }

    /// Only on a tap or a visit of the page: asks the release.
    func refresh() {
        guard catalog != .loading else { return }
        catalog = .loading
        Task {
            do {
                offers = try await regionCatalog(url, fetch)
                catalog = .ok
            } catch LoadError.net {
                catalog = .offline
            } catch LoadError.newer {
                catalog = .newer
            } catch {
                catalog = .broken
            }
        }
    }

    /// Brings the installed regions up to date, at most once a day; `stamp` remembers when.
    /// A download that broke off goes on at the next call.
    @discardableResult
    func autoUpdate(stamp: URL) -> Task<Void, Never>? {
        let last = (try? FileManager.default.attributesOfItem(atPath: stamp.path))?[.modificationDate] as? Date
        let age = last.map { Date().timeIntervalSince($0) } ?? -1
        if (age >= 0 && age < 24 * 3600) || catalog == .loading || hold() { return nil }
        return Task {
            scan()
            if installed.isEmpty { return }
            guard let found = try? await regionCatalog(url, fetch) else { return }
            offers = found
            catalog = .ok
            let due = found.filter { offer in
                installed.contains { $0.id == offer.id && offer.newerThan($0.info.osmDate, outdated) }
            }
            var started: [String] = []
            for offer in due {
                start(offer.id, auto: true)
                started.append(offer.id)
            }
            for id in started { await jobs[id]?.value }
            // A damaged file would be loaded again at every start: that waits a day, like everything that worked.
            if !started.contains(where: { id in loads[id].map { $0.error == nil || $0.error == .net } == true }) {
                try? Data().write(to: stamp, options: .atomic)
            }
        }
    }

    /// A transfer that outlived the app has something: take the download up again.
    private func arrived(_ id: String) {
        guard loads[id]?.running != true else { return }
        start(id, auto: exists(child(partDir(dir, id), AUTO)))
    }

    func start(_ id: String, auto: Bool = false) {
        guard Catalog.validId(id), loads[id]?.running != true else { return }
        let offer = offers.first { $0.id == id }
        let before = loads[id]
        loads[id] = Load(name: offer?.label() ?? before?.name ?? id, done: before?.done ?? 0,
                         total: before?.total ?? offer?.size ?? 0, running: true)
        let previous = jobs[id]
        let stopped = stopping[id]
        let held: @MainActor @Sendable () -> Bool = { [weak self] in auto && (self?.hold() ?? true) }
        jobs[id] = Task {
            // The old run must not write into the same files any more.
            await previous?.value
            await stopped?.value
            if Task.isCancelled { return }
            do {
                try await downloadRegion(url, id, dir, fetch: fetch, transport: transport, hash: hash, free: free,
                                         unmetered: auto, held: held) { [weak self] done, total in
                    Task { @MainActor in self?.progress(id, done, total, held) }
                }
                if Task.isCancelled { return }
                loads[id] = nil
                changed()
            } catch {
                // The other files of the region stop too; what resumes them is kept.
                if !Task.isCancelled { await transport.cancel(id) }
                if !Task.isCancelled, var load = loads[id] {
                    load.running = false
                    load.error = held() ? nil : (error as? LoadError ?? .net)
                    loads[id] = load
                }
            }
        }
    }

    private func progress(_ id: String, _ done: Int64, _ total: Int64, _ held: @MainActor () -> Bool) {
        guard var load = loads[id], load.running else { return }
        if held() { return pause(id) }
        if done == total || done - load.done > total / 500 || total != load.total {
            load.done = done
            load.total = total
            loads[id] = load
        }
    }

    private func halt(_ id: String) {
        jobs[id]?.cancel()
        let transport = transport
        stopping[id] = Task { await transport.cancel(id) }
    }

    func pause(_ id: String) {
        halt(id)
        loads[id]?.running = false
    }

    func discard(_ id: String) { clear(id, region: false) }
    func delete(_ id: String) { clear(id, region: true) }

    private func clear(_ id: String, region: Bool) {
        let previous = jobs[id]
        halt(id)
        let stopped = stopping[id]
        loads[id] = nil
        jobs[id] = Task {
            // Else a running update installs the region again after the delete.
            await previous?.value
            await stopped?.value
            remove(partDir(dir, id))
            if region {
                removeRegion(dir, id)
                changed()
            }
        }
    }

    /// For tests: until the last job of `id` is done.
    func wait(_ id: String) async { await jobs[id]?.value }

    /// `done` gives the file back.
    func importFile(_ file: URL, done: @escaping @MainActor () -> Void = {}) {
        guard !importing else { return done() }
        importing = true
        importError = nil
        let dir = dir, inflate = inflate, hash = hash, free = free
        Task {
            do {
                _ = try await Task.detached { try importRegion(file, dir, inflate: inflate, hash: hash, free: free) }.value
                changed()
            } catch {
                importError = error as? LoadError ?? .corrupt
            }
            importing = false
            done()
        }
    }
}
