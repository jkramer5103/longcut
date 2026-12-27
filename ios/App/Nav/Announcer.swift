// The twin of nav/Announcer.kt: speech and vibration of the guidance.
import UIKit

@MainActor final class Announcer: Announcing {
    private let voice: any Voice
    private var buzzing: Task<Void, Never>?

    init(settings: @escaping () -> Settings) { voice = createVoice(settings) }

    /// The language of the texts with the region the device prefers for it, so that its voice comes first.
    private var locale: Locale {
        if let own = Locale.preferredLanguages.first(where: { $0.hasPrefix(appLanguage) && $0.contains("-") }) { return Locale(identifier: own) }
        let standard = ["de": "de-DE", "es": "es-ES", "fr": "fr-FR", "it": "it-IT", "pt": "pt-PT", "nl": "nl-NL", "pl": "pl-PL",
                        "tr": "tr-TR", "ca": "ca-ES"]
        return Locale(identifier: standard[appLanguage] ?? "en-US")
    }

    func say(_ text: String, urgent: Bool) { voice.speak(text, locale, urgent: urgent) }

    func prepare(_ text: String) { voice.prepare(text, locale) }

    func tryOut(_ text: String) { voice.tryOut(text, locale) }

    /// Muting works at once.
    func hush() { voice.stop() }

    /// The patterns of Android as single taps. iOS only vibrates so in the foreground: with the screen off there is none.
    func buzz(_ b: Buzz) {
        buzzing?.cancel()
        buzzing = Task {
            var pause = true
            for ms in b.ms {
                if !pause {
                    UIImpactFeedbackGenerator(style: ms >= 300 ? .heavy : .medium).impactOccurred()
                    if b == .alert { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
                    if b == .arrive && ms >= 300 { UINotificationFeedbackGenerator().notificationOccurred(.success) }
                }
                pause.toggle()
                do { try await Task.sleep(for: .milliseconds(ms)) } catch { return }
            }
        }
    }
}
