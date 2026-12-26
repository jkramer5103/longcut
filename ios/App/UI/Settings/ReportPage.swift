// Report a problem, the twin of ui/settings/ReportPage.kt. Nothing leaves the phone without a tap.
import SwiftUI
import UIKit

/// The model identifier, such as "iPhone15,2": nothing that names the person or the device.
private func deviceModel() -> String {
    var info = utsname()
    uname(&info)
    return withUnsafeBytes(of: &info.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
}

struct ReportPage: View {
    let model: AppModel
    /// Profile and kind of the route the report is about.
    let route: String?
    @State private var kind: ReportKind
    @State private var what = ""
    @State private var attach = true
    @State private var sharing = false
    @Environment(\.openURL) private var openURL

    init(model: AppModel, route: String?) {
        self.model = model
        self.route = route
        _kind = State(initialValue: route == nil ? .bug : .route)
    }

    private var details: String {
        reportDetails(SHOWN_VERSION, deviceModel(), UIDevice.current.systemVersion, appLocale.identifier(.bcp47),
                      model.metas.map(\.name), route)
    }

    private var log: String { attach && kind == .bug ? model.crash ?? "" : "" }
    private var message: String { reportBody(kind, what, details, log) }

    private func name(_ k: ReportKind) -> String { text("report_\(k.rawValue)") }

    var body: some View {
        ListPage(title: text("report_title")) {
            BoardPicker(options: ReportKind.allCases.map { Option(value: $0, label: name($0)) }, selected: kind, column: true) { kind = $0 }
            field
            if model.crash != nil && kind == .bug {
                ToggleRow(title: text("report_attach"), detail: text("report_attach_hint"), on: attach) { attach = $0 }
                    .padding(.top, 8)
            }
            // An idea needs nothing about the phone: its form has no field for it.
            if kind != .idea { added }
            buttons
        }
        .scrollDismissesKeyboard(.interactively)
        .sheet(isPresented: $sharing) { ActivityView(items: [asText]) }
    }

    private var field: some View {
        let ask = text("report_what_\(kind.rawValue)")
        return VStack(alignment: .leading, spacing: 4) {
            Text(ask).park(.headline, 700).padding(.horizontal, 4)
            TextField("", text: $what, axis: .vertical)
                .lineLimit(4...12)
                .textInputAutocapitalization(.sentences)
                .park()
                .padding(12)
                .background(Sign.sheet.color, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Sign.post.color, lineWidth: 1))
                .accessibilityLabel(ask)
                .accessibilityIdentifier("report.what")
                .onChange(of: what) { if what.count > 3000 { what = String(what.prefix(3000)) } }
        }
        .padding(.top, 12)
    }

    @ViewBuilder private var added: some View {
        PageHeader(title: text("report_added"))
        VStack(alignment: .leading, spacing: 12) {
            Text(details).park(.subheadline)
            if !log.isEmpty { Text(log.trimmingCharacters(in: .whitespacesAndNewlines)).park(.caption1) }
        }
        .textSelection(.enabled)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Sign.sheetHigh.color, in: RoundedRectangle(cornerRadius: 12))
    }

    private var buttons: some View {
        // Of what is on the page now; a changed report may be sent again.
        let mine = model.sending.flatMap { $0.kind == kind && $0.body == message ? $0 : nil }
        let busy = model.sending != nil && model.sending?.ok == nil
        let empty = what.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && log.isEmpty
        return VStack(alignment: .leading, spacing: 12) {
            Text(text("report_public")).park().padding(.horizontal, 4)
            if kind == .route { Text(text("report_where")).park().padding(.horizontal, 4) }
            PlainButton(filled: true, action: send) {
                if mine?.ok == true { Icon("ic_check", 22) }
                Text(text(mine != nil && mine?.ok == nil ? "report_sending" : "report_send")).frame(maxWidth: .infinity)
            }
            .disabled(busy || mine?.ok == true || empty)
            .accessibilityIdentifier("report.send")
            if let ok = mine?.ok {
                Text(text(ok ? "report_sent" : "report_failed")).park(.headline, 700)
                    .foregroundStyle(ok ? Sign.ink.color : Sign.rowan.color)
                    .padding(.horizontal, 4)
                    .onAppear { AccessibilityNotification.Announcement(text(ok ? "report_sent" : "report_failed")).post() }
            }
            PlainButton(action: github) {
                Icon("ic_open", 22)
                Text(text("report_github")).frame(maxWidth: .infinity)
            }
            PlainButton(action: share) {
                Icon("ic_share", 22)
                Text(text("report_share")).frame(maxWidth: .infinity)
            }
        }
        .padding(.top, 20)
    }

    private func send() { model.sendReport(kind, message, withCrash: !log.isEmpty) }

    private func github() {
        guard let url = URL(string: issueUrl(kind, what, details, log)) else { return }
        let withCrash = !log.isEmpty
        openURL(url) { opened in
            if opened && withCrash { model.crashHandled() }
        }
    }

    private var asText: String {
        [name(kind), what, kind == .idea ? "" : details, log]
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.joined(separator: "\n\n")
    }

    private func share() {
        sharing = true
        if !log.isEmpty { model.crashHandled() }
    }
}
