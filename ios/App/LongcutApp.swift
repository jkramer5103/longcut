import SwiftUI

@main
struct LongcutApp: App {
    @State private var model: AppModel

    init() {
        let model = AppModel()
        _model = State(initialValue: model)
        // Also when iOS starts the app for a button of the Live Activity.
        GuideIntent.handler = { model.guideAction($0) }
        // The titles of full pages in our type.
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: parkFont(.largeTitle, 800)]
        bar.titleTextAttributes = [.font: parkFont(.headline, 700)]
    }

    var body: some Scene {
        WindowGroup {
            RootView(model: model).tint(Sign.ink.color)
        }
    }
}
