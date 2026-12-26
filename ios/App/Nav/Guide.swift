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
    /// The last position of the receiver, unsmoothed: beside the route it counts, not the point on the line.
    var fixed: Fix? { last?.fix }
    /// Where one looks, for the camera and the own mark, in degrees.
    private(set) var heading = 0.0
    private(set) var arrived = false
    var muted = false {
        didSet { if muted { voice.stop() } }
    }
    private let core: Core
    private let location: Location
    private let voice = Voice()
    let profile: Profile
    private var last: (fix: Fix, at: ContinuousClock.Instant)?
    private var clock: Task<Void, Never>?

    var step: Step? {
        let i = view?.step ?? 0
        return route.steps.indices.contains(i) ? route.steps[i] : nil
    }

    init?(core: Core, location: Location, route: Route, profile: Profile) {
        do { view = try core.navStart(route, profile: profile) } catch { return nil }
        self.core = core
        self.location = location
        self.route = route
        self.profile = profile
        UIApplication.shared.isIdleTimerDisabled = true
        location.guide(true)
        location.onFix = { [weak self] in self?.fix($0) }
        if let step { say(instruction(step)) }
        if let last = location.last { fix(last) }
        if profile == .car {
            clock = Task { [weak self] in
                while (try? await Task.sleep(for: .seconds(1))) != nil { self?.coast() }
            }
        }
    }

    func stop() {
        clock?.cancel()
        location.onFix = nil
        location.guide(false)
        voice.stop()
        try? core.navStop()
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
        last = (fix, .now)
        advance(fix)
    }

    /// Without GPS a car goes on by estimate, so that the turn behind the tunnel is still announced.
    private func coast() {
        guard let last, !arrived, view?.offRoute != true else { return }
        let gone = last.at.duration(to: .now)
        guard gone > .seconds(3) else { return }
        // A place outside the world: the core goes on from the last fix by itself.
        advance(Fix(at: [999, 999], acc: 0, t: last.fix.t + Int(gone / .milliseconds(1))))
    }

    private func advance(_ fix: Fix) {
        guard let next = try? core.navFix(fix) else { return }
        view = next
        if let bearing = fix.bearing, (fix.speed ?? 0) > 0.7 {
            heading = bearing
        } else if !next.offRoute {
            heading = next.bearing
        }
        for event in next.events {
            if event.e == "arrived" { arrived = true }
            if let s = spoken(event, route, profile, speed: fix.speed) { say(s) }
        }
    }
}

/// The system voice; other audio gets quieter while it speaks.
private final class Voice: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    private let synthesizer = AVSpeechSynthesizer()
    // One voice locale per language of the app.
    private let language = [
        "de": "de-DE", "es": "es-ES", "fr": "fr-FR", "it": "it-IT", "pt": "pt-PT", "nl": "nl-NL", "pl": "pl-PL",
        "tr": "tr-TR", "ca": "ca-ES",
    ][appLanguage] ?? "en-US"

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
