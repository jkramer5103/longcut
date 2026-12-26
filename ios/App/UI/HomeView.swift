// The controls over the map while nothing is planned, the twin of ui/home/HomeContent.kt and HomeOverlay.kt:
// search and saved places on top, locate, round trips and the toolbar below.
import SwiftUI

extension Profile {
    var go: String {
        switch self {
        case .foot: "route_go_foot"
        case .car: "route_go_car"
        default: "route_go_ride"
        }
    }
}

private let roundMinutes = [30, 60, 90]

struct HomeView: View {
    @Bindable var model: AppModel
    let height: CGFloat
    @State private var menuOpen = false
    @State private var bottomHeight: CGFloat = 0
    @Environment(\.openURL) var openURL

    var body: some View {
        ZStack(alignment: .top) {
            if menuOpen {
                Color.clear.contentShape(Rectangle()).onTapGesture { menuOpen = false }
            }
            VStack(spacing: 8) {
                VStack(spacing: 8) {
                    searchButton
                    FitScroll(most: max(80, height - bottomHeight - 100)) { top }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { model.mapInset.top = $0 + 8 }
                Spacer(minLength: 0)
                bottom.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bottomHeight = $0 }
            }
            .frame(maxWidth: 600)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
    }

    /// Looks like a field and opens the search page.
    private var searchButton: some View {
        Button { model.open(.search()) } label: {
            HStack(spacing: 12) {
                Icon("ic_search")
                Text(text("search_hint")).park().multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Sign.ink.color)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: 56)
            .background {
                RoundedRectangle(cornerRadius: 12).fill(Sign.sheet.color).hardShadow()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("search.open")
    }

    private var top: some View {
        VStack(spacing: 12) {
            spotRow
            if model.ai != nil { wishButton }
            noticeBar
        }
        .padding(.bottom, 2)
    }

    private var wishButton: some View {
        PlainButton(action: { model.open(.wish) }) { Text(text("ai_wish_title")).frame(maxWidth: .infinity) }
            .background(Sign.sheet.color, in: RoundedRectangle(cornerRadius: 12))
            .accessibilityIdentifier("wish.open")
    }

    // MARK: Saved places

    private var places: [(icon: String, name: String, hit: Hit)] {
        var all: [(icon: String, name: String, hit: Hit)] = []
        for spot in Spot.allCases {
            if let hit = model.store.spots[spot] { all.append((icon: "ic_\(spot.rawValue)", name: text("spot_\(spot.rawValue)"), hit: hit)) }
        }
        all += model.store.favourites.map { (icon: "ic_place", name: $0.name, hit: $0) }
        return all
    }

    @ViewBuilder private var spotRow: some View {
        if !places.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(places.enumerated()), id: \.offset) { _, place in
                        PlainButton(action: { model.goTo(place.hit) }) {
                            Icon(place.icon, 22)
                            Text(place.name)
                        }
                        .background(Sign.sheet.color, in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
        }
    }

    // MARK: Notice

    private var found: Access { model.positionAccess }

    @ViewBuilder private var noticeBar: some View {
        if let n = notice(found, model.location.fix, model.metas, model.dismissed) {
            if n == .searching {
                HStack(spacing: 12) {
                    Waiting()
                    Text(text("home_searching")).park(.headline, 600)
                }
                .padding(14)
                .background(Sign.sheet.color, in: RoundedRectangle(cornerRadius: 14))
            } else {
                note(n)
            }
        }
    }

    private func words(_ n: Notice) -> (text: String, action: String?) {
        switch n {
        case .noRegion: (text("home_no_region"), "home_load_region")
        case .ask: (text("home_ask"), "home_allow")
        case .blocked: (text("home_blocked"), "home_app_settings")
        case .approximate: (text("home_approximate"), "home_allow_precise")
        case .off: (text("home_off"), "home_turn_on")
        case .searching: (text("home_searching"), nil)
        case .outside: (text("home_outside"), "home_regions_show")
        case .inaccurate: (text("home_inaccurate", distance(model.location.fix?.acc ?? 0)), nil)
        case .longPress: (text("home_long_press"), nil)
        }
    }

    private func act(_ n: Notice) {
        switch n {
        case .noRegion, .outside: model.open(.regions)
        case .blocked, .off:
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        default: model.locate()
        }
    }

    private func note(_ n: Notice) -> some View {
        let said = words(n)
        return HStack(alignment: .top, spacing: 4) {
            VStack(alignment: .leading, spacing: 12) {
                Text(said.text).park()
                if let action = said.action {
                    PlainButton(filled: true, action: { act(n) }) { Text(text(action)) }
                }
            }
            .padding(.top, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Without a region nothing works, this hint stays.
            if n != .noRegion {
                IconTap(icon: "ic_close", label: "close") { model.dismiss(n) }
            }
        }
        .foregroundStyle(Sign.ink.color)
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .padding(.bottom, 12)
        .background {
            RoundedRectangle(cornerRadius: 14).fill(Sign.sheet.color).hardShadow()
        }
    }

    // MARK: Bottom

    private var bottom: some View {
        VStack(alignment: .trailing, spacing: 12) {
            HStack(alignment: .bottom, spacing: 12) {
                if !menuOpen {
                    MapButton(icon: "ic_satellite", label: satellite ? "map_plain" : "map_satellite", tint: satellite ? Sign.water : Sign.ink) {
                        model.update { $0.satellite.toggle() }
                    }
                    .accessibilityIdentifier("satellite")
                    MapButton(icon: "ic_locate", label: "home_locate", tint: found == .found ? Sign.ink : Sign.post) { model.locate() }
                }
                if !model.metas.isEmpty { roundMenu }
            }
            toolBoard.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { model.mapInset = MapInset(top: model.mapInset.top, bottom: $0 + 8) }
        }
    }

    private var satellite: Bool { model.store.settings.satellite }

    /// "Just head out": opened, the durations hang on the post as plates.
    private var roundMenu: some View {
        VStack(alignment: .trailing, spacing: 4) {
            if menuOpen {
                FitScroll(most: max(120, height - 220)) {
                    PostColumn {
                        ForEach(Array(roundMinutes.enumerated()), id: \.offset) { i, min in
                            Button { round(min) } label: {
                                Plate {
                                    Icon("ic_clock")
                                    Text(text("home_minutes", min)).park(.title3, 750)
                                }
                            }
                            .buttonStyle(PlateStyle())
                            .swingIn(i)
                            .accessibilityIdentifier("round.\(min)")
                        }
                    }
                }
                .frame(maxWidth: 280)
            }
            PlainButton(filled: true, action: { menuOpen.toggle() }) {
                Icon(menuOpen ? "ic_close" : "ic_loop", 26)
                Text(text("home_round"))
            }
            .accessibilityValue(text(menuOpen ? "home_menu_open" : "home_menu_closed"))
            .accessibilityIdentifier("round.menu")
        }
    }

    private func round(_ min: Int) {
        menuOpen = false
        // Without a position there would only be "no position"; rather offer the way to it.
        if found == .found || found == .searching { model.roundTrip(min) } else { model.locate() }
    }

    private var toolBoard: some View {
        let options = Profile.allCases.map { Option(value: $0, label: text($0.label), icon: $0.icon) }
        return HStack(spacing: 6) {
            BoardPicker(options: options, selected: model.profile, iconsOnly: true) { model.profile = $0 }
            IconTap(icon: "ic_history", label: "home_walks") { model.open(.walks) }
                .accessibilityIdentifier("walks")
            IconTap(icon: "ic_map", label: "home_regions") { model.open(.regions) }
                .accessibilityIdentifier("regions")
        }
        .padding(6)
        .background {
            RoundedRectangle(cornerRadius: 14).fill(Sign.sheet.color).hardShadow()
        }
    }
}
