// What the picture pairs say about one's taste, the twin of ui/welcome/TastePairs.kt.
import Foundation

/// One picture pair of photos.json, reduced to its features (`Feat`).
struct TastePair: Hashable {
    let left: Set<Int>
    let right: Set<Int>
}

enum Answer: CaseIterable { case left, right, either }

/// Names as `feat::NAMES` in the core.
private let FEAT_NAMES = ["sea", "water", "green", "forest", "historic", "view", "quiet", "tree_shade", "canyon", "lively", "remote", "ugly"]

func featSet(_ names: [String]) -> Set<Int> { Set(names.compactMap { FEAT_NAMES.firstIndex(of: $0) }) }

/// Weight per feature in −1..1: the mean over all answered pairs in which only one side has the feature.
/// "Both are fine" counts as 0 and so damps a single other answer.
func tasteWeights(_ answers: [TastePair: Answer]) -> [Float] {
    (0..<Feat.count).map { f -> Float in
        let votes: [Float] = answers.compactMap { pair, answer -> Float? in
            let onLeft = pair.left.contains(f)
            if onLeft == pair.right.contains(f) { return nil }
            if answer == .either { return 0 }
            return (answer == .left) == onLeft ? 1 : -1
        }
        return votes.isEmpty ? 0 : votes.reduce(0, +) / Float(votes.count)
    }
}
