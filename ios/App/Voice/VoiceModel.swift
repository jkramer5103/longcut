// The model of the natural voice, the twin of voice/VoiceModel.kt: Supertonic 3 (Supertone Inc., OpenRAIL-M), int8 from
// sherpa-onnx. Loaded only on a tap, after `Supertonic-NOTICE.txt` was shown.
// Foundation only: the download, SHA-256 and bzip2 are handed in (Data/Transfer.swift).
import Foundation
import Observation

/// Brings `url` to `part`, going on after what is there; `at` hears how many bytes it holds.
typealias ModelFetch = @Sendable (_ url: URL, _ part: URL, _ size: Int64, _ at: @escaping @Sendable (Int64) -> Void) async throws -> Void
/// Decompresses the file and hands over piece by piece.
typealias Bunzip = @Sendable (URL, (Data) throws -> Void) throws -> Void

enum VoiceModel {
    private static let name = "sherpa-onnx-supertonic-3-tts-int8-2026-05-11"
    static let url = URL(string: "https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/\(name).tar.bz2")!
    static let sha256 = "82fa96f91c4ef8abaae3a14a3f4153facf88bed821d1f7331cec2700f432c427"

    static let downloadBytes: Int64 = 128_774_318
    static let installedBytes: Int64 = 145_295_768

    static let files: Set<String> = [
        "duration_predictor.int8.onnx", "text_encoder.int8.onnx", "vector_estimator.int8.onnx", "vocoder.int8.onnx",
        "tts.json", "unicode_indexer.bin", "voice.bin",
    ]

    static var root: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0] }

    static func dir(_ root: URL) -> URL { root.appendingPathComponent("voice/supertonic3", isDirectory: true) }

    static func installed(_ root: URL) -> Bool {
        files.allSatisfy { FileManager.default.fileExists(atPath: dir(root).appendingPathComponent($0).path) }
    }

    static func delete(_ root: URL) {
        try? FileManager.default.removeItem(at: root.appendingPathComponent("voice"))
    }

    /// After a break the next call goes on. Throws `LoadError` or `CancellationError`.
    static func download(
        _ root: URL, url: URL = url, size: Int64 = downloadBytes, sha: String = sha256, free: FreeSpace, fetch: ModelFetch,
        hash: FileHash, bunzip: Bunzip, progress: @escaping @Sendable (Int64) -> Void = { _ in }
    ) async throws {
        let fm = FileManager.default
        let target = dir(root)
        var base = target.deletingLastPathComponent()
        let part = base.appendingPathComponent("model.part")
        let tmp = base.appendingPathComponent("model.tmp", isDirectory: true)
        defer { try? fm.removeItem(at: tmp) }
        do {
            try fm.createDirectory(at: base, withIntermediateDirectories: true)
            #if canImport(Darwin)
            // It can be downloaded again: it does not belong in an iCloud backup.
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? base.setResourceValues(values)
            #endif
            if free(root) < size - fileLength(part) + installedBytes { throw LoadError.space }
            try await fetch(url, part, size, progress)
            if try hash(part) != sha {
                try? fm.removeItem(at: part)
                throw LoadError.corrupt
            }
            try? fm.removeItem(at: tmp)
            try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
            try unpack(part, into: tmp, bunzip: bunzip)
            if !files.allSatisfy({ fm.fileExists(atPath: tmp.appendingPathComponent($0).path) }) { throw LoadError.corrupt }
            try? fm.removeItem(at: target)
            try fm.moveItem(at: tmp, to: target)
            try? fm.removeItem(at: part)
        } catch let error as LoadError {
            throw error
        } catch {
            if error is CancellationError || Task.isCancelled { throw CancellationError() }
            throw free(root) < installedBytes ? LoadError.space : LoadError.net
        }
    }

    /// Only the known names, no paths from the archive.
    private static func unpack(_ archive: URL, into: URL, bunzip: Bunzip) throws {
        let tar = TarPick(into: into, names: files)
        try bunzip(archive) { piece in
            try Task.checkCancellation()
            try tar.feed(piece)
        }
        try tar.finish()
    }
}

/// Where a part goes on, from the answer to `Range: bytes=have-`: the offset to write at. Throws `corrupt` when the part
/// is of no use any more.
func partStart(status: Int, range: String?, have: Int64) throws -> Int64 {
    switch status {
    case 200: return 0
    case 206:
        if range?.hasPrefix("bytes \(have)-") != true { throw LoadError.corrupt }
        return have
    case 416: throw LoadError.corrupt
    default: throw LoadError.net
    }
}

/// Reads a tar stream and writes the regular files of the given names, whatever folder the archive says.
final class TarPick {
    private let into: URL
    private let names: Set<String>
    private var header: [UInt8] = []
    /// Bytes of the current entry and of its padding that are still to come.
    private var left = 0
    private var padding = 0
    private var out: FileHandle?
    private var ended = false

    init(into: URL, names: Set<String>) {
        self.into = into
        self.names = names
        header.reserveCapacity(512)
    }

    func feed(_ data: Data) throws {
        var at = data.startIndex
        while at < data.endIndex && !ended {
            let here = data.endIndex - at
            if left > 0 {
                let n = min(left, here)
                try out?.write(contentsOf: data[at..<(at + n)])
                at += n
                left -= n
                if left == 0 { try close() }
            } else if padding > 0 {
                let n = min(padding, here)
                at += n
                padding -= n
            } else {
                let n = min(512 - header.count, here)
                header.append(contentsOf: data[at..<(at + n)])
                at += n
                if header.count == 512 {
                    try entry()
                    header.removeAll(keepingCapacity: true)
                }
            }
        }
    }

    /// Throws when the archive stops within a file.
    func finish() throws {
        let cut = left > 0
        try close()
        if cut { throw LoadError.corrupt }
    }

    private func close() throws {
        try out?.close()
        out = nil
    }

    private func entry() throws {
        // A block of zeros ends the archive.
        if header.allSatisfy({ $0 == 0 }) {
            ended = true
            return
        }
        let digits = String(decoding: header[124..<136], as: UTF8.self).trimmingCharacters(in: CharacterSet(charactersIn: " \0"))
        guard let size = Int(digits, radix: 8), size >= 0, size < 1 << 30 else { throw LoadError.corrupt }
        left = size
        padding = (512 - size % 512) % 512
        let path = String(decoding: header[0..<100].prefix { $0 != 0 }, as: UTF8.self)
        let name = path.split(separator: "/", omittingEmptySubsequences: false).last.map(String.init) ?? ""
        // "0" or NUL: a regular file.
        guard (header[156] == 0x30 || header[156] == 0), names.contains(name) else { return }
        let file = into.appendingPathComponent(name)
        try Data().write(to: file)
        out = try FileHandle(forWritingTo: file)
        if size == 0 { try close() }
    }
}

/// Lives with the app, so that the download goes on when the page is left.
@MainActor @Observable
final class VoiceDownload {
    private(set) var installed: Bool
    /// 0...1 while loading.
    private(set) var progress: Double?
    private(set) var error: LoadError?
    @ObservationIgnored private var job: Task<Void, Never>?
    @ObservationIgnored private let root: URL
    @ObservationIgnored private let load: @Sendable (URL, @escaping @Sendable (Int64) -> Void) async throws -> Void

    init(root: URL, load: @escaping @Sendable (URL, @escaping @Sendable (Int64) -> Void) async throws -> Void) {
        self.root = root
        self.load = load
        installed = VoiceModel.installed(root)
    }

    // shortcut: an ordinary transfer, which stops when iOS suspends the app and goes on at the next tap; a background
    // session of its own if 129 MB prove too much for one sitting.
    func start() {
        guard progress == nil else { return }
        progress = 0
        error = nil
        let root = root, load = load
        job = Task {
            do {
                try await load(root) { done in
                    Task { @MainActor [weak self] in self?.report(done) }
                }
                installed = true
            } catch is CancellationError {
            } catch {
                self.error = error as? LoadError ?? .net
            }
            progress = nil
        }
    }

    private func report(_ done: Int64) {
        let now = Double(done) / Double(VoiceModel.downloadBytes)
        // Coarse steps, the bar needs no more.
        if let old = progress, now - old >= 0.005 { progress = now }
    }

    /// What has arrived stays for the next try.
    func cancel() { job?.cancel() }

    func delete() {
        VoiceModel.delete(root)
        installed = false
        error = nil
    }

    /// For tests: until the download is done.
    func wait() async { await job?.value }
}
