// What a turn announcement names, the twin of nav/SpeechRules.kt. When it comes is up to the core.
import Foundation

struct Wording: Equatable {
    /// Motorways only: the exit number replaces the whole instruction.
    var exit: String? = nil
    /// Add the street name or, for nameless ways, the kind of way.
    var onto = false
    /// Follows so closely that it belongs into the same sentence.
    var then: Step? = nil
}

/// `format::Class::Motorway`.
private let motorway = 17
/// Classes in which a car needs street names: pedestrian zone up to main road, without country roads.
private let town: Set<Int> = [2, 6, 7, 8, 10, 11, 12]
/// Faster than this one is no longer between houses (60 km/h).
private let townSpeed = 16.7
private let closeM = 35.0
private let closeS = 8.0

/// Places where "left" or "right" alone is not enough.
private let unclear: Set<Turn> = [.depart, .straight, .slightLeft, .slightRight]

extension NavEvent {
    /// Still said when only warnings and the arrival are wanted.
    var warns: Bool { e == "off_route" || e == "weak_gps" || e == "arrived" }
}

/// `speed` in m/s, nil = unknown.
func wording(_ profile: Profile, _ steps: [Step], _ k: Int, now: Bool, speed: Double?) -> Wording {
    let step = steps[k]
    let next = steps.indices.contains(k + 1) ? steps[k + 1] : nil
    let then = next.flatMap { n in n.turn != .arrive && n.m - step.m <= max(closeM, (speed ?? 0) * closeS) ? n : nil }
    // `class` is the way after: who leaves a motorway was on it before.
    if step.class == motorway || (k > 0 && steps[k - 1].class == motorway) {
        let ref = step.exitRef?.trimmingCharacters(in: .whitespaces)
        return Wording(exit: ref?.isEmpty == false ? ref : nil, then: then)
    }
    let helps = switch profile {
    case .car: !now && town.contains(step.class) && (speed ?? 0) <= townSpeed
    case .foot: unclear.contains(step.turn)
    case .bike, .scooter: false
    }
    return Wording(onto: step.name.trimmingCharacters(in: .whitespaces).isEmpty || helps, then: then)
}
