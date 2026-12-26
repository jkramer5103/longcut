// The buttons of the Live Activity. iOS runs a LiveActivityIntent in the app's process; the widget only names it.
import AppIntents

struct GuideIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "guide_end"
    static var isDiscoverable = false
    /// Set by the app at its start.
    @MainActor static var handler: ((GuideAction) -> Void)?

    @Parameter(title: "Action") var action: String

    init() {}

    init(_ action: GuideAction) { self.action = action.rawValue }

    func perform() async throws -> some IntentResult {
        let asked = GuideAction(rawValue: action)
        await MainActor.run {
            if let asked { GuideIntent.handler?(asked) }
        }
        return .result()
    }
}
