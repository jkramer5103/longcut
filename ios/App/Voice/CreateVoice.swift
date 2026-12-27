// The twin of voice/CreateVoice.kt: the audio session around the voices.
import AVFoundation
import CallKit
import UIKit

/// The natural voice where the model is loaded and ready in time, else the system's. Lives as long as the app.
@MainActor func createVoice(_ settings: @escaping () -> Settings) -> any Voice {
    let session = AVAudioSession.sharedInstance()
    // Other audio gets quieter, spoken audio pauses while we speak.
    try? session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
    let calls = CXCallObserver()
    let gender = { settings().gender }
    let volume: () -> Float = { settings().volume == .soft ? 0.4 : 1 }
    // Louder than full volume only through our own player, see Voice/Playback.swift.
    let loud = { settings().volume == .loud }
    let system = SystemTts(gender: gender, gain: volume, loud: loud)
    let neural = Supertonic(root: VoiceModel.root, gender: gender, gain: volume, loud: loud)
    let speaker = Speaker(
        system: system,
        neural: neural,
        duck: { on in try? session.setActive(on, options: on ? [] : .notifyOthersOnDeactivation) },
        // During a call (VoIP too) only if wanted; iOS may still refuse to activate the audio.
        allowed: { settings().speakInCalls || !calls.calls.contains { !$0.hasEnded } }
    )
    let center = NotificationCenter.default
    // The model takes a few hundred MB; the next line loads it again.
    _ = center.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { _ in
        MainActor.assumeIsolated { neural.trim() }
    }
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
