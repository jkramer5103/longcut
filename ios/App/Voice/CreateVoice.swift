// The twin of voice/CreateVoice.kt: the audio session around the voices.
import AVFoundation
import CallKit

/// The system voice; stage 9 puts the natural one in place of `NoNeural`. Lives as long as the app.
@MainActor func createVoice(_ settings: @escaping () -> Settings) -> any Voice {
    let session = AVAudioSession.sharedInstance()
    // Other audio gets quieter, spoken audio pauses while we speak.
    try? session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
    let calls = CXCallObserver()
    // shortcut: iOS gives no amplifier for speech, so `loud` equals `normal`; the natural voice (stage 9) can boost.
    let system = SystemTts(gender: { settings().gender }, gain: { settings().volume == .soft ? 0.4 : 1 })
    let speaker = Speaker(
        system: system,
        neural: NoNeural(),
        duck: { on in try? session.setActive(on, options: on ? [] : .notifyOthersOnDeactivation) },
        // During a call (VoIP too) only if wanted; iOS may still refuse to activate the audio.
        allowed: { settings().speakInCalls || !calls.calls.contains { !$0.hasEnded } }
    )
    let center = NotificationCenter.default
    // A call or Siri takes the audio: the running line is gone, the next one activates again.
    _ = center.addObserver(forName: AVAudioSession.interruptionNotification, object: session, queue: .main) { note in
        let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
        guard raw == AVAudioSession.InterruptionType.began.rawValue else { return }
        MainActor.assumeIsolated { speaker.stop() }
    }
    _ = center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: session, queue: .main) { _ in
        MainActor.assumeIsolated {
            system.renew()
            speaker.stop()
            try? session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
        }
    }
    return speaker
}
