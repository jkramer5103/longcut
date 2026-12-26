// Regions: what is on the phone, what the catalogue offers, and asking for more: ui/regions/Regions.kt.
import SwiftUI
import UniformTypeIdentifiers

/// A `.longcut` file from the Files app or the picker; its access is only on loan.
@MainActor func importRegionFile(_ model: AppModel, _ url: URL) {
    let scoped = url.startAccessingSecurityScopedResource()
    model.regions.importFile(url) {
        if scoped { url.stopAccessingSecurityScopedResource() }
        // "Open in" leaves a copy behind.
        if url.path.contains("/Documents/Inbox/") { try? FileManager.default.removeItem(at: url) }
    }
}

private func fileSize(_ bytes: Int64) -> String { bytes.formatted(.byteCount(style: .file)) }

private func day(_ iso: String) -> String? {
    let read = DateFormatter()
    read.locale = Locale(identifier: "en_US_POSIX")
    read.dateFormat = "yyyy-MM-dd"
    guard let date = read.date(from: iso) else { return nil }
    let show = DateFormatter()
    show.locale = appLocale
    show.dateStyle = .medium
    return show.string(from: date)
}

struct RegionsPage: View {
    let model: AppModel
    @State private var town = ""

    private var store: RegionStore { model.regions }

    /// The position, when neither a loaded region nor the catalogue covers it.
    private var missingHere: LatLon? {
        guard let at = model.location.at, store.catalog == .ok, !model.metas.contains(where: { $0.covers(at) }),
              let near = placeRequest(at).at, !store.offers.contains(where: { $0.covers(near) }) else { return nil }
        return at
    }

    var body: some View {
        ListPage(title: text("region_title")) {
            RegionList(model: model)
            PageHeader(title: text("region_missing"), inset: 4)
            missing
        }
        .onAppear {
            // Who has looked before sees what has been added since: the list is asked again on every visit.
            if store.catalog == .ok { store.refresh() }
            if town.isEmpty { town = model.openAsked.compactMap(\.q).first ?? "" }
        }
    }

    private var missing: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField(text("region_missing_town"), text: $town)
                .park()
                .textInputAutocapitalization(.words)
                .padding(14)
                .background(Sign.sheet.color, in: RoundedRectangle(cornerRadius: 12))
                .onChange(of: town) { if town.count > 80 { town = String(town.prefix(80)) } }
                .accessibilityIdentifier("region.town")
            Text(text("region_request_why")).park(.footnote).foregroundStyle(Sign.post.color)
            AskButton(model: model, request: townRequest(town), label: "region_request")
            if let here = missingHere { AskButton(model: model, request: placeRequest(here), label: "region_request_here") }
        }
        .padding(.horizontal, 4)
    }
}

/// The regions, the catalogue and the import; also a step of the welcome.
struct RegionList: View {
    let model: AppModel
    @State private var doomed: RegionRow? = nil
    @State private var picking = false

    private var store: RegionStore { model.regions }

    private var rows: [RegionRow] {
        regionRows(model.metas, sizeOf: { store.sizes[$0] ?? 0 }, offers: store.offers, loads: store.loads,
                   at: model.location.at, country: Locale.current.region?.identifier ?? "",
                   changed: { store.outdated($0) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            regions
            catalogue
            importing
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [UTType.data]) { (result: Result<URL, Error>) in
            if case .success(let url) = result { importRegionFile(model, url) }
        }
        .confirmationDialog(text("region_delete_title", doomed?.name ?? ""), isPresented: confirming, titleVisibility: .visible) {
            Button(text("delete"), role: .destructive) { if let doomed { store.delete(doomed.id) } }
            Button(text("cancel"), role: .cancel) {}
        } message: {
            Text(text("region_delete_text", fileSize(doomed?.size ?? 0)))
        }
    }

    private var confirming: Binding<Bool> {
        Binding(get: { doomed != nil }, set: { if !$0 { doomed = nil } })
    }

    @ViewBuilder private var regions: some View {
        let shown = rows
        if !shown.isEmpty {
            VStack(spacing: 0) {
                ForEach(shown) { row in
                    Divider()
                    RegionRowView(row: row, store: store, toMap: { toMap(row) }, delete: { doomed = row })
                }
                Divider()
            }
        }
    }

    private func toMap(_ row: RegionRow) {
        guard let middle = row.middle else { return }
        model.toMap(row.here ? model.location.at ?? middle : middle)
    }

    @ViewBuilder private var catalogue: some View {
        switch store.catalog {
        case .idle:
            VStack(alignment: .leading, spacing: 8) {
                PlainButton(filled: true, action: { store.refresh() }) {
                    Icon("ic_download", 20)
                    Text(text("region_ask"))
                }
                .accessibilityIdentifier("catalog.load")
                Text(text("region_ask_why")).park(.footnote).foregroundStyle(Sign.post.color)
            }
        case .loading:
            HStack(spacing: 12) {
                Waiting()
                Text(text("region_asking")).park().foregroundStyle(Sign.post.color)
            }
        case .offline: trouble("region_unreachable")
        case .broken: trouble("region_list_broken")
        case .newer: trouble("region_list_newer")
        case .ok:
            if rows.isEmpty { Text(text("region_none_offered")).park().foregroundStyle(Sign.post.color) }
        }
    }

    private func trouble(_ key: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text(key)).park()
            PlainButton(action: { store.refresh() }) { Text(text("retry")) }
        }
    }

    private var importing: some View {
        VStack(alignment: .leading, spacing: 8) {
            PlainButton(action: { picking = true }) {
                Icon("ic_import_file", 20)
                Text(text("region_import"))
            }
            .disabled(store.importing)
            .accessibilityIdentifier("region.import")
            if store.importing {
                Text(text("region_importing")).park()
                Bar()
            }
            if let error = store.importError {
                let key = error == .space ? "region_err_space" : error == .newer ? "region_needs_app" : "region_err_import"
                Text(text(key)).park().foregroundStyle(Sign.rowan.color)
            }
        }
    }
}

/// The button, or after it arrived the answer; `request` nil while nothing usable is typed.
struct AskButton: View {
    let model: AppModel
    let request: MapRequest?
    let label: String

    var body: some View {
        if let request, model.openAsked.has(request) {
            Text(text("region_requested")).park(.headline, 600).padding(.horizontal, 4)
        } else {
            PlainButton(filled: true, action: { if let request { model.askForMap(request) } }) {
                Text(text(request != nil && model.asking == request ? "report_sending" : label)).frame(maxWidth: .infinity)
            }
            .disabled(request == nil || model.asking != nil)
            if let request, model.askFailed == request {
                Text(text("region_request_failed")).park(.headline, 600).foregroundStyle(Sign.rowan.color).padding(.horizontal, 4)
            }
        }
    }
}

private struct RegionRowView: View {
    let row: RegionRow
    let store: RegionStore
    let toMap: () -> Void
    let delete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            about
            if let load = row.load { progress(load) }
            if row.needsApp { Text(text("region_needs_app")).park(.footnote) }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { buttons }
                VStack(alignment: .leading, spacing: 8) { buttons }
            }
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 16)
        .padding(.horizontal, 4)
    }

    @ViewBuilder private var about: some View {
        let block = VStack(alignment: .leading, spacing: 4) {
            Text(row.name).park(.title3, 750)
            if row.here { Text(text("region_here")).park(.headline, 600).foregroundStyle(Sign.water.color) }
            if let date = day(row.date) { Text(text("region_date", date)).park(.footnote) }
            if let line { Text(line).park(.footnote) }
        }
        .accessibilityElement(children: .combine)
        if row.installed {
            block.accessibilityIdentifier("installed.\(row.id)")
        } else {
            block
        }
    }

    private var line: String? {
        let size: String? = row.size > 0 ? fileSize(row.size) : nil
        if !row.installed { return size }
        return size.map { text("region_installed_size", $0) } ?? text("region_installed")
    }

    @ViewBuilder private func progress(_ load: Load) -> some View {
        Bar(progress: load.total > 0 ? Double(load.done) / Double(load.total) : 0)
            .padding(.vertical, 4)
            .accessibilityLabel(text("region_progress_desc", row.name))
        if load.running && load.total > 0 && load.done >= load.total {
            Text(text("region_checking")).park(.footnote)
        } else {
            Text(text(load.running ? "region_progress" : "region_paused", fileSize(load.done), fileSize(load.total))).park(.footnote)
        }
        if let error = load.error { Text(text(error.rawValue)).park(.footnote).foregroundStyle(Sign.rowan.color) }
    }

    @ViewBuilder private var buttons: some View {
        if row.load?.running == true {
            PlainButton(action: { store.pause(row.id) }) { label("ic_pause", "region_pause") }
                .accessibilityLabel(spoken("region_pause"))
        } else if row.load != nil {
            PlainButton(filled: true, action: { store.start(row.id) }) { label("ic_play", "region_resume") }
                .accessibilityLabel(spoken("region_resume"))
            PlainButton(danger: true, action: { store.discard(row.id) }) { Text(text("region_discard")) }
        } else if !row.installed && !row.needsApp {
            PlainButton(filled: true, action: { store.start(row.id) }) {
                Icon("ic_download", 20)
                Text(row.here ? text("region_load_for", row.name) : text("region_load"))
            }
            .accessibilityLabel(row.here ? text("region_load_for", row.name) : spoken("region_load"))
            .accessibilityIdentifier("download.\(row.id)")
        } else if row.newer {
            PlainButton(filled: true, action: { store.start(row.id) }) { label("ic_refresh", "region_update") }
                .accessibilityLabel(spoken("region_update"))
                .accessibilityIdentifier("download.\(row.id)")
        }
        if row.installed && row.load == nil && row.middle != nil {
            PlainButton(filled: !row.newer, action: toMap) { label("ic_map", "walk_to_map") }
                .accessibilityLabel(spoken("walk_to_map"))
        }
        if row.installed {
            PlainButton(danger: true, action: delete) { label("ic_delete", "delete") }
                .accessibilityLabel(spoken("delete"))
                .accessibilityIdentifier("delete.\(row.id)")
        }
    }

    @ViewBuilder private func label(_ icon: String, _ key: String) -> some View {
        Icon(icon, 20)
        Text(text(key))
    }

    /// Read aloud, every button of the list would else sound the same.
    private func spoken(_ key: String) -> String { "\(text(key)), \(row.name)" }
}
