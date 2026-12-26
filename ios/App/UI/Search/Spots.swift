// Saving places: home, work, school and favourites, the dialogs of ui/search/Spots.kt.
import SwiftUI

extension Spot {
    var label: String { "spot_\(rawValue)" }
    /// Words the search finds the place by, besides its name.
    var words: String { "spot_\(rawValue)_words" }
    var icon: String { "ic_\(rawValue)" }
}

/// Saves a place under an own name; a saved one is renamed or deleted.
struct FavouriteDialog: ViewModifier {
    let model: AppModel
    let hit: Hit?
    @Binding var open: Bool
    @State private var typed = ""

    private var saved: Hit? { model.store.favourites.first { $0.at == hit?.at } }

    func body(content: Content) -> some View {
        content
            .onChange(of: open) { _, now in
                if now { typed = saved?.name ?? hit?.name ?? "" }
            }
            .onChange(of: typed) { _, now in
                if now.count > 40 { typed = String(now.prefix(40)) }
            }
            .alert(text("fav_save"), isPresented: $open) {
                TextField(text("fav_name"), text: $typed)
                Button(text("fav_ok")) { save() }
                if saved != nil {
                    Button(text("delete"), role: .destructive) {
                        if let hit { model.store.setFavourite(hit.at, nil) }
                    }
                }
                Button(text("cancel"), role: .cancel) {}
            }
    }

    private func save() {
        let name = typed.trimmingCharacters(in: .whitespaces)
        guard var kept = hit, !name.isEmpty else { return }
        kept.name = name
        model.store.setFavourite(kept.at, kept)
    }
}
