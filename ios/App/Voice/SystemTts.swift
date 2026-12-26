// The twin of voice/SystemTts.kt: the voices of iOS.
import AVFoundation

@MainActor final class SystemTts: NSObject, SystemOutput, AVSpeechSynthesizerDelegate {
    private let gender: () -> Gender
    private let gain: () -> Float
    private var synthesizer = AVSpeechSynthesizer()
    private var running: (id: ObjectIdentifier, done: @MainActor (Bool) -> Void)?

    init(gender: @escaping () -> Gender, gain: @escaping () -> Float) {
        self.gender = gender
        self.gain = gain
        super.init()
        synthesizer.delegate = self
    }

    func play(_ line: VoiceLine, _ done: @escaping @MainActor (Bool) -> Void) {
        guard let voice = choose(line.locale) else { return done(false) }
        let utterance = AVSpeechUtterance(string: line.text)
        utterance.voice = voice
        utterance.volume = gain()
        running = (ObjectIdentifier(utterance), done)
        synthesizer.speak(utterance)
    }

    private func choose(_ locale: Locale) -> AVSpeechSynthesisVoice? {
        let language = locale.language.languageCode?.identifier ?? "en"
        let standard = AVSpeechSynthesisVoice(language: locale.identifier(.bcp47))?.identifier
        let all = AVSpeechSynthesisVoice.speechVoices().filter {
            !$0.voiceTraits.contains(.isNoveltyVoice) && !$0.voiceTraits.contains(.isPersonalVoice)
        }
        let infos = all.map { v in
            // The old robot voices only when there is nothing else.
            let robot = v.identifier.contains("eloquence") || v.identifier.contains("speech.synthesis")
            return VoiceInfo(name: v.identifier, locale: Locale(identifier: v.language), quality: v.quality.rawValue,
                             latency: v.identifier == standard ? 0 : robot ? 2 : 1, network: false,
                             features: v.gender == .female ? ["female"] : v.gender == .male ? ["male"] : [])
        }
        if let best = pickVoice(infos, locale, gender()) { return all.first { $0.identifier == best.name } }
        return AVSpeechSynthesisVoice(language: language)
    }

    func stop() {
        running = nil
        synthesizer.stopSpeaking(at: .immediate)
    }

    /// After the media services were reset the old synthesizer is dead.
    func renew() {
        running = nil
        synthesizer = AVSpeechSynthesizer()
        synthesizer.delegate = self
    }

    func close() { stop() }

    private func report(_ id: ObjectIdentifier, _ heard: Bool) {
        guard let running, running.id == id else { return }
        self.running = nil
        running.done(heard)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.report(id, true) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.report(id, false) }
    }
}
