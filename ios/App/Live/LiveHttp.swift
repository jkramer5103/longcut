// The twin of live/LiveHttp.kt: one source over https with cache, ETag and size limits.
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// `max` caps the body; over it `HttpTooLarge` is thrown.
typealias LiveHttp = @Sendable (_ url: String, _ headers: [String: String], _ max: Int) async throws -> HttpReply

/// Redirects are not followed.
let defaultHttp: LiveHttp = { url, headers, max in try await request(url, headers: headers, max: max, redirects: false) }

#if canImport(Compression)
let liveInflate: Inflate = inflateRaw
#else
/// Only the Linux check comes here; its tests bring their own.
let liveInflate: Inflate = { _, _ in throw InvalidFeed() }
#endif

/// Not what the source promises.
struct InvalidFeed: Error {}

private struct Failed: Error { let reason: SourceFailure }

/// Unpacks gzip recognised by its content; `max` holds before and after unpacking.
private func unpacked(_ body: Data, _ max: Int, _ inflate: Inflate) throws -> Data {
    if body.count > max { throw HttpTooLarge() }
    let d = Data(body)
    if d.count < 2 || d[0] != 0x1f || d[1] != 0x8b { return d }
    // The header of RFC 1952; the deflate stream follows it.
    guard d.count > 18, d[2] == 8 else { throw InvalidFeed() }
    let flags = d[3]
    var at = 10
    if flags & 4 != 0 {
        guard at + 2 <= d.count else { throw InvalidFeed() }
        at += 2 + Int(d[at]) + 256 * Int(d[at + 1])
    }
    for bit: UInt8 in [8, 16] where flags & bit != 0 {
        while at < d.count && d[at] != 0 { at += 1 }
        at += 1
    }
    if flags & 2 != 0 { at += 2 }
    guard at < d.count else { throw InvalidFeed() }
    var fed = false
    var out = Data()
    try inflate({
        if fed { return nil }
        fed = true
        return d.subdata(in: at..<d.count)
    }, { block in
        out.append(block)
        if out.count > max * 4 { throw HttpTooLarge() }
    })
    return out
}

private struct Cached: Sendable {
    let at: Date
    let events: [LiveEvent]
    let etag: String?
    let modified: String?
}

/// Subclasses say which addresses to ask and how to read them.
class HttpLiveSource: LiveSource, @unchecked Sendable {
    let id: String
    private let area: BBox?
    private let maxBytes: Int
    private let http: LiveHttp
    private let inflate: Inflate
    private let clock: @Sendable () -> Date
    private let lock = NSLock()
    private var cache: [String: Cached] = [:]

    init(_ id: String, _ area: BBox?, _ maxBytes: Int, _ http: @escaping LiveHttp, _ inflate: @escaping Inflate,
         _ clock: @escaping @Sendable () -> Date) {
        self.id = id
        self.area = area
        self.maxBytes = maxBytes
        self.http = http
        self.inflate = inflate
        self.clock = clock
    }

    func covers(_ box: BBox) -> Bool { area?.intersects(box) ?? true }

    /// Each inner list is loaded one after the other, the lists side by side.
    func urls(_ box: BBox) -> [[String]] { [] }
    func parse(_ url: String, _ body: Data) throws -> [LiveEvent] { [] }
    func requestHeaders() -> [String: String] { [:] }
    func current(_ event: LiveEvent, _ now: Date) -> Bool {
        !(event.from.map { $0 > now } ?? false) && !(event.until.map { $0 < now } ?? false)
    }

    func fetch(_ box: BBox) async -> FetchResult {
        let area = box.rounded()
        let lists = urls(area)
        do {
            let loaded = try await withThrowingTaskGroup(of: (Int, [Cached]).self) { group in
                for (i, list) in lists.enumerated() {
                    group.addTask {
                        var out: [Cached] = []
                        for url in list { out.append(try await self.load(url)) }
                        return (i, out)
                    }
                }
                var all = [[Cached]](repeating: [], count: lists.count)
                for try await (i, list) in group { all[i] = list }
                return all.flatMap { $0 }
            }
            let now = clock()
            return .data(loaded.flatMap(\.events).filter { current($0, now) && area.touches($0.line) },
                         at: loaded.map(\.at).min() ?? now)
        } catch {
            return .failure((error as? Failed)?.reason ?? .network)
        }
    }

    // Reasons stay an enumeration: error texts could contain the address or the key.
    private func load(_ url: String) async throws -> Cached {
        do {
            let saved = lock.withLock { cache[url] }
            let now = clock()
            if let saved, now < saved.at.addingTimeInterval(180) { return saved }
            return try await ask(url, saved, now)
        } catch let failed as Failed {
            throw failed
        } catch is HttpTooLarge {
            throw Failed(reason: .tooLarge)
        } catch let error as URLError {
            throw Failed(reason: error.code == .timedOut ? .timeout : .network)
        } catch is HttpError {
            throw Failed(reason: .network)
        } catch {
            throw Failed(reason: .invalid)
        }
    }

    private func ask(_ url: String, _ saved: Cached?, _ now: Date) async throws -> Cached {
        var headers = requestHeaders()
        if let etag = saved?.etag { headers["If-None-Match"] = etag }
        if let modified = saved?.modified { headers["If-Modified-Since"] = modified }
        let reply = try await http(url, headers, maxBytes)
        let fresh: Cached
        if reply.status == 304, let saved {
            fresh = Cached(at: now, events: saved.events, etag: saved.etag, modified: saved.modified)
        } else if (200...299).contains(reply.status) {
            let events = try parse(url, try unpacked(reply.body, maxBytes, inflate))
            fresh = Cached(at: now, events: events, etag: reply.headers["etag"], modified: reply.headers["last-modified"])
        } else {
            throw Failed(reason: .http)
        }
        lock.withLock {
            // shortcut: with changing boxes everything is thrown away; LRU if that ever matters.
            if cache.count >= 32 { cache = [:] }
            cache[url] = fresh
        }
        return fresh
    }
}
