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
