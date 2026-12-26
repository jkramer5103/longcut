// What is shown and said; wording shared with nav/Phrases.kt of the Android app.
import Foundation

/// A text of Localizable.xcstrings with its arguments.
func text(_ key: String, _ args: CVarArg...) -> String {
    let format = NSLocalizedString(key, comment: "")
    return args.isEmpty ? format : String(format: format, locale: .current, arguments: args)
}

// shortcut: metric only; Android also speaks miles.
func distance(_ m: Double) -> String {
    if m < 1000 { return text("unit_m", String(Int((m / 10).rounded()) * 10)) }
    return text("unit_km", (m / 1000).formatted(.number.precision(.fractionLength(m < 10_000 ? 1 : 0))))
}

func duration(_ s: Double) -> String {
    let min = max(1, Int((s / 60).rounded()))
    if min < 60 { return text("unit_min", min) }
    return min % 60 == 0 ? text("unit_h", min / 60) : text("unit_h_min", min / 60, min % 60)
}

/// Way class as in `format::Class`.
private let onto = [
    "path", "footway", "pedestrian", "steps", "track", "cycleway", "living", "service", "residential",
    "road", "road", "main", "main", "main", "ferry", "bridleway", "corridor",
]

func turnText(_ step: Step) -> String {
    if step.turn == .roundabout, step.exit > 0 { return text("guide_roundabout_exit", step.exit) }
    return text("guide_\(step.turn.rawValue)")
}

func instruction(_ step: Step) -> String {
    switch step.turn {
    case .stepsUp, .stepsDown, .push, .ride, .ferry, .arrive: return turnText(step)
    default: break
    }
    let way = !step.name.isEmpty ? text("guide_onto_named", step.name)
        : onto.indices.contains(step.class) ? text("guide_onto_\(onto[step.class])") : ""
    return "\(turnText(step)) \(way)".trimmingCharacters(in: .whitespaces)
}

/// The sentence for one event of `nav_fix`; nil = stay quiet.
func sentence(_ event: NavEvent, _ route: Route) -> String? {
    switch event.e {
    case "turn":
        guard let k = event.step, route.steps.indices.contains(k) else { return nil }
        if event.stage == 2 { return text("guide_say_now", instruction(route.steps[k])) }
        let m = event.distM ?? 0
        if m < 1000 { return text("guide_say_in_m", Int((m / 10).rounded()) * 10, instruction(route.steps[k])) }
        return text("guide_say_in_km", (m / 1000).formatted(.number.precision(.fractionLength(1))), instruction(route.steps[k]))
    case "poi":
        guard let i = event.idx, route.pois.indices.contains(i), !route.pois[i].name.isEmpty else { return nil }
        return text("guide_poi_in", route.pois[i].name)
    case "off_route": return text("guide_say_off")
    case "back_on_route": return text("guide_say_back")
    case "weak_gps": return text("guide_weak_gps")
    case "arrived": return text("guide_say_arrived")
    default: return nil
    }
}
