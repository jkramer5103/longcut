// Where map, data and software come from, the pages of ui/settings/SourcesPage.kt.
import SwiftUI

private func bundledPhotos() -> [PhotoCredit] {
    guard let url = Bundle.main.url(forResource: "photos", withExtension: "json"), let data = try? Data(contentsOf: url) else { return [] }
    return photoCredits(data)
}

struct SourcesPage: View {
    let model: AppModel
    @Environment(\.openURL) private var openURL
    @State private var photos: [PhotoCredit] = []

    var body: some View {
        ListPage(title: text("sources_title")) {
            regions
            ForEach(Array(SOURCE_GROUPS.enumerated()), id: \.offset) { _, group in
                PageHeader(title: text(group.title))
                ForEach(group.sources, id: \.name) { row($0) }
            }
            PageHeader(title: text("sources_photos"))
            ForEach(Array(photos.enumerated()), id: \.offset) { _, photo in photoRow(photo) }
        }
        .onAppear { photos = bundledPhotos() }
    }

    @ViewBuilder private var regions: some View {
        if !model.metas.isEmpty {
            PageHeader(title: text("sources_regions"))
            ForEach(model.metas, id: \.id) { region($0) }
        }
    }

    private func region(_ m: Meta) -> some View {
        var lines = m.attribution
        if let date = dataDate(m.osmDate) { lines.append(date) }
        return VStack(alignment: .leading, spacing: 2) {
            Text(m.name).park(.headline, 700)
            Text(lines.joined(separator: "\n")).park(.subheadline).foregroundStyle(Sign.post.color)
        }
        .textSelection(.enabled)
        .row()
    }

    private func dataDate(_ iso: String) -> String? {
        let parse = DateFormatter()
        parse.locale = Locale(identifier: "en_US_POSIX")
        parse.dateFormat = "yyyy-MM-dd"
        guard let date = parse.date(from: iso) else { return nil }
        let show = DateFormatter()
        show.locale = appLocale
        show.setLocalizedDateFormatFromTemplate("dMMMMy")
        return text("sources_date", show.string(from: date))
    }

    private func row(_ s: AboutSource) -> some View {
        LinkRow(title: s.name, detail: text(s.what)) { model.open(.source(s.name)) }
    }

    private func photoRow(_ p: PhotoCredit) -> some View {
        LinkRow(title: p.text(appLanguage), detail: text("pairs_credit", p.author, p.license), trail: "ic_open") {
            if let url = URL(string: p.source) { openURL(url) }
        }
    }
}

/// One source with its credit and its licence text.
struct SourcePage: View {
    let name: String
    @Environment(\.openURL) private var openURL
    @State private var licence: [String] = []

    private var source: AboutSource? { SOURCE_GROUPS.flatMap(\.sources).first { $0.name == name } }

    var body: some View {
        ListPage(title: name) {
            if let source { details(source) }
        }
        .onAppear {
            guard let url = source?.license?.url, let words = try? String(contentsOf: url, encoding: .utf8) else { return }
            licence = paragraphs(words)
        }
    }

    @ViewBuilder private func details(_ s: AboutSource) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(text(s.what)).park(.headline, 700)
            if !s.credit.isEmpty { Text(s.credit).park(.subheadline).textSelection(.enabled) }
        }
        .row()
        if !s.url.isEmpty {
            LinkRow(title: text("sources_web"), detail: s.url, trail: "ic_open") {
                if let url = URL(string: s.url) { openURL(url) }
            }
        }
        if let license = s.license {
            PageHeader(title: license.title)
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(Array(licence.enumerated()), id: \.offset) { _, words in
                    Text(words).park(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 16)
        }
    }
}
