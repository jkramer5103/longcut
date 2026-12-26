// The catalogue, download, check and install of regions. The twin of data/Regions.kt
// of the Android app; the format is docs/CATALOG.md.
import CryptoKit
import Foundation
import Observation

struct RegionFile: Codable, Sendable, Equatable {
    var name: String
    let size: Int64
    let sha256: String
}

struct RegionInfo: Codable, Sendable, Equatable {
    let id: String
    let name: [String: String]
    var osmDate: String?
    let bbox: [Double]
    let format: Int
    var files: [RegionFile]

    var size: Int64 { files.reduce(0) { $0 + $1.size } }
    var label: String {
        name[Bundle.main.preferredLocalizations.first ?? "en"] ?? name["en"] ?? name.values.first ?? id
    }

    enum CodingKeys: String, CodingKey { case id, name, osmDate = "osm_date", bbox, format, files }
}

/// Raw value = string key.
enum LoadError: String, Error {
    case net = "region_err_net", space = "region_err_space", corrupt = "region_err_corrupt"
    case newer = "region_needs_app", listNewer = "region_list_newer", listBroken = "region_list_broken"
}

enum Catalog {
    static let url = URL(string: "https://github.com/norobb/longcut/releases/download/regions/catalog.json")!
    /// The graph.bin version the bundled core reads (`format::MAGIC`).
    static let graphFormat = 2

    private struct File: Decodable { let format: Int; let regions: [RegionInfo] }

    /// Every entry is checked strictly: ids and file names become paths.
    static func parse(_ data: Data) throws -> [RegionInfo] {
        guard data.count <= 256 * 1024, let file = try? JSONDecoder().decode(File.self, from: data) else {
            throw LoadError.listBroken
        }
        guard file.format == 1 else { throw file.format > 1 ? LoadError.listNewer : .listBroken }
        guard Set(file.regions.map(\.id)).count == file.regions.count else { throw LoadError.listBroken }
        return try file.regions.map { region in
            var r = region
            guard r.id.wholeMatch(of: #/[a-z0-9_-]{1,64}/#) != nil else { throw LoadError.listBroken }
            if r.format > graphFormat {
                r.files = []
                return r
            }
            r.files = try r.files.map { f in
                guard f.name.hasPrefix("\(r.id)-") else { throw LoadError.listBroken }
                var f = f
                f.name.removeFirst(r.id.count + 1)
                guard f.name.wholeMatch(of: #/graph\.bin|search\.bin|NOTICE|(map|relief)-[0-9-]{1,20}\.pmtiles/#) != nil,
                      f.sha256.wholeMatch(of: #/[0-9a-f]{64}/#) != nil, (0...(4 << 30)).contains(f.size)
                else { throw LoadError.listBroken }
                return f
            }
            let names = Set(r.files.map(\.name))
            guard r.bbox.count == 4, names.count == r.files.count, names.isSuperset(of: ["graph.bin", "search.bin"])
            else { throw LoadError.listBroken }
            return r
        }
    }
}

struct MapFiles: Equatable {
    let id: String
    let map: URL
    var relief: URL?
}

struct Installed: Identifiable, Equatable {
    let info: RegionInfo
    let files: MapFiles?
    var id: String { info.id }
}

@MainActor @Observable
final class RegionStore {
    static let root: URL = {
        var url = URL.applicationSupportDirectory.appending(path: "regions", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        // Regions can be downloaded again: they do not belong in an iCloud backup.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
        return url
    }()

    private(set) var installed: [Installed] = []
    private(set) var offers: [RegionInfo]?
    private(set) var asking = false
    /// Region id → bytes loaded.
    private(set) var progress: [String: Int64] = [:]
    private(set) var failed: [String: LoadError] = [:]
    private(set) var listError: LoadError?
    private var tasks: [String: Task<Void, Never>] = [:]
    /// The core then loads the regions again.
    var onChange: () -> Void = {}

    let catalogURL: URL = {
        #if DEBUG
        // The UI test serves the region of web/data as a catalogue on disk.
        if let s = ProcessInfo.processInfo.environment["LONGCUT_CATALOG"], let u = URL(string: s) { return u }
        #endif
        return Catalog.url
    }()

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.environment["LONGCUT_RESET"] != nil { try? FileManager.default.removeItem(at: Self.root) }
        try? FileManager.default.createDirectory(at: Self.root, withIntermediateDirectories: true)
        #endif
        // Leftovers of a killed run.
        for name in (try? FileManager.default.contentsOfDirectory(atPath: Self.root.path)) ?? [] where name.hasPrefix(".") {
            try? FileManager.default.removeItem(at: Self.root.appending(path: name))
        }
        scan()
    }

    private func scan() {
        let fm = FileManager.default
        installed = ((try? fm.contentsOfDirectory(atPath: Self.root.path)) ?? []).sorted().compactMap { id in
            let dir = Self.root.appending(path: id, directoryHint: .isDirectory)
            guard !id.hasPrefix("."), let data = try? Data(contentsOf: dir.appending(path: "region.json")),
                  let info = try? JSONDecoder().decode(RegionInfo.self, from: data) else { return nil }
            let names = ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).sorted(by: >)
            func pmtiles(_ prefix: String) -> URL? {
                names.first { $0.hasPrefix(prefix) && $0.hasSuffix(".pmtiles") }.map { dir.appending(path: $0) }
            }
            return Installed(info: info, files: pmtiles("map-").map { MapFiles(id: id, map: $0, relief: pmtiles("relief-")) })
        }
    }

    /// Only on a tap: nothing goes online before.
    func refresh() {
        guard !asking else { return }
        asking = true
        listError = nil
        Task {
            defer { asking = false }
            do {
                let (data, response) = try await URLSession.shared.data(from: catalogURL)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 200
                if status == 404 { offers = []; return }
                guard status == 200 else { throw LoadError.net }
                offers = try Catalog.parse(data)
            } catch {
                listError = error as? LoadError ?? .net
            }
        }
    }

    func download(_ info: RegionInfo) {
        guard tasks[info.id] == nil, info.format <= Catalog.graphFormat else { return }
        failed[info.id] = nil
        progress[info.id] = 0
        tasks[info.id] = Task {
            do {
                try await install(info)
                scan()
                onChange()
            } catch {
                if !Task.isCancelled { failed[info.id] = error as? LoadError ?? .net }
            }
            progress[info.id] = nil
            tasks[info.id] = nil
        }
    }

    func stop(_ id: String) { tasks[id]?.cancel() }

    /// Downloads into `.<id>.part/`, checks size and SHA-256 and only then replaces the region.
    private func install(_ info: RegionInfo) async throws {
        let fm = FileManager.default
        let part = Self.root.appending(path: ".\(info.id).part", directoryHint: .isDirectory)
        try? fm.removeItem(at: part)
        try fm.createDirectory(at: part, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: part) }
        let free = try? Self.root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage
        // 0 means the system does not say.
        if let free, free > 0, free < info.size + (64 << 20) { throw LoadError.space }
        let base = catalogURL.deletingLastPathComponent()
        var done: Int64 = 0
        for f in info.files {
            // Never named graph.bin before the check, else the core would load half a region.
            let target = part.appending(path: f.name == "graph.bin" ? "graph.bin.tmp" : f.name)
            let before = done
            try await Self.fetch(base.appending(path: "\(info.id)-\(f.name)"), to: target) { [weak self] n in
                Task { @MainActor in
                    if self?.tasks[info.id] != nil { self?.progress[info.id] = before + n }
                }
            }
            try Task.checkCancellation()
            try await Task.detached { try Self.check(target, f) }.value
            done += f.size
            progress[info.id] = done
        }
        let graph = part.appending(path: "graph.bin.tmp")
        let head = [UInt8](try FileHandle(forReadingFrom: graph).read(upToCount: 8) ?? Data())
        guard head.count == 8, head.starts(with: Array("LONGCUT".utf8)) else { throw LoadError.corrupt }
        guard head[7] == Catalog.graphFormat else { throw head[7] > Catalog.graphFormat ? LoadError.newer : .corrupt }
        try fm.moveItem(at: graph, to: part.appending(path: "graph.bin"))
        try JSONEncoder().encode(info).write(to: part.appending(path: "region.json"))
        let target = Self.root.appending(path: info.id, directoryHint: .isDirectory)
        if fm.fileExists(atPath: target.path) {
            _ = try fm.replaceItemAt(target, withItemAt: part)
        } else {
            try fm.moveItem(at: part, to: target)
        }
    }

    private nonisolated static func check(_ url: URL, _ f: RegionFile) throws {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = SHA256()
        var size: Int64 = 0
        while let block = try handle.read(upToCount: 1 << 20), !block.isEmpty {
            hash.update(data: block)
            size += Int64(block.count)
        }
        guard size == f.size, hash.finalize().map({ String(format: "%02x", $0) }).joined() == f.sha256 else {
            throw LoadError.corrupt
        }
    }

    // shortcut: no resume and no background session; a broken download starts over and stops with the app.
    private nonisolated static func fetch(_ url: URL, to target: URL, at: @escaping @Sendable (Int64) -> Void) async throws {
        let box = TaskBox()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
                let task = URLSession.shared.downloadTask(with: url) { tmp, response, error in
                    box.observer?.invalidate()
                    let status = (response as? HTTPURLResponse)?.statusCode ?? 200
                    guard let tmp, error == nil, status == 200 else { return done.resume(throwing: LoadError.net) }
                    // The temporary file is gone when this handler returns.
                    done.resume(with: Result { try FileManager.default.moveItem(at: tmp, to: target) })
                }
                box.observer = task.observe(\.countOfBytesReceived) { task, _ in at(task.countOfBytesReceived) }
                box.task = task
                task.resume()
                if Task.isCancelled { task.cancel() }
            }
        } onCancel: {
            box.task?.cancel()
        }
    }

    private final class TaskBox: @unchecked Sendable {
        var task: URLSessionTask?
        var observer: NSKeyValueObservation?
    }

    func delete(_ id: String) {
        let old = Self.root.appending(path: ".\(id).old")
        try? FileManager.default.moveItem(at: Self.root.appending(path: id), to: old)
        // Gone before the core looks again: it would load the hidden folder too. Mapped files survive removal.
        try? FileManager.default.removeItem(at: old)
        scan()
        onChange()
    }
}
