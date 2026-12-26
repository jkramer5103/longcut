// A full page with a large title and grouped rows, the twin of ui/settings/Scaffold.kt.
// The system bar stays, so that swiping back works.
import SwiftUI

struct ListPage<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) { content }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Sign.ink.color)
        .background(Sign.ground.color.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.large)
    }
}

/// Above a group of rows; empty = only the gap between two groups.
struct PageHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .park(.headline, 700)
            .padding(.horizontal, 16)
            .padding(.top, 22)
            .padding(.bottom, title.isEmpty ? 0 : 8)
            .accessibilityAddTraits(title.isEmpty ? [] : .isHeader)
            .accessibilityHidden(title.isEmpty)
    }
}

extension View {
    /// One row of a group.
    func row() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Sign.sheet.color, in: RoundedRectangle(cornerRadius: 12))
    }
}

/// As high as its content up to `most`, then it scrolls: large text never pushes the controls off the screen.
struct FitScroll<Content: View>: View {
    let most: CGFloat
    @ViewBuilder var content: Content
    @State private var height: CGFloat = 0

    var body: some View {
        ScrollView {
            content.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: max(0, min(height, most)))
    }
}
