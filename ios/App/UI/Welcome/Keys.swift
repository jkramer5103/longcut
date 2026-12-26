// The keys of the user's own services, the twin of ui/welcome/Keys.kt: the list, and one page per service.
import SwiftUI

/// The items of a string array.
private func items(_ key: String) -> [String] {
    var all: [String] = []
    while text("\(key)_\(all.count)") != "\(key)_\(all.count)" { all.append(text("\(key)_\(all.count)")) }
    return all
}

struct KeysPage: View {
    let model: AppModel

    var body: some View {
        ListPage(title: text("ai_title")) {
            Text(text("ai_intro")).park().padding(.horizontal, 4).padding(.vertical, 8)
            ForEach(Service.allCases, id: \.self) { row($0) }
        }
    }

    private func has(_ s: Service) -> Bool { s == .tomtom ? model.tomtom != nil : s.holds(model.ai) }

    private func row(_ s: Service) -> some View {
        Button { model.open(.keyService(s)) } label: {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(text(s.title)).park(.headline, 700)
                    Text(text(s.cost)).park(.subheadline).foregroundStyle(Sign.post.color)
                    if has(s) { Text(text("ai_saved")).park(.subheadline, 700).foregroundStyle(Sign.moss.color) }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Icon("ic_back").scaleEffect(x: -1, y: 1)
            }
            .frame(minHeight: 48)
            .row()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("keys.\(s.rawValue)")
    }
}

struct KeyPage: View {
    let model: AppModel
    let service: Service
    /// Only in the view's memory: a key does not belong into saved state.
    @State private var key = ""
    @State private var address = ""
    @State private var chosen = ""
    @State private var result: KeyCheck? = nil
    @State private var notSaved = false
    @State private var job: Task<Void, Never>? = nil
    @Environment(\.openURL) private var openURL

    private var saved: Bool { service == .tomtom ? model.tomtom != nil : service.holds(model.ai) }
    private var typedKey: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var goodAddress: Bool { service != .own || validBase(address.trimmingCharacters(in: .whitespacesAndNewlines)) }
    private var account: AiAccount { service.account(key: key, address: address, model: chosen, saved: model.ai) }

    var body: some View {
        ListPage(title: text(service.title)) {
            VStack(alignment: .leading, spacing: 14) {
                about
                fields
                status
            }
            .padding(.horizontal, 4)
            modelRows
            bottom
        }
        .onAppear {
            if service.holds(model.ai), let ai = model.ai {
                chosen = ai.model
                if service == .own { address = ai.base }
            }
        }
        .onDisappear { job?.cancel() }
        // A changed input is unchecked again and must not be saved.
        .onChange(of: key) { unchecked() }
        .onChange(of: address) { unchecked() }
    }

    private func unchecked() {
        job?.cancel()
        result = nil
    }

    @ViewBuilder private var about: some View {
        Text(text(service.cost)).park()
        ForEach(Array(items(service.steps).enumerated()), id: \.offset) { i, step in
            HStack(alignment: .top, spacing: 12) {
                Text("\(i + 1).").park(.headline, 700)
                Text(step).park()
            }
            .accessibilityElement(children: .combine)
        }
        if let page = service.page, let url = URL(string: page) {
            PlainButton(action: { openURL(url) }) {
                Icon("ic_open", 20)
                Text(text("ai_open_page")).frame(maxWidth: .infinity)
            }
        }
    }

    @ViewBuilder private var fields: some View {
        if service == .own {
            VStack(alignment: .leading, spacing: 4) {
                Text(text("ai_address")).park(.subheadline, 700)
                TextField("", text: $address)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .modifier(FieldFace())
                    .accessibilityLabel(text("ai_address"))
                    .accessibilityIdentifier("key.address")
                Text(text("ai_address_hint"))
                    .park(.footnote)
                    .foregroundStyle(!address.isEmpty && !goodAddress ? Sign.rowan.color : Sign.post.color)
            }
        }
        VStack(alignment: .leading, spacing: 4) {
            Text(text(saved ? "ai_key_saved" : "ai_key")).park(.subheadline, 700)
            SecureField("", text: $key)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .modifier(FieldFace())
                .accessibilityLabel(text(saved ? "ai_key_saved" : "ai_key"))
                .accessibilityIdentifier("key.field")
        }
        PlainButton(action: paste) { Text(text("ai_paste")).frame(maxWidth: .infinity) }
        PlainButton(action: verify) { Text(text("ai_check")).frame(maxWidth: .infinity) }
            .disabled(!((saved || !typedKey.isEmpty || service == .own) && goodAddress) || result == .running)
    }

    /// Pastes and empties the clipboard, so that no other app finds the key there.
    private func paste() {
        let said = (UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if said.isEmpty { return }
        key = said
        UIPasteboard.general.items = []
    }

    private func verify() {
        result = .running
        notSaved = false
        let asked: AiAccount? = service == .tomtom ? nil : account
        let tomtom = typedKey.isEmpty ? model.tomtom ?? "" : typedKey
        job?.cancel()
        job = Task {
            do {
                var listed: [String] = []
                if let asked { listed = try await check(asked) } else { try await checkTomtom(tomtom) }
                if Task.isCancelled { return }
                if !listed.contains(chosen) {
                    chosen = listed.count == 1 ? listed[0] : service.provider.flatMap { fastModel($0, listed) } ?? ""
                }
                result = .ok(listed)
            } catch let failed as AiException {
                if !Task.isCancelled { result = .failed(failed.error) }
            } catch {}
        }
    }

    @ViewBuilder private var status: some View {
        switch result {
        case nil: EmptyView()
        case .running?: line(text("ai_checking"))
        case .failed(let error)?: line(text(error.textKey), error: true)
        case .ok(let listed)?:
            line(text(service == .tomtom ? "ai_ok" : "ai_ok_pick"))
            if service != .tomtom && listed.isEmpty { line(text("ai_no_models"), error: true) }
        }
        if service != .tomtom && !chosen.isEmpty && !checked {
            Text(text("ai_model", chosen)).park(.subheadline)
        }
    }

    private var checked: Bool {
        if case .ok? = result { return true }
        return false
    }

    private func line(_ said: String, error: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 12) {
            if error { Icon("ic_warning").foregroundStyle(Sign.rowan.color) }
            Text(said).park(.headline, 700)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var modelRows: some View {
        if service != .tomtom, case .ok(let listed)? = result {
            ForEach(listed, id: \.self) { id in
                let on = id == chosen
                Button { chosen = id } label: {
                    HStack(spacing: 12) {
                        Text(id).park(on ? .headline : .body, on ? 700 : 450)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if on { Icon("ic_check") }
                    }
                    .frame(minHeight: 48)
                    .padding(.horizontal, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    /// Saving only after a check that went through, for an AI service with a chosen model.
    private var ready: Bool { checked && (service == .tomtom ? !typedKey.isEmpty : !chosen.isEmpty) }

    private var bottom: some View {
        VStack(alignment: .leading, spacing: 14) {
            if service != .tomtom && !saved && model.ai != nil { Text(text("ai_replaces")).park(.subheadline) }
            if notSaved { line(text("ai_save_failed"), error: true) }
            PlainButton(filled: true, action: save) { Text(text("ai_save")).frame(maxWidth: .infinity) }
                .disabled(!ready)
            if saved {
                PlainButton(danger: true, action: delete) { Text(text("ai_delete")).frame(maxWidth: .infinity) }
            }
            Text(text(service.sends)).park(.subheadline).foregroundStyle(Sign.post.color)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 14)
    }

    private func save() {
        let done = service == .tomtom ? model.saveTomtom(typedKey) : model.saveAi(account)
        notSaved = !done
        if done { key = "" }
    }

    private func delete() {
        let done = service == .tomtom ? model.saveTomtom(nil) : model.saveAi(nil)
        notSaved = !done
        if !done { return }
        key = ""
        result = nil
        chosen = ""
    }
}

/// The face of a text field.
struct FieldFace: ViewModifier {
    func body(content: Content) -> some View {
        content
            .park()
            .padding(.horizontal, 14)
            .frame(minHeight: 56)
            .background(Sign.sheet.color, in: RoundedRectangle(cornerRadius: 12))
    }
}
