import SwiftUI

@main
struct LongcutApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model: AppModel

    init() {
        let model = AppModel()
        _model = State(initialValue: model)
        CrashLog.shared.keep { model.crashFound() }
        // Also when iOS starts the app for a button of the Live Activity.
        GuideIntent.handler = { model.guideAction($0) }
    }

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
                .tint(Sign.ink.color)
                .preferredColorScheme(scheme)
        }
    }

    /// The chosen appearance for the whole app; nil follows the phone.
    private var scheme: ColorScheme? {
        switch model.store.settings.appearance {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    /// iOS woke the app because a region download has news. The session exists already: the model made it.
    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        if identifier == BackgroundTransport.identifier {
            BackgroundTransport.woken = completionHandler
        } else {
            completionHandler()
        }
    }
}
