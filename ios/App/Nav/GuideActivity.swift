// The Live Activity on the lock screen and in the Dynamic Island, in place of the Android notification.
import ActivityKit
import Foundation

@MainActor final class GuideActivity {
    private var activity: Activity<GuideAttributes>?
    private var shown: GuideNote?
    /// Updates in the order they were made.
    private var pending: Task<Void, Never>?

    /// What an earlier run of the app left behind goes.
    init() {
        let old = Activity<GuideAttributes>.activities
        pending = Task {
            for a in old { await a.end(nil, dismissalPolicy: .immediate) }
        }
    }

    func show(_ state: GuideState?) {
        guard let state else { return end() }
        let note = guideNote(state, now: unixMs())
        if activity == nil {
            // Denied, or stripped by a sideloading tool: guidance goes on without it. A request refused in the
            // background (guidance started from the car) is made again with a later state.
            guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
            activity = try? Activity.request(attributes: GuideAttributes(), content: ActivityContent(state: note, staleDate: nil), pushType: nil)
            shown = note
            return
        }
        guard let activity, note != shown else { return }
        shown = note
        let before = pending
        pending = Task {
            await before?.value
            await activity.update(ActivityContent(state: note, staleDate: nil))
        }
    }

    private func end() {
        shown = nil
        guard let ending = activity else { return }
        activity = nil
        let before = pending
        pending = Task {
            await before?.value
            await ending.end(nil, dismissalPolicy: .immediate)
        }
    }
}
