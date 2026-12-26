// Choose once, as later on the map, the twin of ui/welcome/Practice.kt: three plates on the post.
import SwiftUI

private func meaning(_ kind: Kind) -> String {
    switch kind {
    case .scenic: "welcome_practice_scenic"
    case .balanced: "welcome_practice_balanced"
    default: "welcome_practice_direct"
    }
}

/// `examples` nil = there is no region for real ones yet.
struct PracticeStep: View {
    let examples: [Example]?
    @State private var picked: Kind? = nil
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        WelcomeHead(title: "welcome_practice_title", words: "welcome_practice_body")
        Text(text(examples == nil ? "welcome_practice_invented" : "welcome_practice_denia")).park(.headline, 700)
        PostColumn {
            ForEach(Array((examples ?? INVENTED).enumerated()), id: \.offset) { _, example in sign(example) }
        }
        Text(text(picked.map { meaning($0) } ?? "welcome_practice_tap")).park()
    }

    private func sign(_ e: Example) -> some View {
        let on = e.kind == picked
        let facts = minutes(e.durS) + "\n" + distance(e.lenM)
        return Button { picked = e.kind } label: {
            KindPlate(kind: e.kind, on: on) {
                // Below each other at large text, else the name breaks apart.
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading) {
                        Text(text(e.kind.label)).park(.headline, 700)
                        Text(facts).park(.headline)
                    }
                } else {
                    Text(text(e.kind.label)).park(.headline, 700).frame(maxWidth: .infinity, alignment: .leading)
                    Text(facts).park(.headline)
                }
            }
        }
        .buttonStyle(PlateStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
