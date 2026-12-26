// What the keys page decides, the pure part of ui/welcome/Keys.kt.
import Foundation

/// The order is that of the list: first what works without paying.
enum Service: String, CaseIterable, Hashable {
    case openrouter, gemini, openai, anthropic, own, tomtom

    var title: String { "ai_\(rawValue)" }
    var cost: String { "ai_\(rawValue)_cost" }
    var steps: String { "ai_\(rawValue)_steps" }
    var sends: String {
        switch self {
        case .openrouter: "ai_openrouter_sends"
        case .tomtom: "ai_tomtom_sends"
        default: "ai_sends"
        }
    }

    /// The official page that hands out the key; none for the own server.
    var page: String? {
        switch self {
        case .openrouter: "https://openrouter.ai/keys"
        case .gemini: "https://aistudio.google.com/apikey"
        case .openai: "https://platform.openai.com/api-keys"
        case .anthropic: "https://platform.claude.com/keys/api-keys"
        case .own: nil
        case .tomtom: "https://my.tomtom.com/keys"
        }
    }

    /// nil for TomTom.
    var provider: AiProvider? {
        switch self {
        case .openrouter, .own: .compatible
        case .gemini: .gemini
        case .openai: .openai
        case .anthropic: .anthropic
        case .tomtom: nil
        }
    }

    var base: String { self == .openrouter ? OPENROUTER : provider?.base ?? "" }

    func holds(_ a: AiAccount?) -> Bool {
        guard let a, a.provider == provider else { return false }
        return self == .own ? a.base != OPENROUTER : a.base == base
    }

    /// The account as typed. An empty field means the saved key, but only for the saved address.
    func account(key: String, address: String, model: String, saved: AiAccount?) -> AiAccount {
        let typed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        let to = self == .own ? address.trimmingCharacters(in: .whitespacesAndNewlines) : base
        let kept = saved.flatMap { holds($0) && $0.base == to ? $0.key : nil } ?? ""
        return AiAccount(provider: provider ?? .compatible, key: typed.isEmpty ? kept : typed, model: model, base: to)
    }
}

/// Where the check stands: `ok` with the models to choose from.
enum KeyCheck: Equatable {
    case running
    case ok([String])
    case failed(AiError)
}
