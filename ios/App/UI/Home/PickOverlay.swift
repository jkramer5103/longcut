// A saved place is chosen on the map, the twin of ui/home/PickOverlay.kt: tap a building, then save.
import SwiftUI

struct PickOverlay: View {
    let model: AppModel
    let spot: Spot
    /// What will be saved is shown first.
    @State private var chosen: Hit? = nil

    var body: some View {
        VStack {
            board(Text(text("pick_hint", text(spot.label))).park(.headline, 700).frame(maxWidth: .infinity, alignment: .leading).padding(16))
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { model.mapInset.top = $0 }
            Spacer(minLength: 0)
            board(card.padding(8))
                // Above the credit of the map.
                .padding(.bottom, 40)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { model.mapInset.bottom = $0 }
        }
        .frame(maxWidth: 600)
        .padding(12)
        .foregroundStyle(Sign.ink.color)
        .task(id: model.picked?.at) {
            chosen = nil
            if let at = model.picked?.at { chosen = await model.address(at) }
        }
    }

    private func board(_ content: some View) -> some View {
        content.background {
            RoundedRectangle(cornerRadius: 14).fill(Sign.sheet.color).hardShadow()
        }
    }

    private var card: some View {
        VStack(alignment: .trailing, spacing: 8) {
            if let chosen, model.picked != nil {
                VStack(alignment: .leading, spacing: 2) {
                    Text(chosen.name).park(.headline, 700)
                    if !chosen.area.isEmpty { Text(chosen.area).park(.subheadline) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .accessibilityElement(children: .combine)
            }
            HStack(spacing: 8) {
                PlainButton(action: { model.endPick() }) { Text(text("cancel")) }
                PlainButton(filled: true, action: { Task { await model.savePick() } }) { Text(text("pick_save")) }
                    .disabled(model.picked == nil)
                    .accessibilityIdentifier("pick.save")
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}
