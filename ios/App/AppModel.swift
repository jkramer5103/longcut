// What the screens show: region list, search, routes, guidance.
import Foundation
import Observation

@MainActor @Observable
final class AppModel {
    let regions = RegionStore()
    let location = Location()
    private let core: Core

    private(set) var metas: [Meta] = []
    var profile: Profile = Profile(rawValue: UserDefaults.standard.string(forKey: "profile") ?? "") ?? .foot {
        didSet {
            UserDefaults.standard.set(profile.rawValue, forKey: "profile")
            plan()
        }
    }
    var query = ""
    private(set) var hits: [Hit] = []
    private(set) var searched = false
    private(set) var destination: Hit?
    private(set) var roundMinutes: Int?
    private(set) var routes: [Route] = []
    private(set) var selected = 0
    private(set) var busy = false
    /// A key of Localizable.xcstrings.
    private(set) var problem: String?
    private(set) var camera: CameraRequest?
    /// The routes as the map draws them.
    private(set) var drawn: Data = MapStyle.geojson([], selected: 0, to: nil)
    private(set) var guide: Guide?
    /// Of the panel at the bottom: the map keeps the route and its credit above it.
    var panelHeight: CGFloat = 0
    private var planning: Task<Void, Never>?

    var mapFiles: [MapFiles] { regions.installed.compactMap(\.files) }

    init() {
        // After RegionStore has tidied up.
        core = Core(root: RegionStore.root)
        regions.onChange = { [weak self] in self?.reload() }
        reload()
    }

    private func move(_ to: Camera) {
        camera = CameraRequest(id: (camera?.id ?? 0) + 1, camera: to)
    }

    /// The own position if a region holds it, else the first region.
    func home() {
        guard routes.isEmpty, guide == nil else { return }
        if let at = location.at, metas.contains(where: { $0.covers(at) }) {
            move(.center(at, zoom: 14))
        } else if let b = metas.first?.bbox {
            move(.center([(b[0] + b[2]) / 2, (b[1] + b[3]) / 2], zoom: 11))
        }
    }

    func locate() {
        if let at = location.at { move(.center(at, zoom: 15)) } else { location.start() }
    }

    private func reload() {
        // Quick: the core only maps the files.
        metas = (try? core.ask("reload", Nothing())) ?? []
        clear()
    }

    func search() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        searched = false
        guard q.count >= 2 else { hits = []; return }
        try? await Task.sleep(for: .milliseconds(200))
        if Task.isCancelled { return }
        let near = location.at ?? metas.first.map { [($0.bbox[0] + $0.bbox[2]) / 2, ($0.bbox[1] + $0.bbox[3]) / 2] }
        let found: [Hit]? = try? await core.call("search", SearchReq(q: q, near: near))
        if Task.isCancelled { return }
        hits = found ?? []
        searched = true
    }

    func go(to hit: Hit) {
        destination = hit
        roundMinutes = nil
        query = ""
        hits = []
        plan()
    }

    func round(minutes: Int) {
        roundMinutes = minutes
        destination = nil
        plan()
    }

    func clear() {
        destination = nil
        roundMinutes = nil
        plan()
        home()
    }

    func select(_ i: Int) {
        selected = i
        show()
    }

    private func show() {
        drawn = MapStyle.geojson(routes, selected: selected, to: destination?.at)
        if routes.indices.contains(selected) { move(.fit(routes[selected].line)) }
    }

    /// Only the latest request counts.
    private func plan() {
        planning?.cancel()
        routes = []
        selected = 0
        problem = nil
        busy = false
        show()
        guard destination != nil || roundMinutes != nil else { return }
        guard let from = location.at else {
            problem = "route_no_location"
            return
        }
        busy = true
        let time = Int(Date().timeIntervalSince1970)
        let to = destination?.at, minutes = roundMinutes, profile = profile, core = core
        planning = Task {
            do {
                let answer: Routes
                if let to {
                    answer = try await core.call("route", RouteReq(from: from, to: to, profile: profile, time: time))
                } else {
                    let req = RoundReq(from: from, profile: profile, time: time, durS: Double(minutes ?? 30) * 60, seed: .random(in: 0..<10_000))
                    answer = try await core.call("round", req)
                }
                if Task.isCancelled { return }
                routes = answer.routes
                show()
            } catch {
                if Task.isCancelled { return }
                let code = (error as? CoreError)?.code ?? "internal"
                switch code {
                case "outside_region": problem = "err_outside"
                case "no_route" where to == nil: problem = "route_err_round"
                case "no_way_start", "no_way_end", "no_route", "too_close", "too_far": problem = "err_\(code)"
                default: problem = "err_internal"
                }
            }
            busy = false
        }
    }

    func startGuide() {
        guard routes.indices.contains(selected),
              let started = Guide(core: core, location: location, route: routes[selected], profile: profile) else { return }
        move(.center(location.at ?? routes[selected].line[0], zoom: 17))
        guide = started
    }

    func stopGuide() {
        guide?.stop()
        guide = nil
        clear()
    }
}
