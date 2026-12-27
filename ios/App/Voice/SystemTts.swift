// The twin of voice/SystemTts.kt: the voices of iOS.
import AVFoundation

@MainActor final class SystemTts: NSObject, SystemOutput, AVSpeechSynthesizerDelegate {
    private let gender: () -> Gender
    private let gain: () -> Float
    private let loud: () -> Bool
    private var synthesizer = AVSpeechSynthesizer()
    private var running: (id: ObjectIdentifier, done: @MainActor (Bool) -> Void)?

    // `loud`: the line is rendered into a buffer and played by us, amplified.
    private let player = Playback()
    private var writer: AVSpeechSynthesizer?
    private var rendering: (id: ObjectIdentifier, take: Take, end: @Sendable () -> Void)?
    private var giveUp: Task<Void, Never>?
    private var turn = 0

    init(gender: @escaping () -> Gender, gain: @escaping () -> Float, loud: @escaping () -> Bool) {
        self.gender = gender
        self.gain = gain
        self.loud = loud
        super.init()
        synthesizer.delegate = self
    }

    func play(_ line: VoiceLine, _ done: @escaping @MainActor (Bool) -> Void) {
        guard let voice = choose(line.locale) else { return done(false) }
        if loud() { render(line, voice, done) } else { speak(line, voice, done) }
    }

    private func speak(_ line: VoiceLine, _ voice: AVSpeechSynthesisVoice, _ done: @escaping @MainActor (Bool) -> Void) {
        let utterance = AVSpeechUtterance(string: line.text)
        utterance.voice = voice
        utterance.volume = gain()
        running = (ObjectIdentifier(utterance), done)
        synthesizer.speak(utterance)
    }

    /// Some voices write nothing: then the plain way, not amplified.
    private func render(_ line: VoiceLine, _ voice: AVSpeechSynthesisVoice, _ done: @escaping @MainActor (Bool) -> Void) {
        turn += 1
        let mine = turn
        let utterance = AVSpeechUtterance(string: line.text)
        utterance.voice = voice
        let take = Take()
        let writer = AVSpeechSynthesizer()
        writer.delegate = self
        self.writer = writer
        let plain: @MainActor () -> Void = {
            guard mine == self.turn else { return }
            self.dropRender()
            self.speak(line, voice, done)
        }
        let end: @Sendable () -> Void = {
            Task { @MainActor in
                guard mine == self.turn, let pcm = take.finish() else { return }
                self.dropRender()
                if pcm.samples.isEmpty || !self.player.play(pcm, volume: 1, boost: LOUD_DB, { done(true) }) { plain() }
            }
        }
        rendering = (ObjectIdentifier(utterance), take, end)
        giveUp = Task {
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { plain() }
        }
        Self.write(writer, utterance, take, end)
    }

    /// Outside the main actor: the buffers come on any thread. An empty one ends the line.
    private nonisolated static func write(_ writer: AVSpeechSynthesizer, _ utterance: AVSpeechUtterance, _ take: Take,
                                          _ end: @escaping @Sendable () -> Void) {
        writer.write(utterance) { buffer in
            guard let pcm = buffer as? AVAudioPCMBuffer else { return }
            if pcm.frameLength == 0 { end() } else { take.add(pcm) }
        }
    }

    private func dropRender() {
        giveUp?.cancel()
        giveUp = nil
        rendering = nil
        writer?.stopSpeaking(at: .immediate)
        writer = nil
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
        turn += 1
        dropRender()
        player.stop()
        running = nil
        synthesizer.stopSpeaking(at: .immediate)
    }

    /// After the media services were reset the old synthesizer is dead.
    func renew() {
        stop()
        synthesizer = AVSpeechSynthesizer()
        synthesizer.delegate = self
    }

    func close() { stop() }

    private func report(_ id: ObjectIdentifier, _ heard: Bool) {
        // Not every iOS ends `write` with the empty buffer.
        if let rendering, rendering.id == id, heard { rendering.end() }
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

/// The samples `write` hands over, as mono floats whatever the voice delivers.
private final class Take: @unchecked Sendable {
    private let lock = NSLock()
    private var samples: [Float] = []
    private var rate = 0
    private var taken = false

    func add(_ buffer: AVAudioPCMBuffer) {
        let n = Int(buffer.frameLength)
        let step = buffer.stride
        var part: [Float] = []
        if let data = buffer.floatChannelData {
            part = (0..<n).map { data[0][$0 * step] }
        } else if let data = buffer.int16ChannelData {
            part = (0..<n).map { Float(data[0][$0 * step]) / 32_768 }
        } else if let data = buffer.int32ChannelData {
            part = (0..<n).map { Float(data[0][$0 * step]) / 2_147_483_648 }
        }
        lock.withLock {
            rate = Int(buffer.format.sampleRate)
            samples += part
        }
    }

    /// Once: the end can be told twice.
    func finish() -> Pcm? {
        lock.withLock {
            if taken { return nil }
            taken = true
            return Pcm(samples: samples, rate: rate)
        }
    }
}
