// One picture pair after the other, the twin of ui/welcome/Pictures.kt. The webp files of the Android app are bundled as they are.
import SwiftUI
import UIKit

private func bundledPairs() -> [(PhotoCredit, PhotoCredit)] {
    guard let url = Bundle.main.url(forResource: "photos", withExtension: "json"), let data = try? Data(contentsOf: url) else { return [] }
    let all = photoCredits(data)
    return stride(from: 0, to: all.count - 1, by: 2).map { (all[$0], all[$0 + 1]) }
}

private func picture(_ name: String) -> UIImage? {
    Bundle.main.path(forResource: name, ofType: "webp").flatMap { UIImage(contentsOfFile: $0) }
}

/// A tap means "rather this way". After each answer the weights go to `onWeights`.
struct TastePairs: View {
    let onWeights: ([Float]) -> Void
    @State private var pairs: [(PhotoCredit, PhotoCredit)] = []
    @State private var given: [Answer] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onAppear { if pairs.isEmpty { pairs = bundledPairs() } }
    }

    @ViewBuilder private var content: some View {
        if given.count < pairs.count {
            let pair = pairs[given.count]
            Text(text("pairs_question", given.count + 1, pairs.count)).park(.headline, 700)
            HStack(alignment: .top, spacing: 8) {
                side(pair.0, "pair.left", .left)
                side(pair.1, "pair.right", .right)
            }
            PlainButton(action: { answer(.either) }) { Text(text("pairs_either")) }
        } else if !pairs.isEmpty {
            Text(text("pairs_done")).park()
            PlainButton(action: { set([]) }) { Text(text("pairs_again")) }
        }
    }

    private func side(_ photo: PhotoCredit, _ id: String, _ choice: Answer) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Button { answer(choice) } label: {
                Color.clear
                    .aspectRatio(3 / 4, contentMode: .fit)
                    .overlay {
                        if let image = picture(photo.image) { Image(uiImage: image).resizable().scaledToFill() }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .contentShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(photo.text(appLanguage))
            .accessibilityIdentifier(id)
            Text(text("pairs_credit", photo.author, photo.license)).park(.caption1)
        }
        .frame(maxWidth: .infinity)
    }

    private func answer(_ a: Answer) { set(given + [a]) }

    private func set(_ next: [Answer]) {
        given = next
        var answers: [TastePair: Answer] = [:]
        for (pair, a) in zip(pairs, next) { answers[TastePair(left: featSet(pair.0.features), right: featSet(pair.1.features))] = a }
        onWeights(tasteWeights(answers))
    }
}
