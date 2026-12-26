// The pure part of voice/Voice.kt and voice/SystemTts.kt: order, fallback, choice of the system voice.
import Foundation

enum Gender: String, Codable, CaseIterable, Sendable { case female, male }

enum VoiceState { case idle, speaking }

/// Spoken guidance.
@MainActor protocol Voice: AnyObject {
    var state: VoiceState { get }
    /// Computes a foreseeable line ahead, so that `speak` can take the natural voice.
    func prepare(_ text: String, _ locale: Locale)
    /// Replaces what still waits. With `urgent` the running line is cut off too.
    func speak(_ text: String, _ locale: Locale, urgent: Bool)
    /// Speaks right away, but waits for the natural voice where there is one.
    func tryOut(_ text: String, _ locale: Locale)
    func stop()
    /// Lets the running line finish and then frees everything.
    func close()
}

struct VoiceLine: Equatable {
    var text: String
    var locale: Locale
}

/// The voice of the system. `done(false)` means: nothing was to be heard.
@MainActor protocol SystemOutput: AnyObject {
    func play(_ line: VoiceLine, _ done: @escaping @MainActor (Bool) -> Void)
    func stop()
    func close()
}

/// The voice computed ahead (stage 9: sherpa-onnx).
@MainActor protocol NeuralOutput: AnyObject {
    /// `then` always comes, even if nothing could be computed.
    func prepare(_ line: VoiceLine, _ then: @escaping @MainActor () -> Void)
    /// Only what is ready, else false.
    func play(_ line: VoiceLine, _ done: @escaping @MainActor () -> Void) -> Bool
    func stop()
    func close()
}

/// No natural voice installed.
final class NoNeural: NeuralOutput {
    func prepare(_ line: VoiceLine, _ then: @escaping @MainActor () -> Void) { then() }
    func play(_ line: VoiceLine, _ done: @escaping @MainActor () -> Void) -> Bool { false }
    func stop() {}
    func close() {}
}

/// Order, fallback and audio focus, without the system.
@MainActor final class Speaker: Voice {
    private let system: any SystemOutput
    private let neural: any NeuralOutput
    private let duck: (Bool) -> Void
    private let allowed: () -> Bool
    private let released: () -> Void
    private(set) var state = VoiceState.idle
    private var next: VoiceLine?
    /// Counts the lines, so that late answers of cancelled ones do nothing.
    private var turn = 0
    private var closing = false

    private var busy: Bool { state == .speaking }

    init(system: any SystemOutput, neural: any NeuralOutput, duck: @escaping (Bool) -> Void, allowed: @escaping () -> Bool,
         released: @escaping () -> Void = {}) {
        self.system = system
        self.neural = neural
        self.duck = duck
        self.allowed = allowed
        self.released = released
    }

    func prepare(_ text: String, _ locale: Locale) { neural.prepare(VoiceLine(text: text, locale: locale), {}) }

    func tryOut(_ text: String, _ locale: Locale) {
        neural.prepare(VoiceLine(text: text, locale: locale)) { self.speak(text, locale, urgent: true) }
    }

    func speak(_ text: String, _ locale: Locale, urgent: Bool = false) {
        if closing || !allowed() { return }
        let line = VoiceLine(text: text, locale: locale)
        if busy && !urgent {
            next = line
            neural.prepare(line, {})
            return
        }
        if busy { silence() }
        next = nil
        start(line)
    }

    private func start(_ line: VoiceLine) {
        turn += 1
        let mine = turn
        state = .speaking
        duck(true)
        let done: @MainActor () -> Void = { if mine == self.turn { self.finish() } }
        if neural.play(line, done) { return }
        system.play(line) { heard in
            if mine != self.turn { return }
            // Without a system voice rather late than not at all.
            if heard {
                self.finish()
            } else {
                self.neural.prepare(line) { if mine == self.turn && !self.neural.play(line, done) { self.finish() } }
            }
        }
    }

    private func finish() {
        let line = next
        next = nil
        // A call may have begun while it waited.
        if let line, allowed() { return start(line) }
        idle()
        if closing { release() }
    }

    private func idle() {
        turn += 1
        state = .idle
        duck(false)
    }

    private func silence() {
        turn += 1
        system.stop()
        neural.stop()
    }

    func stop() {
        next = nil
        silence()
        idle()
        if closing { release() }
    }

    func close() {
        closing = true
        if !busy { release() }
    }

    private func release() {
        system.close()
        neural.close()
        released()
    }
}

struct VoiceInfo: Equatable {
    var name: String
    var locale: Locale
    var quality: Int
    var latency: Int
    var network: Bool
    var features: Set<String>
}

private let NOT_INSTALLED = "notInstalled"

/// Only some voices give their gender away, in the name or in the features.
func genderOf(_ v: VoiceInfo) -> Gender? {
    let words = Set((Array(v.features) + [v.name]).flatMap { $0.lowercased().split { !("a"..."z").contains($0) }.map(String.init) })
    return words.contains("female") ? .female : words.contains("male") ? .male : nil
}

/// The best installed offline voice: gender before country, country before quality.
func pickVoice(_ all: [VoiceInfo], _ locale: Locale, _ gender: Gender) -> VoiceInfo? {
    func key(_ v: VoiceInfo) -> (Int, Int, Int, Int) {
        let g = genderOf(v)
        return (g == gender ? 0 : g == nil ? 1 : 2, v.locale.region?.identifier != locale.region?.identifier ? 1 : 0, -v.quality, v.latency)
    }
    return all
        .filter { $0.locale.language.languageCode == locale.language.languageCode && !$0.network && !$0.features.contains(NOT_INSTALLED) }
        .min { key($0) != key($1) ? key($0) < key($1) : $0.name < $1.name }
}
