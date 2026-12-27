// Voice, vehicle, map while guiding, traffic and cameras, the twin of ui/settings/DrivePage.kt and VehiclePicker.kt.
import SwiftUI
import UIKit

struct DrivePage: View {
    let model: AppModel
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var ask = false

    private var settings: Settings { model.store.settings }
    private var large: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        ListPage(title: text("drive_title")) {
            voice
            vehicle
            guideMap
            online
            cameras
        }
        .sheet(isPresented: $ask) { VoiceNotice(size: voiceSize) { VoiceDownload.shared.start() } }
    }

    // MARK: Voice

    @ViewBuilder private var voice: some View {
        PageHeader(title: text("drive_voice"))
        BoardPicker(options: modes, selected: settings.voiceMode, column: large) { m in model.update { $0 = $0.withVoice(m) } }
        if settings.voiceMode == .warnings {
            Text(text("drive_voice_warnings_hint")).park(.subheadline).foregroundStyle(Sign.post.color)
                .padding(.horizontal, 16).padding(.vertical, 6)
        }
        BoardPicker(options: genders, selected: settings.gender) { g in model.update { $0.gender = g } }
            .padding(.top, 4)
        BoardPicker(options: volumes, selected: settings.volume, column: large) { v in model.update { $0.volume = v } }
            .padding(.vertical, 4)
        toggle("drive_calls", "drive_calls_hint", \.speakInCalls)
        PlainButton(action: { model.tryVoice() }) {
            Icon("ic_voice", 22)
            Text(text("drive_voice_try")).frame(maxWidth: .infinity)
        }
        .padding(.top, 8)
        .accessibilityIdentifier("drive.try")
        natural
        naturalButton
    }

    // MARK: Natural voice

    private var voiceSize: String { VoiceModel.downloadBytes.formatted(.byteCount(style: .file)) }

    private var natural: some View {
        let download = VoiceDownload.shared
        return VStack(alignment: .leading, spacing: 4) {
            Text(text(download.installed ? "drive_model_on" : "drive_model_off")).park(.headline, 700)
            if let p = download.progress { Bar(progress: p).padding(.vertical, 8) }
            if let error = download.error { Text(text(voiceError(error))).park(.subheadline, 700).foregroundStyle(Sign.rowan.color) }
            if !download.installed { Text(text("drive_model_about")).park(.subheadline).foregroundStyle(Sign.post.color) }
        }
        .row()
        .padding(.top, 8)
    }

    @ViewBuilder private var naturalButton: some View {
        let download = VoiceDownload.shared
        if download.progress != nil {
            PlainButton(action: { download.cancel() }) { Text(text("cancel")).frame(maxWidth: .infinity) }
                .accessibilityIdentifier("drive.voice.cancel")
        } else if download.installed {
            PlainButton(danger: true, action: { download.delete() }) { Text(text("drive_model_delete")).frame(maxWidth: .infinity) }
                .accessibilityIdentifier("drive.voice.delete")
        } else {
            PlainButton(action: { ask = true }) { Text(text("drive_model_load", voiceSize)).frame(maxWidth: .infinity) }
                .accessibilityIdentifier("drive.voice.load")
        }
    }

    private func voiceError(_ error: LoadError) -> String {
        switch error {
        case .space: "drive_error_space"
        case .corrupt: "drive_error_corrupt"
        default: "drive_error_net"
        }
    }

    private var modes: [Option<VoiceMode>] {
        VoiceMode.allCases.map { Option(value: $0, label: text("drive_voice_\($0.rawValue)")) }
    }

    private var genders: [Option<Gender>] {
        [Option(value: .female, label: text("drive_female")), Option(value: .male, label: text("drive_male"))]
    }

    private var volumes: [Option<Volume>] {
        Volume.allCases.map { Option(value: $0, label: text("drive_volume_\($0.rawValue)")) }
    }

    // MARK: Vehicle and maps

    @ViewBuilder private var vehicle: some View {
        PageHeader(title: text("drive_vehicle"))
        Text(text("drive_vehicle_hint")).park(.subheadline).padding(.horizontal, 16).padding(.bottom, 8)
        VehiclePicker(vehicle: settings.vehicle, colour: settings.vehicleColour,
                      pick: { v in model.update { $0.vehicle = v } }, paint: { c in model.update { $0.vehicleColour = c } })
    }

    @ViewBuilder private var guideMap: some View {
        PageHeader(title: text("drive_guide_map"))
        toggle("drive_tilt", "drive_tilt_hint", \.mapTilt)
        toggle("drive_heading", "drive_heading_hint", \.headingUp)
        toggle("drive_zoom", "drive_zoom_hint", \.autoZoom)
    }

    @ViewBuilder private var online: some View {
        PageHeader(title: text("drive_online"))
        toggle("drive_map", "drive_map_who", \.onlineMap)
        toggle("drive_traffic", "drive_traffic_who", \.liveTraffic)
    }

    private func toggle(_ title: String, _ detail: String, _ key: WritableKeyPath<Settings, Bool>) -> some View {
        ToggleRow(title: text(title), detail: text(detail), on: settings[keyPath: key]) { v in
            model.update { $0[keyPath: key] = v }
        }
    }

    // MARK: Cameras

    private var countries: [String] {
        var all: [String] = []
        for m in model.metas where !m.country.isEmpty && !all.contains(m.country) { all.append(m.country) }
        return all
    }

    @ViewBuilder private var cameras: some View {
        PageHeader(title: text("drive_cameras"))
        Text(text("drive_cameras_about")).park(.subheadline).padding(.horizontal, 16).padding(.vertical, 8)
        if countries.isEmpty { Text(text("drive_cameras_none")).park().padding(.horizontal, 16) }
        ForEach(countries, id: \.self) { country($0) }
    }

    private func country(_ code: String) -> some View {
        ToggleRow(title: appLocale.localizedString(forRegionCode: code) ?? code, detail: law(code), on: settings.warnsAt(code)) { v in
            model.update { $0.cameraWarn[code] = v }
        }
    }

    private func law(_ code: String) -> String {
        let law = CameraLaw.forCountry(code)
        // Without the address behind the name of the law.
        let source = law.source?.components(separatedBy: ", http").first ?? ""
        return switch law.use {
        case .fixedOnly: text("drive_law_fixed", source)
        case .prohibited: text("drive_law_forbidden", source)
        case .unsubstantiated: text("drive_law_unknown")
        }
    }
}

/// What downloading the voice means, before anything is fetched.
private struct VoiceNotice: View {
    let size: String
    let load: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var licence: [String] = []

    var body: some View {
        VStack(spacing: 0) {
            ScrollView { words }
            buttons
        }
        .background(Sign.ground.color)
        .onAppear { licence = Self.read() }
    }

    private var words: some View {
        LazyVStack(alignment: .leading, spacing: 12) {
            Text(text("drive_notice_title")).park(.title2, 700).accessibilityAddTraits(.isHeader)
            Text(text("drive_notice_who", size)).park()
            // The licence stays in the original.
            ForEach(Array(licence.enumerated()), id: \.offset) { _, part in
                Text(part).park(.footnote).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16)
    }

    private var buttons: some View {
        VStack(spacing: 8) {
            PlainButton(filled: true, action: { load(); dismiss() }) {
                Text(text("drive_model_load", size)).frame(maxWidth: .infinity)
            }
            .accessibilityIdentifier("drive.voice.agree")
            PlainButton(action: { dismiss() }) { Text(text("cancel")).frame(maxWidth: .infinity) }
        }
        .padding(16)
    }

    private static func read() -> [String] {
        ["Supertonic-NOTICE", "OpenRAIL-M-Supertonic"].flatMap { name -> [String] in
            guard let url = Bundle.main.url(forResource: name, withExtension: "txt"),
                  let all = try? String(contentsOf: url, encoding: .utf8) else { return [] }
            return paragraphs(all)
        }
    }
}

/// Large previews drawn by the function that draws the map image, the colours below.
private struct VehiclePicker: View {
    let vehicle: Vehicle
    let colour: VehicleColour
    let pick: (Vehicle) -> Void
    let paint: (VehicleColour) -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 12) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96, maximum: 96), spacing: 8)], spacing: 8) {
                ForEach(Vehicle.allCases, id: \.self) { tile($0) }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 48, maximum: 48), spacing: 8)], spacing: 8) {
                ForEach(VehicleColour.allCases, id: \.self) { dot($0) }
            }
        }
    }

    private func tile(_ v: Vehicle) -> some View {
        let on = v == vehicle
        return Button { pick(v) } label: {
            Image(uiImage: vehicleImage(v, colour, dark: scheme == .dark))
                .resizable()
                .scaledToFit()
                .frame(width: 80, height: 80)
                .frame(width: 96, height: 96)
                .background(Sign.sheetHigh.color, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Sign.ink.color, lineWidth: on ? 3 : 0))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(text("vehicle_\(v.rawValue)"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func dot(_ c: VehicleColour) -> some View {
        let on = c == colour
        // Android calls the dark one black.
        let key = c == .dark ? "colour_black" : "colour_\(c.rawValue)"
        return Button { paint(c) } label: {
            Circle().fill(vehicleTone(c).color)
                .overlay(Circle().strokeBorder(Sign.post.color, lineWidth: 2))
                .frame(width: 30, height: 30)
                .frame(width: 48, height: 48)
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Sign.ink.color, lineWidth: on ? 3 : 0))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(text(key))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
