// The round trip: duration, likes for this trip and the suggestions, the twin of ui/route/RouteRound.kt.
import SwiftUI

private let durations = [30, 60, 90]

struct RoundChoice: View {
    let min: Int
    let round: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let options = durations.map { Option(value: $0, label: text("route_minutes_option", $0)) }
        BoardPicker(options: options, selected: min, column: typeSize >= .accessibility3) { if $0 != min { round($0) } }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(text("route_duration"))
    }
}

/// The likes from the settings, offered where the question comes up: for this one trip.
struct TripLikes: View {
    let standing: Set<Like>
    let trip: Set<Like>
    let toggle: (Like) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text("route_likes_trip")).park(.subheadline, 700)
            // One row, so that the round found for these choices stays in view.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Like.allCases, id: \.self) { like in
                        // Those from the settings count anyway, so they cannot be switched off here.
                        let on = standing.contains(like) || trip.contains(like)
                        PlainButton(filled: on, action: { toggle(like) }) {
                            Icon(like.icon, 20)
                            Text(text(like.label))
                        }
                        .disabled(standing.contains(like))
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
        }
    }
}

struct RoundBody: View {
    let model: AppModel
    let plan: Plan
    let sunset: Int?
    let showPush: () -> Void

    var body: some View {
        if let route = plan.route {
            VStack(spacing: 8) {
                preview(route)
                if plan.routes.count > 1 { pager }
            }
            PlainButton(action: { model.otherRounds() }) {
                Icon("ic_refresh", 20)
                Text(text("route_other_rounds"))
            }
            .frame(maxWidth: .infinity)
            sun(route)
            Warnings(route: route, pushShown: model.pushShown == route, showPush: showPush)
            Details(route: route, round: true)
            if model.modelAccount != nil { DescribeWay(model: model, route: route).id(plan.picked) }
        }
    }

    /// One suggestion: the shape of the loop beside duration and distance. A tap shows it on the map again.
    private func preview(_ route: Route) -> some View {
        Button { model.showPlan() } label: {
            HStack(spacing: 20) {
                LoopShape(route: route)
                    .frame(maxWidth: .infinity)
                    .frame(height: 104)
                VStack(alignment: .leading, spacing: 0) {
                    Text(minutes(route.durS)).park(.title1, 800).monospacedDigit()
                    Text(distance(route.lenM)).park(.headline, 600)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("route.\(route.kind.rawValue)")
        .gesture(DragGesture(minimumDistance: 30).onEnded { drag in
            model.pick(plan.picked + (drag.translation.width < 0 ? 1 : -1))
        })
    }

    private var pager: some View {
        HStack(spacing: 8) {
            IconTap(icon: "ic_back", label: "route_prev") { model.pick(plan.picked - 1) }
                .disabled(plan.picked == 0)
            Text(text("route_suggestion", plan.picked + 1, plan.routes.count))
                .park(.subheadline, 700)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            IconTap(icon: "ic_back", label: "route_next") { model.pick(plan.picked + 1) }
                .scaleEffect(x: -1, y: 1)
                .disabled(plan.picked >= plan.routes.count - 1)
        }
    }

    @ViewBuilder private func sun(_ route: Route) -> some View {
        let now = Int(Date().timeIntervalSince1970)
        if let sunset, sunset >= now, Double(sunset) <= Double(now) + route.durS {
            HStack(spacing: 16) {
                Icon("ic_sun")
                Text(text("route_sunset", clock(sunset * 1000))).park()
            }
            .padding(.horizontal, 4)
            .accessibilityElement(children: .combine)
        }
    }
}

private struct LoopShape: View {
    let route: Route

    var body: some View {
        Canvas { context, size in
            let inset: CGFloat = 6
            let p = fitLine(route.line, Double(size.width - 2 * inset), Double(size.height - 2 * inset))
                .map { CGPoint(x: CGFloat($0.x) + inset, y: CGFloat($0.y) + inset) }
            if p.count < 2 { return }
            for (n, s) in route.segs.enumerated() {
                let end = n + 1 < route.segs.count ? route.segs[n + 1].i : p.count - 1
                if s.i < 0 || end <= s.i || end >= p.count { continue }
                var path = Path()
                path.addLines(Array(p[s.i...end]))
                context.stroke(path, with: .color(beautyTone(s.beauty).color), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
            context.fill(Path(ellipseIn: CGRect(x: p[0].x - 7, y: p[0].y - 7, width: 14, height: 14)), with: .color(.white))
            context.fill(Path(ellipseIn: CGRect(x: p[0].x - 4, y: p[0].y - 4, width: 8, height: 8)), with: .color(.black))
        }
        .accessibilityLabel(text("route_shape"))
    }
}
