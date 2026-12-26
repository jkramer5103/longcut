// KeysTest of the Android app, and what of the vault test does not need a Keychain.
import XCTest
@testable import Longcut

private final class Asked: @unchecked Sendable {
    var urls: [String] = []
    var status = 200
}

final class KeysTests: XCTestCase {
    func testAWishBecomesAPlaceARoundOrNothing() {
        XCTAssertEqual(Wish(profile: .foot, minutes: 60, destination: "Castell").goal, .place)
        XCTAssertEqual(Wish(minutes: 60).goal, .round)
        XCTAssertEqual(Wish(via: [1]).goal, .round)
        XCTAssertEqual(Wish(profile: .car).goal, .nothing)
    }

    func testEachSavedAccountBelongsToOnePage() {
        let router = AiAccount(provider: .compatible, key: "k", model: "m", base: OPENROUTER)
        let own = AiAccount(provider: .compatible, key: "k", model: "m", base: "https://host/v1")
        XCTAssertEqual(Service.allCases.filter { $0.holds(router) }, [.openrouter])
        XCTAssertEqual(Service.allCases.filter { $0.holds(own) }, [.own])
        XCTAssertEqual(Service.allCases.filter { $0.holds(AiAccount(provider: .gemini, key: "k")) }, [.gemini])
        XCTAssertFalse(Service.allCases.contains { $0.holds(nil) })
    }

    func testAnEmptyFieldMeansTheSavedKeyOnlyForTheSavedAddress() {
        let saved = AiAccount(provider: .compatible, key: "old", model: "m", base: "https://host/v1")
        XCTAssertEqual(Service.own.account(key: "", address: " https://host/v1 ", model: "m", saved: saved), saved)
        XCTAssertEqual(Service.own.account(key: "", address: "https://other/v1", model: "m", saved: saved).key, "")
        XCTAssertEqual(Service.openai.account(key: " new ", address: "https://evil", model: "", saved: saved),
                       AiAccount(provider: .openai, key: "new"))
    }

    func testTheSavedAccountComesBackAndNeverShowsItsKey() throws {
        let a = AiAccount(provider: .compatible, key: "secret-key", model: "m", base: "https://host/v1")
        XCTAssertEqual(try JSONDecoder().decode(AiAccount.self, from: JSONEncoder().encode(a)), a)
        XCTAssertFalse("\(a)".contains("secret-key") || String(reflecting: a).contains("secret-key"))
    }

    func testTomtomAnswersBecomeErrors() async {
        let asked = Asked()
        let via: AiTransport = { request in
            asked.urls.append(request.url?.absoluteString ?? "")
            return AiReply(status: asked.status)
        }
        func error(_ key: String) async -> AiError? {
            do {
                try await checkTomtom(key, via: via)
                return nil
            } catch {
                return (error as? AiException)?.error
            }
        }
        let good = await error("abc123")
        XCTAssertNil(good)
        XCTAssertTrue(asked.urls.last?.hasSuffix("key=abc123") == true)
        asked.status = 403
        let refused = await error("abc123")
        XCTAssertEqual(refused, .key)
        asked.status = 429
        let limit = await error("abc123")
        XCTAssertEqual(limit, .limit)
        // Characters that could rebuild the address do not go out at all.
        asked.urls = []
        let injected = await error("a&point=1")
        XCTAssertEqual(injected, .key)
        XCTAssertEqual(asked.urls, [])
    }

    func testTheSpeechInputListensInTheLanguageOfTheApp() {
        let offered = ["de-AT", "de-CH", "de_DE", "en-GB", "en-US", "es-ES", "ca-ES"]
        XCTAssertEqual(speechLocale("de", "AT", offered), "de-AT")
        XCTAssertEqual(speechLocale("de", "US", offered), "de-DE")
        XCTAssertEqual(speechLocale("en", nil, offered), "en-US")
        XCTAssertEqual(speechLocale("ca", "US", offered), "ca-ES")
        XCTAssertNil(speechLocale("pl", "PL", offered))
    }
}
