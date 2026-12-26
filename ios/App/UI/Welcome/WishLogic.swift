// What the wish page decides, the pure part of ui/welcome/Wish.kt.
import Foundation

/// What can be planned from a wish.
enum Goal: Equatable { case place, round, nothing }

extension Wish {
    var goal: Goal {
        destination != nil ? .place : minutes != nil || !via.isEmpty ? .round : .nothing
    }
}

/// `place` = the hit for the destination named, nil = nothing found; `stops` = the places of the numbers in `wish.via`.
struct WishReady: Equatable {
    var wish: Wish
    var place: Hit?
    var stops: [Int: Hit] = [:]
}

enum WishState: Equatable {
    case idle
    case busy
    case failed(AiError)
    case ready(WishReady)
}
