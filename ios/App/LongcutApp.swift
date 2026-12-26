import SwiftUI

@main
struct LongcutApp: App {
    @State private var model = AppModel()

    init() {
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
