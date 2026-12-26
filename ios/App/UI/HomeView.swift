// Map screen: search on top, below it destination, profile and the route plates.
import SwiftUI

extension Profile {
    var symbol: String {
        switch self {
        case .foot: "figure.walk"
        case .bike: "bicycle"
        case .scooter: "scooter"
        case .car: "car.fill"
        }
    }
    var go: String {
        switch self {
        case .foot: "route_go_foot"
        case .car: "route_go_car"
        default: "route_go_ride"
        }
    }
}

struct HomeView: View {
    @Bindable var model: AppModel
    let height: CGFloat
    let regions: () -> Void
    @State var platesHeight: CGFloat = 0
    @FocusState var typing: Bool

    var body: some View {
        VStack(spacing: 8) {
            searchBar
            if !model.query.isEmpty {
                results
                Spacer(minLength: 0)
            } else {
                Spacer(minLength: 0)
                HStack {
                    Spacer()
                    MapButton(symbol: "location", label: "home_locate") { model.locate() }
                }
                panel
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .task(id: model.query) { await model.search() }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            HStack {
                TextField(text("search_hint"), text: $model.query)
                    .park()
                    .focused($typing)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .accessibilityIdentifier("search")
                if !model.query.isEmpty {
                    Button { model.query = "" } label: { Image(systemName: "xmark").frame(minWidth: 44, minHeight: 44) }
                        .accessibilityLabel(text("search_clear"))
                }
            }
            .foregroundStyle(Sign.ink.color)
            .padding(.leading, 14)
            .frame(minHeight: 48)
            .background {
                RoundedRectangle(cornerRadius: 12).fill(Sign.sheet.color)
                    .shadow(color: Sign.onBlaze.color.opacity(0.18), radius: 0, x: 0, y: 2)
            }
            MapButton(symbol: "square.and.arrow.down", label: "home_regions", action: regions)
                .accessibilityIdentifier("regions")
        }
    }

    @ViewBuilder private var results: some View {
        if model.metas.isEmpty {
            note("search_no_region")
        } else if model.searched && model.hits.isEmpty {
            note("search_none")
        } else if !model.hits.isEmpty {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(model.hits.enumerated()), id: \.offset) { _, hit in
                        Button {
                            typing = false
                            model.go(to: hit)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(hit.name).park(.headline, 700)
                                let sub = [hit.area, hit.distM.map(distance) ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
                                if !sub.isEmpty { Text(sub).park(.subheadline).foregroundStyle(Sign.post.color) }
                            }
                            .foregroundStyle(Sign.ink.color)
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("hit")
                        Divider()
                    }
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .background(Sign.sheet.color, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private func note(_ key: String) -> some View {
        Text(text(key))
            .park()
            .foregroundStyle(Sign.ink.color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Sign.sheet.color, in: RoundedRectangle(cornerRadius: 12))
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 10) {
            if model.metas.isEmpty {
                Text(text("search_no_region")).park()
                Button(action: regions) {
                    Plate { Text(text("home_regions_show")).park(.title3, 750) }
                }
            } else {
                if let to = model.destination {
                    heading(to.name)
                } else if model.roundMinutes != nil {
                    heading(text("kind_round"))
                }
                profiles
                if let problem = model.problem {
                    Text(text(problem)).park().foregroundStyle(Sign.rowan.color)
                }
                if model.busy {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 56)
                } else if !model.routes.isEmpty {
                    // As high as the plates, scrolling only if they do not fit (large text).
                    ScrollView {
                        plates.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { platesHeight = $0 }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(height: min(platesHeight, height * 0.45))
                    Button { model.startGuide() } label: {
                        Plate { Text(text(model.profile.go)).park(.title3, 750) }
                    }
                    .accessibilityIdentifier("start")
                } else if model.destination == nil {
                    rounds
                }
            }
        }
        .foregroundStyle(Sign.ink.color)
        .padding(14)
        .frame(maxWidth: 520)
        .background(Sign.ground.color, in: RoundedRectangle(cornerRadius: 20))
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { model.panelHeight = $0 }
    }

    private func heading(_ title: String) -> some View {
        HStack {
            Text(title).park(.title3, 750).lineLimit(2)
            Spacer()
            Button { model.clear() } label: { Image(systemName: "xmark").frame(minWidth: 48, minHeight: 48) }
                .accessibilityLabel(text("close"))
                .accessibilityIdentifier("clear")
        }
    }

    private var profiles: some View {
        HStack(spacing: 8) {
            ForEach(Profile.allCases, id: \.self) { p in
                Button { model.profile = p } label: {
                    Image(systemName: p.symbol)
                        .font(.title3)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(model.profile == p ? Sign.sheetHigh.color : .clear, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(model.profile == p ? Sign.ink.color : Sign.post.color.opacity(0.4), lineWidth: model.profile == p ? 2 : 1))
                }
                .accessibilityLabel(text("profile_\(p.rawValue)"))
                .accessibilityAddTraits(model.profile == p ? .isSelected : [])
            }
        }
    }

    private var rounds: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text("home_round")).park(.headline, 600)
            HStack(spacing: 8) {
                ForEach([20, 30, 45, 60], id: \.self) { min in
                    Button { model.round(minutes: min) } label: {
                        Text(text("route_minutes_option", min))
                            .park(.body, 700)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(Sign.sheetHigh.color, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .accessibilityIdentifier("round.\(min)")
                }
            }
        }
    }

    private var plates: some View {
        VStack(spacing: 8) {
            ForEach(Array(model.routes.enumerated()), id: \.offset) { i, route in
                let on = i == model.selected
                Button { model.select(i) } label: {
                    Plate(point: on ? .right : .none, fill: on ? Sign.blaze : Sign.sheetHigh, ink: on ? Sign.onBlaze : Sign.ink) {
                        RouteLines(route: route, warnings: on)
                    }
                }
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("route.\(route.kind.rawValue)")
            }
        }
        .padding(.bottom, 2)
    }
}

/// What a plate says about a route: time first, then the reasons from the route data.
private struct RouteLines: View {
    let route: Route
    let warnings: Bool

    var body: some View {
        Blaze(kind: route.kind)
        VStack(alignment: .leading, spacing: 1) {
            // Side by side, or stacked when the text is large: the time never breaks.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) { time; kind }
                VStack(alignment: .leading, spacing: 0) { time; kind }
            }
            Text("\(distance(route.lenM))  ↑ \(distance(route.upM))").park(.subheadline)
            let why = route.why.prefix(2).map { text("route_why_\($0.k)", distance($0.m)) }.joined(separator: " · ")
            if !why.isEmpty { Text(why).park(.subheadline, 600) }
            if warnings {
                ForEach(route.warn, id: \.self) { Text(text("route_warn_\($0)")).park(.footnote) }
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var time: some View { Text(duration(route.durS)).park(.title2, 800).monospacedDigit().lineLimit(1) }
    private var kind: some View { Text(text("kind_\(route.kind.rawValue)")).park(.headline, 600) }
}
