// The twin of data/Http.kt: one small client, no cookies, no cache.
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Names only the app: nothing about the device or the user.
let AGENT = "Longcut/\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0")"

/// How the network is asked, so that tests can answer: nil for 404, throws when nothing came.
typealias Fetch = @Sendable (String) async throws -> Data?

struct HttpError: Error {}

private let session: URLSession = {
    let c = URLSessionConfiguration.ephemeral
    c.urlCache = nil
    c.httpCookieStorage = nil
    c.httpShouldSetCookies = false
    c.requestCachePolicy = .reloadIgnoringLocalCacheData
    c.timeoutIntervalForRequest = 12
    return URLSession(configuration: c)
}()

/// An answer from the network, over https only, with a time limit and a size cap; nil for 404.
func get(_ url: String, max: Int = 512 * 1024) async throws -> Data? {
    guard url.hasPrefix("https://"), let address = URL(string: url) else { throw HttpError() }
    var request = URLRequest(url: address)
    request.setValue(AGENT, forHTTPHeaderField: "User-Agent")
    // The system would send the languages of the device.
    request.setValue("*", forHTTPHeaderField: "Accept-Language")
    #if canImport(FoundationNetworking)
    let (data, response) = try await session.data(for: request)
    #else
    let (bytes, response) = try await session.bytes(for: request)
    #endif
    switch (response as? HTTPURLResponse)?.statusCode {
    case 200: break
    case 404: return nil
    default: throw HttpError()
    }
    #if canImport(FoundationNetworking)
    guard data.count <= max else { throw HttpError() }
    #else
    var data = Data()
    for try await byte in bytes {
        // Leaving the loop early ends the transfer.
        if data.count >= max { throw HttpError() }
        data.append(byte)
    }
    #endif
    return data
}

/// A request that posts: the status of the answer. Redirects are not followed.
typealias Send = @Sendable (URLRequest) async throws -> Int

#if !canImport(FoundationNetworking)
private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? { nil }
}
#endif

@Sendable func send(_ request: URLRequest) async throws -> Int {
    #if canImport(FoundationNetworking)
    let (_, response) = try await session.data(for: request)
    #else
    let (_, response) = try await session.data(for: request, delegate: NoRedirect())
    #endif
    return (response as? HTTPURLResponse)?.statusCode ?? 0
}

/// Foreign text: without control and direction characters, and cut.
func clean(_ s: String?, max: Int = 120) -> String {
    var out = String.UnicodeScalarView()
    for c in (s ?? "").unicodeScalars {
        let bad = c.properties.generalCategory == .control || (0x202A...0x202E).contains(c.value) || (0x2066...0x2069).contains(c.value)
        out.append(bad ? " " : c)
    }
    let trimmed = String(out).trimmingCharacters(in: .whitespaces)
    return String(String.UnicodeScalarView(trimmed.unicodeScalars.prefix(max)))
}

/// A query value, as Java's URLEncoder writes it.
func enc(_ s: String) -> String {
    var safe = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-*_")
    safe.insert(" ")
    return (s.addingPercentEncoding(withAllowedCharacters: safe) ?? "").replacingOccurrences(of: " ", with: "+")
}
