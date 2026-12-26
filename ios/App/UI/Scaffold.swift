// A full page with a large title and grouped rows, the twin of ui/settings/Scaffold.kt.
// The system bar stays, so that swiping back works.
import SwiftUI

struct ListPage<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                heading
                content
            }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Sign.ink.color)
        .background(Sign.ground.color.ignoresSafeArea())
        // Named for the back button; the bar's own title would cut it, so it shows an empty one.
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
        }
    }

    /// The large title, scrolling with the page and on up to three lines.
    @ViewBuilder private var heading: some View {
        if !title.isEmpty {
            Text(title)
                .park(.largeTitle, 800)
                .lineLimit(3)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
                .padding(.bottom, 8)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

/// Above a group of rows; empty = only the gap between two groups.
struct PageHeader: View {
    let title: String
    /// 16 lines up with the text of a row, 4 with content that has no card.
    var inset: CGFloat = 16

    var body: some View {
        Text(title)
            .park(.headline, 700)
            .padding(.horizontal, inset)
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

/// A row that leads somewhere; with `detail` below the title.
struct LinkRow: View {
    var icon: String? = nil
    let title: String
    var detail: String? = nil
    /// Another sign at the end, such as "opens in the browser".
    var trail: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                if let icon { Icon(icon) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).park(.headline, 700)
                    if let detail, !detail.isEmpty { Text(detail).park(.subheadline).foregroundStyle(Sign.post.color) }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if let trail { Icon(trail, 20) }
            }
            .foregroundStyle(Sign.ink.color)
            .frame(minHeight: 48)
            .row()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A switch in a card of its own.
struct ToggleRow: View {
    let title: String
    var detail: String? = nil
    let on: Bool
    let set: (Bool) -> Void

    var body: some View {
        SwitchRow(label: title, detail: detail, on: Binding(get: { on }, set: { set($0) }))
            .padding(.horizontal, 16)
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
