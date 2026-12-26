// Guidance: the turn plate on top, what is left at the bottom.
import SwiftUI

extension Turn {
    var symbol: String {
        switch self {
        case .depart, .straight: "arrow.up"
        case .slightLeft: "arrow.up.left"
        case .left: "arrow.turn.up.left"
        case .sharpLeft: "arrow.down.left"
        case .slightRight: "arrow.up.right"
        case .right: "arrow.turn.up.right"
        case .sharpRight: "arrow.down.right"
        case .uTurn: "arrow.uturn.down"
        case .roundabout: "arrow.triangle.2.circlepath"
        case .stepsUp, .stepsDown: "figure.stairs"
        case .push: "figure.walk"
        case .ride: "bicycle"
        case .ferry: "ferry"
        case .arrive: "flag"
        }
    }
    /// The plate points where one has to go.
    var point: Point {
        switch self {
        case .left, .slightLeft, .sharpLeft: .left
        case .right, .slightRight, .sharpRight: .right
        default: .ahead
        }
    }
}

struct GuideView: View {
    @Bindable var guide: Guide
    @Binding var panelHeight: CGFloat
    let end: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            turn
            if guide.view?.offRoute == true {
                Text(text("guide_off_route"))
                    .park(.headline, 700)
                    .foregroundStyle(Sign.ground.color)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Sign.rowan.color, in: RoundedRectangle(cornerRadius: 12))
            }
            Spacer(minLength: 0)
            bar.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { panelHeight = $0 }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var turn: some View {
        let step = guide.step
        let kind = guide.arrived ? .arrive : step?.turn ?? .straight
        return Plate(point: kind.point) {
            Image(systemName: kind.symbol).font(.system(size: 40, weight: .bold)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                if guide.arrived {
                    Text(text("guide_say_arrived")).park(.title2, 800)
                } else if let step {
                    if let m = guide.view?.stepDistM {
                        Text(distance(m)).park(.largeTitle, 800).monospacedDigit()
                    }
                    Text(instruction(step)).park(.headline, 600)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("turnPlate")
    }

    private var bar: some View {
        // Side by side, or stacked when the text is large.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { numbers; Spacer(); buttons }
            VStack(alignment: .leading, spacing: 10) { numbers; buttons }
        }
        .foregroundStyle(Sign.ink.color)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Sign.ground.color, in: RoundedRectangle(cornerRadius: 20))
    }

    private var numbers: some View {
        let s = guide.view?.leftS ?? guide.route.durS
        return HStack(spacing: 16) {
            value(duration(s), "guide_left_time")
            value(Date(timeIntervalSinceNow: s).formatted(date: .omitted, time: .shortened), "guide_arrival")
            value(distance(guide.view?.leftM ?? guide.route.lenM), "guide_left_dist")
        }
    }

    private func value(_ number: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(number).park(.title3, 800).monospacedDigit()
            Text(text(label)).park(.caption1).foregroundStyle(Sign.post.color)
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            MapButton(symbol: guide.muted ? "speaker.slash" : "speaker.wave.2", label: guide.muted ? "guide_voice_on" : "guide_voice_off") {
                guide.muted.toggle()
            }
            MapButton(symbol: "xmark", label: "guide_end", action: end)
                .accessibilityIdentifier("end")
        }
    }
}
