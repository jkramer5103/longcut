// The Rust core behind its C ABI (ffi/): JSON in, JSON out.
import Foundation
import LongcutCore

/// `code` is `Err` of core/src/api.rs in snake_case.
struct CoreError: Error { let code: String }

struct Nothing: Codable, Sendable {}

final class Core: Sendable {
    private let handle: Int64

    /// `root` holds one folder per region.
    init(root: URL) { handle = longcut_open(root.path(percentEncoded: false)) }
    deinit { longcut_close(handle) }

    private struct Request<P: Encodable>: Encodable { let m: String; let p: P }
    private struct Reply<R: Decodable>: Decodable { let ok: R?; let err: String? }

    /// nil is a valid answer of some methods (`nav_start`, `nav_stop`).
    static func decode<R: Decodable>(_ data: Data) throws -> R? {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let reply: Reply<R>
        do { reply = try decoder.decode(Reply<R>.self, from: data) } catch { throw CoreError(code: "internal") }
        if let err = reply.err { throw CoreError(code: err) }
        return reply.ok
    }

    /// Blocks: only for the quick calls of guidance.
    func ask<P: Encodable, R: Decodable>(_ method: String, _ p: P) throws -> R? {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        let request = String(decoding: try encoder.encode(Request(m: method, p: p)), as: UTF8.self)
        guard let reply = longcut_call(handle, request) else { throw CoreError(code: "internal") }
        defer { longcut_free(reply) }
        return try Self.decode(Data(bytes: reply, count: strlen(reply)))
    }

    /// Off the main thread; routing takes up to two seconds.
    func call<P: Encodable & Sendable, R: Decodable & Sendable>(_ method: String, _ p: P) async throws -> R {
        try await Task.detached(priority: .userInitiated) {
            guard let ok: R = try self.ask(method, p) else { throw CoreError(code: "internal") }
            return ok
        }.value
    }
}
