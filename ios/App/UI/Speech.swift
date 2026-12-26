// A microphone that fills a field through the system's speech input, the twin of ui/sign/Speech.kt.
import AVFoundation
import Speech
import SwiftUI

struct SpeechButton: View {
    /// Off hides the button, except while it listens.
    var show = true
    let onWords: (String) -> Void
    @State private var dictation = Dictation()

    var body: some View {
        // Nothing where the system offers no recognition for the language.
        if dictation.offered && (show || dictation.listening) {
            IconTap(icon: "ic_mic", label: "speak", tint: dictation.listening ? Sign.rowan : Sign.ink) { dictation.toggle(onWords) }
                .accessibilityAddTraits(dictation.listening ? .isSelected : [])
                .onDisappear { dictation.stop() }
        }
    }
}

/// One sentence: ends with a second tap or after a short silence.
@MainActor @Observable private final class Dictation {
    private(set) var listening = false
    @ObservationIgnored private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: appLanguage))
    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var silence: Task<Void, Never>?

    var offered: Bool { recognizer != nil }

    func toggle(_ onWords: @escaping (String) -> Void) {
        if listening { return stop() }
        listening = true
        Task {
            guard await allowed(), listening else { return stop() }
            start(onWords)
        }
    }

    private func start(_ onWords: @escaping (String) -> Void) {
        guard let recognizer, recognizer.isAvailable else { return stop() }
        let request = SFSpeechAudioBufferRecognitionRequest()
        // Stays on the phone where the phone can do it.
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        let engine = AVAudioEngine()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
            try session.setActive(true)
            // Without a microphone the format is empty and installTap would trap.
            guard engine.inputNode.outputFormat(forBus: 0).channelCount > 0 else { return stop() }
            listen(engine, into: request)
            engine.prepare()
            try engine.start()
        } catch {
            return stop()
        }
        self.engine = engine
        self.request = request
        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let words = result?.bestTranscription.formattedString
            let done = result?.isFinal == true || error != nil
            Task { @MainActor in
                guard let self, self.listening else { return }
                if let words, !words.isEmpty {
                    onWords(words)
                    self.wait()
                }
                if done { self.stop() }
            }
        }
        wait(5)
    }

    private func wait(_ seconds: Double = 1.5) {
        silence?.cancel()
        silence = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.stop() }
        }
    }

    func stop() {
        if !listening { return }
        listening = false
        silence?.cancel()
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        request?.endAudio()
        request = nil
        task?.cancel()
        task = nil
        // Back to what the voice of the guidance uses, see CreateVoice.swift.
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        try? session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
    }
}

// Outside the main actor: both call back on threads of their own.
private func allowed() async -> Bool {
    let speech = await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
        SFSpeechRecognizer.requestAuthorization { done.resume(returning: $0 == .authorized) }
    }
    if !speech { return false }
    return await AVAudioApplication.requestRecordPermission()
}

private func listen(_ engine: AVAudioEngine, into request: SFSpeechAudioBufferRecognitionRequest) {
    let input = engine.inputNode
    input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { buffer, _ in
        request.append(buffer)
    }
}
