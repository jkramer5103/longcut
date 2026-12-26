// After the way: what it was, and the one question, the twin of ui/walk/Arrive.kt. Covers the map.
import SwiftUI

struct ArriveView: View {
    let model: AppModel
    let walk: Walk

    var body: some View {
        GeometryReader { box in
            if box.size.width > box.size.height {
                HStack(spacing: 32) {
                    pane { moment }
                    pane { question }
                }
                .padding(.horizontal, 24)
            } else {
                pane {
                    moment
                    question
                }
                .padding(.horizontal, 24)
            }
        }
        .foregroundStyle(Sign.ink.color)
        .background(Sign.ground.color.ignoresSafeArea())
    }

    private func pane<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        ScrollView {
            VStack(spacing: 20) { content() }
                .frame(maxWidth: 480)
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity)
        }
    }

    private var summary: String {
        let time = minutes(walk.durS)
        if walk.to.isEmpty { return text("walk_summary_round", time) }
        return text(walk.arrived ? "walk_summary_to" : "walk_summary_towards", time, walk.to)
    }

    @ViewBuilder private var moment: some View {
        Text(text(walk.arrived ? "walk_arrived" : "walk_ended_early"))
            .park(.title1, 800)
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
        Badge(walk: walk) {
            Text(distance(walk.walkedM))
                .park(.largeTitle, 800, most: 1.6)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .padding(.horizontal, 24)
        }
        .frame(maxWidth: 260)
        Text(summary).park(.title2, 600).multilineTextAlignment(.center)
        let seen = walk.highlights(3)
        if !seen.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(text("walk_passed")).park(.subheadline, 700).foregroundStyle(Sign.post.color).accessibilityAddTraits(.isHeader)
                ForEach(Array(seen.enumerated()), id: \.offset) { _, poi in PassedRow(poi: poi) }
            }
        }
    }

    /// Only claim what really happens: short or plain ways change nothing.
    private var noted: String? {
        guard let liked = walk.liked else { return nil }
        let learned = learn([Float](repeating: 0, count: Feat.count), walk).contains { $0 != 0 }
        if !learned { return "walk_noted" }
        return liked ? "walk_noted_more" : "walk_noted_less"
    }

    @ViewBuilder private var question: some View {
        Text(text(walk.arrived ? "walk_question" : "walk_question_ended"))
            .park(.title2, 800)
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
        Rating(liked: walk.liked) { model.guide.finished = model.rate(walk, liked: $0) }
        if let noted {
            Text(text(noted)).park().foregroundStyle(Sign.post.color).multilineTextAlignment(.center)
        }
        if walk.liked == nil {
            Button { close() } label: {
                Text(text("close")).park(.headline, 600).frame(minWidth: 96, minHeight: 48)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("walk.close")
        } else {
            PlainButton(filled: true, action: close) {
                Text(text("walk_done")).frame(maxWidth: .infinity)
            }
            .accessibilityIdentifier("walk.close")
        }
    }

    private func close() { model.guide.finished = nil }
}

/// A blaze-yellow blot that grows its points: sunny when liked, four when not, nine on arrival.
private struct Badge<Content: View>: View {
    let walk: Walk
    @ViewBuilder var content: Content
    @State private var grown = false
    @Environment(\.accessibilityReduceMotion) var still

    var body: some View {
        let lobes = walk.liked == true ? 8 : walk.liked == false ? 4 : walk.arrived ? 9 : 4
        let depth: CGFloat = walk.liked == nil && !walk.arrived ? 0.06 : 0.12
        let fill = walk.arrived ? Sign.blaze.color : Sign.sheetHigh.color
        ZStack {
            Blot(lobes: lobes, depth: grown || still ? depth : 0)
                .fill(fill)
                .rotationEffect(.degrees(grown || still ? 0 : -40))
            content.foregroundStyle(walk.arrived ? Sign.onBlaze.color : Sign.ink.color)
        }
        .aspectRatio(1, contentMode: .fit)
        .animation(still ? nil : .plate, value: grown)
        .animation(still ? nil : .plate, value: depth)
        .onAppear { grown = true }
    }
}

private struct Blot: Shape {
    var lobes: Int
    var depth: CGFloat

    var animatableData: CGFloat {
        get { depth }
        set { depth = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let r = min(rect.width, rect.height) / 2
        for i in 0..<180 {
            let a = CGFloat(i) / 180 * 2 * .pi
            let k = r * (1 - depth * (1 - cos(CGFloat(lobes) * a)) / 2)
            let p = CGPoint(x: rect.midX + k * sin(a), y: rect.midY - k * cos(a))
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }
}
