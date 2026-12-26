import SwiftUI

@main
struct LongcutApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView(model: model).tint(Sign.ink.color)
        }
    }
}
