// Says that a newer version is out, with its notes, the twin of ui/UpdateUi.kt.
import SwiftUI

struct UpdateAlert: ViewModifier {
    let updater: Updater
    /// Only while nothing else is going on on the map.
    let free: Bool
    @Environment(\.openURL) private var openURL

    private var shown: Binding<Bool> {
        Binding(get: { free && !updater.dismissed && updater.release != nil }, set: { if !$0 { updater.dismissed = true } })
    }

    private var title: String { text("update_available", updater.release?.version ?? "") }

    func body(content: Content) -> some View {
        content.alert(title, isPresented: shown, presenting: updater.release) { release in
            Button(text("update_open")) {
                if let url = URL(string: release.url) { openURL(url) }
            }
            Button(text("update_later"), role: .cancel) {}
        } message: { release in
            Text(release.notes)
        }
    }
}
