// Regions: what is on the phone, what the catalogue offers.
import SwiftUI

struct RegionsView: View {
    let store: RegionStore
    @Environment(\.dismiss) var dismiss
    @State var doomed: Installed?

    var body: some View {
        ListPage(title: text("region_title")) {
            if !store.installed.isEmpty {
                PageHeader(title: text("region_installed"))
                ForEach(store.installed) { installed($0).row() }
            }
            PageHeader(title: "")
            catalogue
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(text("close")) { dismiss() }.accessibilityIdentifier("close")
            }
        }
        .confirmationDialog(text("region_delete_title", doomed?.info.label ?? ""), isPresented: Binding(
            get: { doomed != nil }, set: { if !$0 { doomed = nil } }
        ), titleVisibility: .visible) {
            Button(text("delete"), role: .destructive) { if let doomed { store.delete(doomed.id) } }
            Button(text("cancel"), role: .cancel) {}
        } message: {
            Text(text("region_delete_text", size(doomed?.info.size ?? 0)))
        }
    }

    @ViewBuilder private var catalogue: some View {
        if let offers = store.offers {
            if offers.isEmpty { Text(text("region_none_offered")).park().row() }
            ForEach(offers.filter(isNews), id: \.id) { offer($0).row() }
        } else if store.asking {
            HStack(spacing: 12) { Waiting(); Text(text("region_asking")).park() }.row()
        } else {
            VStack(alignment: .leading, spacing: 8) {
                PlainButton(action: { store.refresh() }) { Text(text("region_ask")) }
                    .accessibilityIdentifier("catalog.load")
                Text(text("region_ask_why")).park(.footnote).foregroundStyle(Sign.post.color)
            }
            .row()
        }
        if let error = store.listError {
            Text(text(error == .net ? "region_unreachable" : error.rawValue)).park().foregroundStyle(Sign.rowan.color).row()
        }
    }

    /// Not installed yet, or installed with other files.
    private func isNews(_ offer: RegionInfo) -> Bool {
        store.installed.first { $0.id == offer.id }?.info.files != offer.files
    }

    private func size(_ bytes: Int64) -> String { bytes.formatted(.byteCount(style: .file)) }

    private func installed(_ region: Installed) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(region.info.label).park(.headline, 700)
                Text(size(region.info.size)).park(.subheadline)
                if let date = region.info.osmDate { Text(text("region_date", date)).park(.footnote).foregroundStyle(Sign.post.color) }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("installed.\(region.id)")
            Spacer()
            IconTap(icon: "ic_delete", label: "delete", tint: Sign.rowan) { doomed = region }
                .accessibilityIdentifier("delete.\(region.id)")
        }
    }

    @ViewBuilder private func offer(_ offer: RegionInfo) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(offer.label).park(.headline, 700)
                    if offer.size > 0 { Text(size(offer.size)).park(.subheadline).foregroundStyle(Sign.post.color) }
                }
                Spacer()
                if store.progress[offer.id] != nil {
                    IconTap(icon: "ic_stop", label: "region_stop") { store.stop(offer.id) }
                } else if offer.format <= Catalog.graphFormat {
                    PlainButton(action: { store.download(offer) }) {
                        Text(text(store.installed.contains { $0.id == offer.id } ? "region_update" : "region_load"))
                    }
                    .accessibilityIdentifier("download.\(offer.id)")
                }
            }
            if let done = store.progress[offer.id] {
                Bar(progress: Double(done) / Double(max(offer.size, 1)))
                    .accessibilityLabel(text("region_progress_desc", offer.label))
                Text(done >= offer.size ? text("region_checking") : text("region_progress", size(done), size(offer.size))).park(.footnote)
            }
            if offer.format > Catalog.graphFormat { Text(text("region_needs_app")).park(.footnote) }
            if let error = store.failed[offer.id] { Text(text(error.rawValue)).park(.footnote).foregroundStyle(Sign.rowan.color) }
        }
    }
}
