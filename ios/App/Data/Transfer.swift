// What data/Regions.kt gets from Android, from Apple: a session that goes on without the app,
// SHA-256, inflate, and whether the network costs money.
import Compression
import CryptoKit
import Foundation
import Network

@Sendable func sha256(of url: URL) throws -> String {
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    var hash = SHA256()
    while let block = try handle.read(upToCount: 1 << 20), !block.isEmpty { hash.update(data: block) }
    return hash.finalize().map { String(format: "%02x", $0) }.joined()
}

@Sendable func inflateRaw(_ next: @escaping () throws -> Data?, _ sink: (Data) throws -> Void) throws {
    // `.zlib` here means deflate without the zlib header, as ZIP has it.
    let filter = try InputFilter<Data>(.decompress, using: .zlib) { (_: Int) -> Data? in try next() }
    while let block = try filter.readData(ofLength: 1 << 16) { try sink(block) }
}

/// Room for something important, which counts what the system would clear; 0 = it does not say.
@Sendable func importantSpace(_ root: URL) -> Int64 {
    let free = (try? root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
        .volumeAvailableCapacityForImportantUsage
    if let free, free > 0 { return free }
    return systemFree(root)
}

extension RegionStore {
    static func live() -> RegionStore {
        var url = Catalog.url
        var transport: RegionTransport? = nil
        var fetch: CatalogFetch = { try await get($0.absoluteString, max: Catalog.maxCatalog + 1) }
        #if DEBUG
        // The UI test serves the region of web/data as a catalogue on disk, which a background session refuses.
        if let s = ProcessInfo.processInfo.environment["LONGCUT_CATALOG"], let u = URL(string: s) {
            url = u
            if u.isFileURL {
                transport = FileTransport()
                fetch = { try Data(contentsOf: $0) }
            }
        }
        #endif
        return RegionStore(dir: root, url: url, fetch: fetch, transport: transport ?? BackgroundTransport(root: root),
                           hash: sha256, inflate: inflateRaw, free: importantSpace)
    }
}

#if DEBUG
final class FileTransport: RegionTransport {
    func listen(_ arrived: @escaping @Sendable (String) -> Void) {}
    func pending() async -> Set<String> { [] }
    func queue(_ wants: [Want]) async {}
    func cancel(_ id: String) async {}

    func fetch(_ want: Want, at: @escaping @Sendable (Int64) -> Void) async throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let status = (try? FileManager.default.copyItem(at: want.url, to: tmp)) != nil ? 200 : 404
        try acceptDownload(tmp, status: status, range: nil, target: want.target, size: want.size)
        at(want.size)
    }
}
#endif

/// Downloads that go on while the app is suspended or gone. A task carries `id|file|size`, which is
/// all it takes to put its result in place after a relaunch. https only: App Transport Security
/// refuses a redirect to anything else.
final class BackgroundTransport: NSObject, RegionTransport, URLSessionDownloadDelegate, @unchecked Sendable {
    static let identifier = "io.github.norobb.longcut.regions"
    /// Handed over by the app delegate when iOS woke the app for this session.
    @MainActor static var woken: (() -> Void)?

    private let root: URL
    private let lock = NSLock()
    private var waiting: [String: CheckedContinuation<Void, Error>] = [:]
    private var watching: [String: @Sendable (Int64) -> Void] = [:]
    private var failed: [String: LoadError] = [:]
    private var arrived: (@Sendable (String) -> Void)?

    private lazy var session: URLSession = {
        let c = URLSessionConfiguration.background(withIdentifier: Self.identifier)
        c.sessionSendsLaunchEvents = true
        c.isDiscretionary = false
        c.httpCookieStorage = nil
        c.httpShouldSetCookies = false
        c.urlCache = nil
        return URLSession(configuration: c, delegate: self, delegateQueue: nil)
    }()

    init(root: URL) {
        self.root = root
        super.init()
    }

    func listen(_ arrived: @escaping @Sendable (String) -> Void) {
        self.arrived = arrived
        _ = session
    }

    private struct Told {
        let id: String
        let name: String
        let size: Int64
        var key: String { "\(id)/\(name)" }
    }

    private func told(_ task: URLSessionTask) -> Told? {
        let parts = (task.taskDescription ?? "").split(separator: "|").map(String.init)
        guard parts.count == 3, let size = Int64(parts[2]) else { return nil }
        return Told(id: parts[0], name: parts[1], size: size)
    }

    private func target(_ t: Told) -> URL { partDir(root, t.id).appendingPathComponent(t.name) }

    private func running() async -> [URLSessionTask] {
        await session.allTasks.filter { $0.state == .running || $0.state == .suspended }
    }

    func pending() async -> Set<String> { Set(await running().compactMap { told($0)?.id }) }

    func queue(_ wants: [Want]) async {
        let have = Set(await running().compactMap { told($0)?.key })
        for want in wants where !have.contains(want.key) {
            lock.withLock { failed[want.key] = nil }
            let resume = want.target.appendingPathExtension("resume")
            let task: URLSessionDownloadTask
            if let data = try? Data(contentsOf: resume) {
                // Used once: if it no longer works (the signed address ran out), the next try starts the file over.
                try? FileManager.default.removeItem(at: resume)
                task = session.downloadTask(withResumeData: data)
            } else {
                var request = URLRequest(url: want.url)
                request.setValue(AGENT, forHTTPHeaderField: "User-Agent")
                request.setValue("*", forHTTPHeaderField: "Accept-Language")
                request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
                let length = fileLength(want.target)
                if length > 0 { request.setValue("bytes=\(length)-", forHTTPHeaderField: "Range") }
                if want.unmetered {
                    request.allowsExpensiveNetworkAccess = false
                    request.allowsConstrainedNetworkAccess = false
                }
                task = session.downloadTask(with: request)
            }
            task.taskDescription = "\(want.id)|\(want.target.lastPathComponent)|\(want.size)"
            task.resume()
        }
    }

    func fetch(_ want: Want, at: @escaping @Sendable (Int64) -> Void) async throws {
        let key = want.key
        if let error = lock.withLock({ failed.removeValue(forKey: key) }) { throw error }
        lock.withLock { watching[key] = at }
        defer { lock.withLock { watching[key] = nil } }
        await queue([want])
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
                let now: Result<Void, Error>? = lock.withLock {
                    if Task.isCancelled { return .failure(CancellationError()) }
                    if FileManager.default.fileExists(atPath: want.target.path) && fileLength(want.target) == want.size { return .success(()) }
                    if let error = failed.removeValue(forKey: key) { return .failure(error) }
                    waiting[key] = done
                    return nil
                }
                if let now { done.resume(with: now) }
            }
        } onCancel: {
            lock.withLock { waiting.removeValue(forKey: key) }?.resume(throwing: CancellationError())
        }
    }

    private func keep(_ data: Data?, _ t: Told) {
        guard let data, FileManager.default.fileExists(atPath: partDir(root, t.id).path) else { return }
        try? data.write(to: target(t).appendingPathExtension("resume"), options: .atomic)
    }

    func cancel(_ id: String) async {
        for task in await running() {
            guard let t = told(task), t.id == id else { continue }
            if let download = task as? URLSessionDownloadTask {
                keep(await download.cancelByProducingResumeData(), t)
            } else {
                task.cancel()
            }
        }
    }

    private func deliver(_ t: Told, _ result: Result<Void, LoadError>) {
        let waiter: CheckedContinuation<Void, Error>? = lock.withLock {
            let w = waiting.removeValue(forKey: t.key)
            if w == nil, case .failure(let error) = result { failed[t.key] = error }
            return w
        }
        if let waiter {
            waiter.resume(with: result.mapError { $0 as Error })
        } else if case .success = result {
            arrived?(t.id)
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let t = told(downloadTask), let at = lock.withLock({ watching[t.key] }) else { return }
        at(fileLength(target(t)) + totalBytesWritten)
    }

    // The file is gone when this returns, so it is put in place right here.
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let t = told(downloadTask), FileManager.default.fileExists(atPath: partDir(root, t.id).path) else { return }
        let response = downloadTask.response as? HTTPURLResponse
        guard response?.url?.scheme == "https" else { return deliver(t, .failure(.net)) }
        do {
            try acceptDownload(location, status: response?.statusCode ?? 0, range: response?.value(forHTTPHeaderField: "Content-Range"),
                               target: target(t), size: t.size)
            deliver(t, .success(()))
        } catch {
            deliver(t, .failure(error as? LoadError ?? .net))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error, let t = told(task) else { return }
        // Also after the user swiped the app away: the next launch hears of it here.
        keep((error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data, t)
        deliver(t, .failure(.net))
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        Task { @MainActor in
            // Time for the download to go on to its next step before the app sleeps again.
            try? await Task.sleep(for: .seconds(2))
            Self.woken?()
            Self.woken = nil
        }
    }
}

/// Whether the network costs nothing: neither mobile data nor a hotspot nor low data mode.
final class Reachability: @unchecked Sendable {
    private let monitor = NWPathMonitor()
    private let lock = NSLock()
    private var free: Bool?

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            self.lock.withLock { self.free = path.status == .satisfied && !path.isExpensive && !path.isConstrained }
        }
        monitor.start(queue: DispatchQueue(label: "reachability"))
    }

    /// True until the system has spoken: automatic transfers refuse costly networks by themselves too.
    var unmetered: Bool { lock.withLock { free ?? true } }

    /// Waits for the first word of the system.
    func ready() async {
        for _ in 0..<40 where lock.withLock({ free == nil }) {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }
}
