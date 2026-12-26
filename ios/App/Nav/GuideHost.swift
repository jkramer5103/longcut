// The part of GuideService.kt that needs the phone: GPS in the background, the clock, the screen.
import CoreLocation
import UIKit

@MainActor final class GuideHost: GuidePlatform {
    private let location: Location
    let announcer: any Announcing
    private var clock: Task<Void, Never>?

    init(location: Location, store: Store) {
        self.location = location
        announcer = Announcer { store.settings }
    }

    var canLocate: Bool { location.precise }

    func begin(_ profile: Profile, fix: @escaping @MainActor (Fix) -> Void, tick: @escaping @MainActor () -> Void) {
        UIApplication.shared.isIdleTimerDisabled = true
        location.onFix = { if let f = $0.fix { fix(f) } }
        location.guide(profile)
        // The last known position; guidance drops it when it is old.
        if let f = location.last?.fix { fix(f) }
        clock = Task {
            while (try? await Task.sleep(for: .seconds(1))) != nil { tick() }
        }
    }

    func end() {
        clock?.cancel()
        location.onFix = nil
        location.guide(nil)
        UIApplication.shared.isIdleTimerDisabled = false
    }
}
