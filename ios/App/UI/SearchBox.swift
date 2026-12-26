// The inline search of the home screen and of the two ends of a plan, until the search page takes over.
import SwiftUI

struct SearchBox: View {
    @Bindable var model: AppModel
    @FocusState private var typing: Bool

    var body: some View {
        VStack(spacing: 8) {
            field
            if model.seeking == .start { own }
            if !model.query.isEmpty { results }
        }
        .task(id: model.query) { await model.search() }
        .onAppear { if model.seeking != nil { typing = true } }
    }

    private var hint: String { text(model.seeking == .start ? "search_hint_start" : "search_hint") }

    private var field: some View {
        HStack {
            if model.seeking != nil {
                IconTap(icon: "ic_back", label: "close") { model.endSearch() }
            }
            TextField(hint, text: $model.query)
                .park()
                .focused($typing)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .accessibilityIdentifier("search")
            if !model.query.isEmpty {
                IconTap(icon: "ic_close", label: "search_clear") { model.query = "" }
            }
        }
        .foregroundStyle(Sign.ink.color)
        .padding(.leading, model.seeking == nil ? 14 : 0)
        .frame(minHeight: 56)
        .background {
            RoundedRectangle(cornerRadius: 12).fill(Sign.sheet.color).hardShadow()
        }
    }

    private var own: some View {
        PlainButton(action: { model.take(nil) }) {
            Icon("ic_locate")
            Text(text("search_my_location"))
        }
        .background(Sign.sheet.color, in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder private var results: some View {
        if model.metas.isEmpty {
            note("search_no_region")
        } else if model.searched && model.hits.isEmpty {
            note("search_none")
        } else if !model.hits.isEmpty {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(model.hits.enumerated()), id: \.offset) { _, hit in
                        hitRow(hit)
                        Divider()
                    }
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .background(Sign.sheet.color, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private func hitRow(_ hit: Hit) -> some View {
        Button {
            typing = false
            model.take(hit)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(hit.name).park(.headline, 700)
                let sub = [hit.area, hit.distM.map(distance) ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
                if !sub.isEmpty { Text(sub).park(.subheadline).foregroundStyle(Sign.post.color) }
            }
            .foregroundStyle(Sign.ink.color)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("hit")
    }

    private func note(_ key: String) -> some View {
        Text(text(key))
            .park()
            .foregroundStyle(Sign.ink.color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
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
