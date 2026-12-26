// What is shown and said, the twin of nav/Phrases.kt.
import Foundation

/// Way class as in `format::Class`.
private let onto = [
    "path", "footway", "pedestrian", "steps", "track", "cycleway", "living", "service", "residential",
    "road", "road", "main", "main", "main", "ferry", "bridleway", "corridor",
]

func turnText(_ step: Step) -> String {
    if step.turn == .roundabout, step.exit > 0 { return text("guide_roundabout_exit", step.exit) }
    return text("guide_\(step.turn.rawValue)")
}

/// "onto Carrer de la Mar" or "onto the footway"; empty where the instruction stands alone.
func ontoText(_ step: Step) -> String {
    switch step.turn {
    case .stepsUp, .stepsDown, .push, .ride, .ferry, .arrive: return ""
    default: break
    }
    if !step.name.trimmingCharacters(in: .whitespaces).isEmpty { return text("guide_onto_named", step.name) }
    return onto.indices.contains(step.class) ? text("guide_onto_\(onto[step.class])") : ""
}

func instruction(_ step: Step) -> String {
    "\(turnText(step)) \(ontoText(step))".trimmingCharacters(in: .whitespaces)
}

/// "a quarter mile" sounds more natural than "0.3 miles".
private func spokenMiles(_ m: Double) -> String {
    let q = Int((m / MILE * 4).rounded())
    switch q {
    case 1: return text("guide_mile_quarter")
    case 2: return text("guide_mile_half")
    case 3: return text("guide_mile_three_quarters")
    case 4: return text("guide_mile_one")
    default: return text("guide_miles", number(m / MILE, digits: q < 12 ? 1 : 0))
    }
}

private func inDistance(_ m: Double, _ rest: String) -> String {
    if let s = smallImperial(appLocale) {
        if m < MILE / 4 { return text(s.feet ? "guide_say_in_ft" : "guide_say_in_yd", small(m, s.unit), rest) }
        return text("guide_say_in_mi", spokenMiles(m), rest)
    }
    let v = spokenMeters(m)
    if v < 1000 { return text("guide_say_in_m", v, rest) }
    return text("guide_say_in_km", number(m / 1000, digits: 1), rest)
}

/// The turn announcement, cut down by `wording`.
private func turnSentence(_ steps: [Step], _ k: Int, _ profile: Profile, now: Bool, speed: Double?) -> String {
    let w = wording(profile, steps, k, now: now, speed: speed)
    let step = steps[k]
    let first = w.exit.map { text("guide_say_exit", $0) } ?? (w.onto ? instruction(step) : turnText(step))
    return w.then.map { text("guide_say_then", first, turnText($0)) } ?? first
}

/// The sentence for one event of `nav_fix`; nil = stay quiet.
func spoken(_ event: NavEvent, _ route: Route, _ profile: Profile, speed: Double?) -> String? {
    switch event.e {
    case "turn":
        guard let k = event.step, route.steps.indices.contains(k) else { return nil }
        let m = event.distM ?? 0, last = (event.stage ?? 0) >= 2
        // The destination is reported by `arrived`; here only the announcement ahead.
        if route.steps[k].turn == .arrive { return last ? nil : inDistance(m, text("guide_arrive")) }
        if last { return text("guide_say_now", turnSentence(route.steps, k, profile, now: true, speed: speed)) }
        return inDistance(m, turnSentence(route.steps, k, profile, now: false, speed: speed))
    case "poi":
        guard let i = event.idx, route.pois.indices.contains(i), !route.pois[i].name.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return inDistance(event.distM ?? 0, route.pois[i].name)
    case "off_route": return text("guide_say_off")
    case "back_on_route": return text("guide_say_back")
    case "weak_gps": return text("guide_weak_gps")
    case "arrived": return text("guide_say_arrived")
    default: return nil
    }
}

/// The spoken camera warning; `near` is the second, short one.
func cameraSentence(near: Bool, _ m: Double, _ limitKmh: Int, speeding: Bool) -> String {
    let base: String
    if near {
        base = text("drive_say_camera_now")
    } else if smallImperial(appLocale) != nil {
        base = inDistance(m, text("drive_camera") + (limitKmh > 0 ? ", \(text("drive_limit")) \(shown(limitKmh))" : ""))
    } else if limitKmh > 0 {
        base = text("drive_say_camera_limit", spokenMeters(m), shown(limitKmh))
    } else {
        base = text("drive_say_camera", spokenMeters(m))
    }
    return speeding ? "\(base) \(text("drive_say_slow"))" : base
}

/// Only words of our own: texts of traffic messages come from foreign sources and are never read aloud.
func offerSentence(_ o: Offer) -> String {
    o.closed ? text("drive_offer_closed") : text("drive_offer_jam", o.savedS / 60)
}
