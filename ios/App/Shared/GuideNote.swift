// What the Live Activity shows. The words come ready from the app: the widget extension has no catalogue and no core.
import Foundation

struct GuideNote: Codable, Hashable, Sendable {
    /// Distance and what to do.
    var title: String
    /// What is left, or what is more urgent than that.
    var text = ""
    var icon: String
    /// The distance to the turn alone, for the Dynamic Island.
    var short = ""
    /// Of the way, in whole percent so that it does not change with every position.
    var percent = 0
    var voice = true
    var voiceLabel = ""
    var endLabel = ""
    /// Set while another way is offered.
    var takeLabel: String? = nil
}

enum GuideAction: String, Sendable { case end, voice, take }
