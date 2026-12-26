// A signpost to far places, the twin of ui/space/Egg.kt; the plates can be pushed around the post.
import SwiftUI

private struct Target {
    var key: String? = nil
    var proper = ""
    let km: Double
}

/// Mean distances; Voyager 1 is about a light day away at the end of 2026.
private let TARGETS = [
    Target(key: "space_moon", km: MOON_D),
    Target(key: "space_sun", km: 149.6e6),
    Target(key: "space_mars", km: 225e6),
    Target(proper: "Voyager 1", km: 25.9e9),
    Target(proper: "Proxima Centauri", km: 4.24 * LIGHT_YEAR_KM),
    Target(key: "space_andromeda", km: 2.5e6 * LIGHT_YEAR_KM),
]

struct EggPage: View {
    let model: AppModel
    @State private var spin = 0.0
    @State private var dragged: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            IconTap(icon: "ic_back", label: "back") { model.back() }
            Text(text("egg_title")).park(.title1, 800).accessibilityAddTraits(.isHeader).padding(.horizontal, 20)
            Text(text("egg_hint")).park().foregroundStyle(Sign.post.color).padding(.horizontal, 20)
            signpost
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(Sign.ink.color)
        .background(Sign.ground.color.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    private var signpost: some View {
        GeometryReader { box in
            ZStack {
                RoundedRectangle(cornerRadius: 3).fill(Sign.post.color).frame(width: 12)
                ScrollView { SpinPlates(spin: spin, half: box.size.width / 2) }
            }
            .contentShape(Rectangle())
            .simultaneousGesture(push)
        }
    }

    private var push: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                // Up and down belongs to the list.
                if abs(value.translation.width) < abs(value.translation.height) && dragged == 0 { return }
                spin += Double(value.translation.width - dragged) / 3
                dragged = value.translation.width
            }
            .onEnded { value in
                if dragged == 0 { return }
                dragged = 0
                let fling = Double(value.predictedEndTranslation.width - value.translation.width) / 3
                // At rest every plate points fully left or right, else it could not be read.
                let rest = ((spin + fling) / 180).rounded() * 180
                // Swings out like a pushed sign; without motion it stands at once.
                withAnimation(still ? nil : .interpolatingSpring(stiffness: 120, damping: 7.7)) { spin = rest }
            }
    }
}

private struct SpinPlates: View, Animatable {
    var spin: Double
    let half: CGFloat

    var animatableData: Double {
        get { spin }
        set { spin = newValue }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(TARGETS.enumerated()), id: \.offset) { i, target in row(i, target) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 16)
    }

    private func row(_ i: Int, _ t: Target) -> some View {
        let face = cos((spin + (i % 2 == 0 ? 0 : 180)) * .pi / 180)
        let right = face >= 0
        return Plate(point: right ? .right : .left) { words(t) }
            .frame(width: max(0, half - 4))
            .swingIn(i)
            // Seen from the side a plate is narrow, never mirrored.
            .scaleEffect(x: CGFloat(max(abs(face), 0.12)), y: 1, anchor: right ? .leading : .trailing)
            .padding(.leading, right ? max(0, half - 4) : 4)
            .accessibilityElement(children: .combine)
    }

    private func words(_ t: Target) -> some View {
        // Beyond ten billion kilometres the number only says something in light years.
        let far = t.km < 1e11 ? distance(t.km * 1000) : text("space_ly", compact(t.km / LIGHT_YEAR_KM))
        return VStack(alignment: .leading, spacing: 2) {
            Text(t.key.map { text($0) } ?? t.proper).park(.headline, 700)
            Text(far).park(.subheadline)
            Text(text("egg_years", compact(walkingYears(t.km)))).park(.footnote)
        }
    }
}
