// The twin of nav/GuideLogic.kt; so far only what the announcements need.
import Foundation

func spokenMeters(_ m: Double) -> Int {
    m < 200 ? max(1, Int((m / 10).rounded())) * 10 : Int((m / 50).rounded()) * 50
}
