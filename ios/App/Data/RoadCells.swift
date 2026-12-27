// Fixed 1/32-degree road sections from BRouter's indexed RD5 files. Only byte
// ranges go over the wire. The phone chooses the corridor and builds the graph.
import Foundation
import LongcutCore

struct RoadCell: Hashable, Sendable {
    let x: Int
    let y: Int

    var file: String {
        let lon = x / 160 * 5 - 180, lat = y / 160 * 5 - 90
        return "\(lon < 0 ? "W" : "E")\(abs(lon))_\(lat < 0 ? "S" : "N")\(abs(lat)).rd5"
    }

    var degree: Int { (x / 32 % 5) * 5 + y / 32 % 5 }
    var index: Int { y % 32 * 32 + x % 32 }

    static func containing(_ at: LatLon) throws -> RoadCell {
        guard at.count == 2, (-85...85).contains(at[0]), (-180...180).contains(at[1]) else {
            throw CoreError(err: .badRequest)
        }
        return RoadCell(x: min(Int((at[1] + 180) * 32), 11519), y: Int((at[0] + 90) * 32))
    }

    /// Follow each leg, including intermediate stops. A diagonal trip doesn't
    /// need the whole rectangle between its ends.
    static func corridor(_ points: [LatLon], loopRadius: Double? = nil, wide: Bool = false) throws -> [RoadCell] {
        guard let first = points.first, points.count <= 12, loopRadius?.isFinite != false else { throw CoreError(err: .badRequest) }
        for p in points { _ = try containing(p) }
        var cells = Set<RoadCell>()
        var a = first
        for b in (points.count == 1 ? points[...] : points.dropFirst()) {
            let height = 111195.0 / 32, width = height * cos((a[0] + b[0]) * .pi / 360)
            let padding: Double
            if let radius = loopRadius {
                padding = min(sqrt(18 * width * height), max(900, radius) * (wide ? 1.5 : 1))
            } else {
                padding = max(550, min(1400, meters(a, b) * 0.19)) * (wide ? 3 : 1)
            }
            let dx = (b[1] - a[1]) * 32, dy = (b[0] - a[0]) * 32
            let steps = max(1, Int(ceil(max(abs(dx), abs(dy)) * 4)))
            guard steps <= 480 else { throw CoreError(err: .tooFar) }
            for i in 0...steps {
                let cx = (a[1] + 180) * 32 + dx * Double(i) / Double(steps)
                let cy = (a[0] + 90) * 32 + dy * Double(i) / Double(steps)
                for x in max(0, Int(cx - padding / width))...min(11519, Int(cx + padding / width)) {
                    for y in Int(cy - padding / height)...Int(cy + padding / height) {
                        let mx = max(0, abs(Double(x) + 0.5 - cx) - 0.5) * width
                        let my = max(0, abs(Double(y) + 0.5 - cy) - 0.5) * height
                        if mx * mx + my * my > padding * padding { continue }
                        cells.insert(RoadCell(x: x, y: y))
                        if cells.count > 96 { throw CoreError(err: .tooFar) }
                    }
                }
            }
            a = b
        }
        return cells.sorted { ($0.y, $0.x) < ($1.y, $1.x) }
    }
}

private extension Data {
    func bigEndian(_ at: Int, _ count: Int) -> Int {
        self[at..<(at + count)].reduce(0) { ($0 << 8) | Int($1) }
    }
}

typealias RoadFetch = @Sendable (String, [String: String], Int) async throws -> HttpReply

/// Share in-flight reads between neighbouring cells and the first-pin prefetch.
/// The cache is memory-only. Every offset is tied to one version of its file.
actor RoadStore {
    private struct RangeKey: Hashable {
        let file: String
        let start: Int
        let size: Int
        let etag: String?
    }
    private struct Entry {
        let task: Task<HttpReply, Error>
        let expires: Date
    }
    private var cache = [RangeKey: Entry]()
    private var bytes = 0
    private let fetch: RoadFetch

    init(fetch: @escaping RoadFetch = { try await request($0, headers: $1, max: $2, redirects: false) }) {
        self.fetch = fetch
    }

    private func remove(_ key: RangeKey) {
        if cache.removeValue(forKey: key) != nil { bytes -= key.size }
    }

    private func read(_ file: String, _ start: Int, _ size: Int, _ etag: String? = nil) async throws -> HttpReply {
        try Task.checkCancellation()
        guard (1...2_097_152).contains(size) else { throw HttpError() }
        let key = RangeKey(file: file, start: start, size: size, etag: etag)
        if let prior = cache[key], prior.expires > Date() { return try await prior.task.value }
        remove(key)
        while cache.count >= 192 || bytes + size > 24_000_000 {
            guard let oldest = cache.min(by: { $0.value.expires < $1.value.expires }) else { break }
            remove(oldest.key)
        }
        let job = Task { [fetch] in
            let span = "\(start)-\(start + size - 1)"
            var headers = ["Range": "bytes=\(span)", "Accept-Encoding": "identity"]
            headers["If-Match"] = etag
            let reply = try await fetch("https://brouter.de/brouter/segments4/" + file, headers, size)
            if start == 0 && reply.status == 404 { return reply } // open water
            guard reply.status == 206, reply.body.count == size,
                  reply.headers["content-range"]?.hasPrefix("bytes \(span)/") == true,
                  let version = reply.headers["etag"], !version.isEmpty, etag == nil || etag == version else {
                throw HttpError()
            }
            return reply
        }
        cache[key] = Entry(task: job, expires: Date().addingTimeInterval(3600))
        bytes += size
        do { return try await job.value }
        catch {
            // A daily update invalidates both offset tables. Retry starts with a fresh header.
            for k in cache.keys where k.file == file && (k.etag == nil || k == key) { remove(k) }
            throw error
        }
    }

    func cell(_ id: RoadCell) async throws -> Data {
        let file = id.file
        let head = try await read(file, 0, 200)
        if head.status == 404 { return Data() }
        guard head.body.bigEndian(0, 2) == 11 else { throw HttpError() }
        let version = head.headers["etag"]
        func degreeEnd(_ i: Int) -> Int { i < 0 ? 200 : head.body.bigEndian(8 * i + 2, 6) }
        let base = degreeEnd(id.degree - 1), end = degreeEnd(id.degree)
        if base == end { return Data() }
        guard base >= 200, end >= base + 4096 else { throw HttpError() }
        let block = try await read(file, base, 4096, version).body
        func cellEnd(_ i: Int) -> Int { i < 0 ? 4096 : block.bigEndian(i * 4, 4) }
        let offset = cellEnd(id.index - 1), limit = cellEnd(id.index)
        guard cellEnd(1023) == end - base, offset >= 4096, limit >= offset, limit <= end - base else { throw HttpError() }
        if offset == limit { return Data() }
        let data = try await read(file, base + offset, limit - offset, version).body
        guard data.withUnsafeBytes({ longcut_valid_cell($0.bindMemory(to: UInt8.self).baseAddress, $0.count) }) == 1 else {
            remove(RangeKey(file: file, start: base + offset, size: data.count, etag: version))
            throw HttpError()
        }
        return data.dropLast(4)
    }

    /// Keep a stable order regardless of which request completed first.
    func packet(_ ids: [RoadCell], profile: Profile, country: String) async throws -> Data {
        let mode: UInt8 = switch profile { case .foot: 0; case .bike: 1; case .car: 2; case .scooter: 3 }
        let iso = country.uppercased().utf8
        var packet = Data([0] + (iso.count == 2 ? Array(iso) : [45, 45]) + [mode])
        var parts = [RoadCell: Data]()
        var total = packet.count
        try await withThrowingTaskGroup(of: (RoadCell, Data).self) { group in
            var remaining = ids.makeIterator()
            func next() {
                if let id = remaining.next() { group.addTask { (id, try await self.cell(id)) } }
            }
            for _ in 0..<6 { next() }
            for try await (id, data) in group {
                try Task.checkCancellation()
                total += 12 + data.count
                guard total <= 24_000_000 else { throw CoreError(err: .tooFar) }
                parts[id] = data
                next()
            }
        }
        packet.reserveCapacity(total)
        for id in ids {
            guard let data = parts[id] else { throw HttpError() }
            for n in [id.x, id.y, data.count] {
                withUnsafeBytes(of: UInt32(n).littleEndian) { packet.append(contentsOf: $0) }
            }
            packet.append(data)
        }
        return packet
    }
}
