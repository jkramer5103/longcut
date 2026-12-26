// Guidance: fixes go into `nav_fix`, what comes back is shown and spoken.
import AVFoundation
import CoreLocation
import Observation
import UIKit

@MainActor @Observable
final class Guide {
    let route: Route
    /// nil until the first fix: the core has nothing to say before.
    private(set) var view: NavView?
    private(set) var arrived = false
    var muted = false {
        didSet { if muted { voice.stop() } }
    }
    private let core: Core
    private let location: Location
    private let voice = Voice()

    var step: Step? {
        let i = view?.step ?? 0
        return route.steps.indices.contains(i) ? route.steps[i] : nil
    }

    init?(core: Core, location: Location, route: Route, profile: Profile) {
        do { view = try core.ask("nav_start", NavStart(route: route, profile: profile)) } catch { return nil }
        self.core = core
        self.location = location
        self.route = route
        UIApplication.shared.isIdleTimerDisabled = true
        location.guide(true)
        location.onFix = { [weak self] in self?.fix($0) }
        if let step { say(instruction(step)) }
        if let last = location.last { fix(last) }
    }

    func stop() {
        location.onFix = nil
        location.guide(false)
        voice.stop()
        let _: Nothing? = try? core.ask("nav_stop", Nothing())
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func say(_ s: String) {
        if !muted { voice.say(s) }
    }

    private func fix(_ l: CLLocation) {
        guard l.horizontalAccuracy >= 0, !arrived else { return }
        let fix = Fix(
            at: [l.coordinate.latitude, l.coordinate.longitude],
            acc: l.horizontalAccuracy,
            t: Int(l.timestamp.timeIntervalSince1970 * 1000),
            speed: l.speed >= 0 ? l.speed : nil,
            bearing: l.course >= 0 ? l.course : nil
        )
        guard let next: NavView = try? core.ask("nav_fix", fix) else { return }
        view = next
        for event in next.events {
            if event.e == "arrived" { arrived = true }
            if let s = sentence(event, route) { say(s) }
        }
    }
}

/// The system voice; other audio gets quieter while it speaks.
private final class Voice: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    private let synthesizer = AVSpeechSynthesizer()
    private let language = Bundle.main.preferredLocalizations.first == "de" ? "de-DE" : "en-US"

    override init() {
        super.init()
        synthesizer.delegate = self
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
    }

    func say(_ s: String) {
        try? AVAudioSession.sharedInstance().setActive(true)
        let utterance = AVSpeechUtterance(string: s)
        utterance.voice = AVSpeechSynthesisVoice(language: language)
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        release()
    }

    private func release() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        if !synthesizer.isSpeaking { release() }
    }
}
