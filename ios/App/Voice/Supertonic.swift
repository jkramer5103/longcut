// The twin of voice/Supertonic.kt: the natural voice, computed ahead on its own queue.
import AVFoundation

/// F1 and M1: `voice.bin` holds five female voices, then five male ones.
private func speakerId(_ g: Gender) -> Int { g == .female ? 0 : 5 }

private let KEEP = 8

@MainActor final class Supertonic: NeuralOutput {
    private struct Key: Hashable {
        let text: String
        let language: String
        let gender: Gender
    }

    private let root: URL
    private let gender: () -> Gender
    private let gain: () -> Float
    private let loud: () -> Bool
    private let worker = DispatchQueue(label: "supertonic", qos: .userInitiated, autoreleaseFrequency: .workItem)
    private let engine = SupertonicEngine()
    private let player = Playback()
    /// Oldest first.
    private var cache: [(key: Key, pcm: Pcm)] = []
    private var pending: [Key: [@MainActor () -> Void]] = [:]
    private var closed = false

    init(root: URL, gender: @escaping () -> Gender, gain: @escaping () -> Float, loud: @escaping () -> Bool) {
        self.root = root
        self.gender = gender
        self.gain = gain
        self.loud = loud
    }

    private func key(_ line: VoiceLine) -> Key? {
        guard let language = line.locale.language.languageCode?.identifier, NEURAL_LANGUAGES.contains(language),
              VoiceModel.installed(root) else { return nil }
        return Key(text: line.text, language: language, gender: gender())
    }

    func prepare(_ line: VoiceLine, _ then: @escaping @MainActor () -> Void) {
        guard !closed, let key = key(line), !cache.contains(where: { $0.key == key }) else { return then() }
        if pending[key] != nil {
            pending[key]?.append(then)
            return
        }
        pending[key] = [then]
        let engine = engine
        let dir = VoiceModel.dir(root)
        worker.async {
            let pcm = engine.synthesize(dir, key.text, language: key.language, speaker: speakerId(key.gender))
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.keep(key, pcm) }
            }
        }
    }

    private func keep(_ key: Key, _ pcm: Pcm?) {
        if let pcm {
            cache.append((key, pcm))
            if cache.count > KEEP { cache.removeFirst() }
        }
        for then in pending.removeValue(forKey: key) ?? [] { then() }
    }

    func play(_ line: VoiceLine, _ done: @escaping @MainActor () -> Void) -> Bool {
        guard let key = key(line), let i = cache.firstIndex(where: { $0.key == key }) else { return false }
        let found = cache.remove(at: i)
        cache.append(found)
        return player.play(found.pcm, volume: gain(), boost: loud() ? LOUD_DB : 0, done)
    }

    func stop() { player.stop() }

    /// Gives the memory back; the next line loads the model again.
    func trim() {
        cache = []
        let engine = engine
        worker.async { engine.release() }
    }

    func close() {
        closed = true
        stop()
        pending = [:]
        trim()
    }
}
