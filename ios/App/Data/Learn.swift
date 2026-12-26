// The twin of data/Learn.kt: what a rated way says about one's taste.
import Foundation

/// Shorter ways say too little about taste.
let LEARN_MIN_M = 300.0
private let MAX_STEP: Float = 0.08
private let LIMIT: Float = 0.5

// shortcut: estimated neutral values instead of measured means per region; replace once the packer gives means.
/// Presence features are mostly near 0; quiet and street canyon are scaled around the middle.
private let NEUTRAL: [Float] = (0..<Feat.count).map { $0 == Feat.quiet || $0 == Feat.canyon ? 0.5 : 0.25 }

/// Weights after the answer on `walk`; unchanged without one.
func learn(_ learned: [Float], _ walk: Walk) -> [Float] { shift(learned, walk, 1) }

/// Takes the previous answer on `walk` back before a new one is learnt.
func forget(_ learned: [Float], _ walk: Walk) -> [Float] { shift(learned, walk, -1) }

private func shift(_ learned: [Float], _ walk: Walk, _ dir: Float) -> [Float] {
    guard let liked = walk.liked, !walk.shared, walk.walkedM >= LEARN_MIN_M,
          let mean = walkedFeatures(walk.route, walk.arrived ? .greatestFiniteMagnitude : walk.walkedM) else { return learned }
    let sign = liked ? dir : -dir
    return (0..<Feat.count).map { f in
        // Ugly is never rewarded, even if the way as a whole pleased.
        let step: Float = f == Feat.ugly && liked ? 0 : min(max((mean[f] - NEUTRAL[f]) * 0.2, 0), MAX_STEP)
        let old = f < learned.count ? learned[f] : 0
        return min(max(old + sign * step, -LIMIT), f == Feat.ugly ? 0 : LIMIT)
    }
}

/// Time-weighted mean 0..1 per feature over the first `upToM` metres.
private func walkedFeatures(_ route: Route, _ upToM: Double) -> [Float]? {
    var sum = [Float](repeating: 0, count: Feat.count)
    var time = 0.0
    var left = upToM
    for s in route.segs {
        if left <= 0 { break }
        let t = s.lenM > left ? s.durS * left / s.lenM : s.durS
        left -= s.lenM
        for f in 0..<Feat.count { sum[f] += Float(Double(f < s.f.count ? s.f[f] : 0) / 255 * t) }
        time += t
    }
    if time <= 0 { return nil }
    return sum.map { $0 / Float(time) }
}
