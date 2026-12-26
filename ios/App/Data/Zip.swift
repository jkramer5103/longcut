// Just enough ZIP to read a `.longcut` file (Android has java.util.zip): the central directory, stored and deflated.
import Foundation

/// Raw deflate: asks `next` for compressed blocks (nil at the end) and hands what comes out to `sink`.
typealias Inflate = @Sendable (_ next: @escaping () throws -> Data?, _ sink: (Data) throws -> Void) throws -> Void

struct ZipEntry {
    let name: String
    let method: Int
    let packed: Int64
    let size: Int64
    let header: Int64
}

private func number(_ d: Data, _ at: Int, _ bytes: Int) throws -> Int64 {
    guard at >= 0, at + bytes <= d.count else { throw LoadError.corrupt }
    var v: UInt64 = 0
    for i in 0..<bytes { v |= UInt64(d[d.startIndex + at + i]) << (8 * i) }
    guard v <= UInt64(Int64.max) else { throw LoadError.corrupt }
    return Int64(v)
}

private func block(_ h: FileHandle, _ at: Int64, _ count: Int) throws -> Data {
    try h.seek(toOffset: UInt64(at))
    let d = try h.read(upToCount: count) ?? Data()
    guard d.count == count else { throw LoadError.corrupt }
    return d
}

func zipEntries(_ h: FileHandle) throws -> [ZipEntry] {
    let length = Int64(try h.seekToEnd())
    // The end record is followed by a comment of at most 65535 bytes.
    let tailStart = max(0, length - 22 - 65535)
    let tail = try block(h, tailStart, Int(length - tailStart))
    var end = tail.count - 22
    while end >= 0, try number(tail, end, 4) != 0x06054b50 { end -= 1 }
    guard end >= 0 else { throw LoadError.corrupt }
    var count = try number(tail, end + 10, 2)
    var size = try number(tail, end + 12, 4)
    var start = try number(tail, end + 16, 4)
    if count == 0xFFFF || size == 0xFFFF_FFFF || start == 0xFFFF_FFFF {
        guard tailStart + Int64(end) >= 20 else { throw LoadError.corrupt }
        let locator = try block(h, tailStart + Int64(end) - 20, 20)
        guard try number(locator, 0, 4) == 0x07064b50 else { throw LoadError.corrupt }
        let record = try block(h, try number(locator, 8, 8), 56)
        guard try number(record, 0, 4) == 0x06064b50 else { throw LoadError.corrupt }
        count = try number(record, 32, 8)
        size = try number(record, 40, 8)
        start = try number(record, 48, 8)
    }
    guard count <= 1000, size <= 1 << 20, start <= length - size else { throw LoadError.corrupt }
    let dir = try block(h, start, Int(size))
    var at = 0
    var entries: [ZipEntry] = []
    for _ in 0..<count {
        guard try number(dir, at, 4) == 0x02014b50, try number(dir, at + 8, 2) & 1 == 0 else { throw LoadError.corrupt }
        let method = Int(try number(dir, at + 10, 2))
        var packed = try number(dir, at + 20, 4)
        var full = try number(dir, at + 24, 4)
        let nameLength = Int(try number(dir, at + 28, 2))
        let extraLength = Int(try number(dir, at + 30, 2))
        let commentLength = Int(try number(dir, at + 32, 2))
        var header = try number(dir, at + 42, 4)
        guard at + 46 + nameLength + extraLength <= dir.count else { throw LoadError.corrupt }
        let name = String(decoding: dir.dropFirst(at + 46).prefix(nameLength), as: UTF8.self)
        // Zip64: the values that did not fit, in this order.
        var extra = at + 46 + nameLength
        let extraEnd = extra + extraLength
        while extra + 4 <= extraEnd {
            let id = try number(dir, extra, 2)
            let n = Int(try number(dir, extra + 2, 2))
            if id == 1 {
                var value = extra + 4
                if full == 0xFFFF_FFFF { full = try number(dir, value, 8); value += 8 }
                if packed == 0xFFFF_FFFF { packed = try number(dir, value, 8); value += 8 }
                if header == 0xFFFF_FFFF { header = try number(dir, value, 8) }
            }
            extra += 4 + n
        }
        entries.append(ZipEntry(name: name, method: method, packed: packed, size: full, header: header))
        at += 46 + nameLength + extraLength + commentLength
    }
    return entries
}

/// The content of one entry, block by block; throws unless exactly the announced size comes out.
func zipRead(_ h: FileHandle, _ e: ZipEntry, _ inflate: Inflate, _ sink: @escaping (Data) throws -> Void) throws {
    let head = try block(h, e.header, 30)
    guard try number(head, 0, 4) == 0x04034b50 else { throw LoadError.corrupt }
    try h.seek(toOffset: UInt64(e.header + 30 + (try number(head, 26, 2)) + (try number(head, 28, 2))))
    var left = e.packed
    let next: () throws -> Data? = {
        if left <= 0 { return nil }
        let d = try h.read(upToCount: Int(min(left, 1 << 16))) ?? Data()
        if d.isEmpty { throw LoadError.corrupt }
        left -= Int64(d.count)
        return d
    }
    var out: Int64 = 0
    func counted(_ d: Data) throws {
        out += Int64(d.count)
        if out > e.size { throw LoadError.corrupt }
        try sink(d)
    }
    switch e.method {
    case 0: while let d = try next() { try counted(d) }
    case 8: try inflate(next, counted)
    default: throw LoadError.corrupt
    }
    guard out == e.size else { throw LoadError.corrupt }
}
