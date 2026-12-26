// Guidance over the map, the twin of ui/guide/GuideOverlay.kt: the turn plate on a post on top, what is left at the bottom.
import SwiftUI
import UIKit

private struct SharedRoute: Identifiable {
    let id = UUID()
    let route: Route
}

struct GuideView: View {
    let guide: Guide
    let state: GuideState
    /// What the plate on top and the panel below cover of the map.
    @Binding var inset: MapInset
    @Binding var following: Bool
    let end: () -> Void
    @State private var top = CGSize.zero
    @State private var bottom = CGSize.zero
    /// The first tap on "end" only changes the button, so that a pocket ends nothing.
    @State private var armed = false
    @State private var sharing: SharedRoute? = nil
    @ScaledMetric private var bigIcon: CGFloat = 72

    var body: some View {
        GeometryReader { box in
            layout(box.size)
        }
        .onChange(of: state.offer) { if let offer = state.offer { announce(offerSentence(offer)) } }
        .onChange(of: state.alert?.stage) { if let a = state.alert, a.stage != .passed { announce(text("drive_camera")) } }
        .sheet(item: $sharing) { shared in
            ShareSheet(core: guide.core, route: shared.route, title: state.session.to?.name ?? text("kind_round"),
                       profile: state.session.profile)
        }
        .task(id: armed) {
            if !armed { return }
            // Whoever uses a screen reader needs longer than four seconds.
            try? await Task.sleep(for: .seconds(UIAccessibility.isVoiceOverRunning ? 15 : 4))
            if !Task.isCancelled { armed = false }
        }
    }

    private func announce(_ words: String) {
        AccessibilityNotification.Announcement(words).post()
    }

    @ViewBuilder private func layout(_ size: CGSize) -> some View {
        let land = size.width > size.height
        // A phone held sideways has little height: everything one size smaller.
        let low = size.height < 500
        if land {
            ZStack {
                column(land: true, low: low, height: size.height)
                    .frame(width: min(size.width * 0.48, 400))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                // No room is left on the left: warning and offer stand top right, the rest bottom right.
                FitScroll(most: max(80, size.height - 140)) {
                    VStack(spacing: 8) { warnings }
                }
                .frame(width: 320)
                .padding(8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                // Above the map attribution.
                extras
                    .frame(width: 320)
                    .padding(.bottom, 24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
            .onChange(of: covered(land: true), initial: true) { apply(land: true) }
        } else {
            column(land: false, low: low, height: size.height)
                .frame(maxWidth: .infinity)
                .onChange(of: covered(land: false), initial: true) { apply(land: false) }
        }
    }

    private func covered(land: Bool) -> MapInset {
        if land { return MapInset(left: max(top.width, bottom.width), top: 0, bottom: 0) }
        return MapInset(left: 0, top: top.height, bottom: bottom.height)
    }

    private func apply(land: Bool) {
        if top != .zero && bottom != .zero { inset = covered(land: land) }
    }

    private func column(land: Bool, low: Bool, height: CGFloat) -> some View {
        VStack(spacing: 0) {
            FitScroll(most: max(120, height - bottom.height - 8)) { signpost(land: land, low: low) }
                .frame(maxWidth: 600)
                .onGeometryChange(for: CGSize.self) { $0.size } action: { top = $0 }
            Spacer(minLength: 0)
            VStack(spacing: 0) {
                if !land { extras }
                controls(land: land, low: low)
            }
            .frame(maxWidth: 600)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { bottom = $0 }
        }
    }

    // MARK: Signpost

    private func signpost(land: Bool, low: Bool) -> some View {
        VStack(spacing: 8) {
            plate(turnSign(state), low: low)
            if state.view?.offRoute == true && !state.approaching {
                note { Text(text("guide_way_back")).park(.headline, 600) }
            }
            if let about = turnNote(state) { turnDetails(about, low: low) }
            if state.weakGps {
                note { strip("ic_gps", text("guide_weak_gps")) }
            }
            if !land { warnings }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func plate(_ sign: TurnSign, low: Bool) -> some View {
        let fill: Tone = sign.look == .blaze ? Sign.blaze : sign.look == .now ? Sign.ink : Sign.rowan
        let ink: Tone = sign.look == .blaze ? Sign.onBlaze : Sign.ground
        let style: UIFont.TextStyle = sign.icon == nil ? .title2 : .largeTitle
        let size = low ? min(bigIcon, 48) : min(bigIcon, 96)
        return Plate(point: sign.point, fill: fill, ink: ink) {
            if let icon = sign.icon {
                Icon(icon, size).rotationEffect(.degrees(sign.angle))
            }
            VStack(alignment: .leading, spacing: 0) {
                // A long way to the start in large type must shrink, not break.
                Text(sign.big)
                    .park(style, 800, most: low ? 1.1 : 1.3)
                    .monospacedDigit()
                    .lineLimit(sign.icon == nil ? nil : 1)
                    .minimumScaleFactor(sign.icon == nil ? 1 : 0.4)
                if !sign.action.isEmpty {
                    Text(sign.action)
                        .park(low ? .headline : .title2, 600, most: low ? 1.1 : 1.3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("turnPlate")
    }

    /// Plain ground below the plate.
    private func note<C: View>(border: Color? = nil, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) { content() }
            .foregroundStyle(Sign.ink.color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Sign.sheet.color, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(border ?? Color.clear, lineWidth: 3))
    }

    private func turnDetails(_ about: TurnNote, low: Bool) -> some View {
        note {
            if let street = about.street {
                Text(street).park(low ? .headline : .title2, 700, most: 1.5)
            }
            if let destination = about.destination {
                Text(destination).park(.headline, 600, most: 1.5)
            }
            if let next = about.then { then(next) }
            if let here = about.here { strip("ic_warning", here) }
        }
    }

    private func then(_ next: Step) -> some View {
        HStack(spacing: 8) {
            Text(text("guide_then")).park(.headline, 600, most: 1.5)
            Icon(next.turn.icon, 32)
            Text(turnText(next)).park(.headline, 600, most: 1.5)
        }
        .accessibilityElement(children: .combine)
    }

    private func strip(_ icon: String, _ words: String) -> some View {
        HStack(spacing: 12) {
            Icon(icon, 28)
            Text(words).park(.headline, 600)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Warnings

    /// What must not wait: a camera ahead and a suggested other way.
    @ViewBuilder private var warnings: some View {
        if let alert = state.alert, alert.stage != .passed { cameraSign(alert) }
        if let offer = state.offer { offerSign(offer) }
    }

    private func cameraSign(_ a: CameraAlert) -> some View {
        let limit: String? = a.camera.limitKmh > 0 ? "\(text("drive_limit")) \(shown(a.camera.limitKmh))" : nil
        let line = [distance(a.distanceM), limit].compactMap { $0 }.joined(separator: ", ")
        return note(border: Sign.rowan.color) {
            Text(text("drive_camera")).park(.title2, 800)
            Text(line).park(.title3, 700)
            if a.speeding { Text(text("drive_too_fast")).park(.title3, 700).foregroundStyle(Sign.rowan.color) }
        }
        .accessibilityElement(children: .combine)
    }

    private func offerSign(_ offer: Offer) -> some View {
        note {
            Text(offerSentence(offer)).park(.headline, 600)
            Button { guide.answer(true) } label: {
                Plate { Text(text("drive_take")).park(.headline, 700) }
            }
            .buttonStyle(PlateStyle())
            PlainButton(action: { guide.answer(false) }) {
                Text(text("drive_keep")).frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: Above the controls

    private var extras: some View {
        HStack(alignment: .bottom, spacing: 12) {
            if let sign = speedSign(state) { speed(sign) }
            VStack(alignment: .trailing, spacing: 12) {
                if !following {
                    PlainButton(filled: true, action: { following = true }) {
                        Icon("ic_locate")
                        Text(text("guide_center"))
                    }
                    .accessibilityIdentifier("center")
                }
                if let ahead = poiAhead(state) { highlight(ahead.poi, ahead.inM) }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(12)
    }

    private func highlight(_ poi: RoutePoi, _ inM: Double) -> some View {
        HStack(spacing: 12) {
            Icon(placeIcon(poi.kind), 32)
            VStack(alignment: .leading, spacing: 0) {
                Text(poi.name).park(.headline, 600)
                if inM >= 15 { Text(text("guide_poi_in", distance(inM))).park(.body) }
            }
        }
        .foregroundStyle(Sign.ink.color)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Sign.sheet.color, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    /// Too fast also stands there as words, not only as a colour.
    private func speed(_ sign: SpeedSign) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(sign.speed)").park(.largeTitle, 800, most: 1.3).monospacedDigit()
            Text(text(speedUnit)).park(.subheadline, 700, most: 1.3)
            if let limit = sign.limit { Text(limit).park(.headline, 600, most: 1.3) }
            if sign.over { Text(text("drive_too_fast")).park(.headline, 700, most: 1.3) }
        }
        .foregroundStyle(sign.over ? Sign.ground.color : Sign.ink.color)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(sign.over ? Sign.rowan.color : Sign.sheet.color, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    // MARK: Controls

    /// Near the thumb: how far still, sound, end.
    private func controls(land: Bool, low: Bool) -> some View {
        VStack(alignment: .leading, spacing: low ? 4 : 16) {
            if let view = state.view {
                // Side by side, or stacked when the text is large.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) { numbers(view, low: low) }
                    VStack(alignment: .leading, spacing: 4) { numbers(view, low: low) }
                }
            }
            HStack(spacing: 12) {
                voiceButton
                // While "end now" waits for its second tap it needs the room.
                if !armed { shareButton }
                Spacer(minLength: 0)
                endButton
            }
        }
        .foregroundStyle(Sign.ink.color)
        .padding(.horizontal, 20)
        .padding(.vertical, low ? 8 : 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: land ? 0 : 20, topTrailingRadius: 20)
                .fill(Sign.sheet.color)
                .ignoresSafeArea(edges: .bottom)
        }
    }

    @ViewBuilder private func numbers(_ view: NavView, low: Bool) -> some View {
        let arrival = clock(Int((Date().timeIntervalSince1970 + view.leftS) * 1000))
        value(minutes(view.leftS), "guide_left_time", low: low)
        Spacer(minLength: 0)
        value(arrival, "guide_arrival", low: low)
        Spacer(minLength: 0)
        value(distance(view.leftM), "guide_left_dist", low: low)
    }

    private func value(_ number: String, _ label: String, low: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(number).park(low ? .title3 : .title2, 800, most: low ? 1.1 : 1.4).monospacedDigit()
            Text(text(label)).park(.subheadline, 450, most: 1.4).foregroundStyle(Sign.post.color)
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    /// Tap: on or off, keeping what was chosen. Held: all, warnings only or off.
    private var voiceButton: some View {
        PlainButton(action: { guide.voice(!state.voice) }) {
            Icon(state.voice ? "ic_voice" : "ic_mute", 28)
        }
        .accessibilityLabel(text(state.voice ? "guide_voice_off" : "guide_voice_on"))
        .accessibilityIdentifier("voice")
        .contextMenu {
            ForEach(VoiceMode.allCases, id: \.self) { mode in
                Button(text("drive_voice_\(mode.rawValue)")) { guide.voiceMode(mode) }
            }
        }
    }

    private var shareButton: some View {
        PlainButton(action: { Task { await share() } }) { Icon("ic_share", 28) }
            .accessibilityLabel(text("share_link"))
            .accessibilityIdentifier("share")
    }

    /// The way there is this phone's own: what gets passed on is the shared route after it.
    private func share() async {
        let session = state.session
        if session.lead <= 0 {
            sharing = SharedRoute(route: session.route)
            return
        }
        // A metre more, so the turn into the shared route stays behind.
        guard let code = try? await guide.core.share(ShareReq(route: session.route, profile: session.profile, fromM: session.lead + 1)),
              let trip = try? await guide.core.openShare(code) else { return }
        sharing = SharedRoute(route: trip.route)
    }

    private var endButton: some View {
        PlainButton(danger: true, filled: armed, action: { if armed { end() } else { armed = true } }) {
            Icon("ic_close", 24)
            Text(text(armed ? "guide_end_confirm" : "guide_end"))
                .frame(minWidth: 80)
        }
        .accessibilityIdentifier("end")
    }
}
