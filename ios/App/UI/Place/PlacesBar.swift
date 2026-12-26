// Under the map with the places of a category on it: back to the list, or away with them. `PlacesBar` of ui/place/Nearby.kt.
import SwiftUI

struct PlacesBar: View {
    let model: AppModel

    var body: some View {
        VStack {
            Spacer(minLength: 0)
            HStack(spacing: 12) {
                PlainButton(filled: true, action: { model.open(.search()) }) {
                    Text(text("places_list", model.mapPlaces.count)).frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("places.list")
                PlainButton(filled: true, action: { model.closePlaces() }) {
                    Text(text("close")).frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("places.close")
            }
            .padding(12)
            .frame(maxWidth: 600)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { model.mapInset = MapInset(bottom: $0) }
        }
    }
}
