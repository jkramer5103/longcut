import MapLibre
import SwiftUI

enum MapMove: Equatable {
    case center(LatLon, zoom: Double)
    case fit([LatLon])
}

/// What the controls cover of the map, inside the safe area.
struct MapInset: Equatable {
    var left: CGFloat = 0
    var top: CGFloat = 0
    var bottom: CGFloat = 0
}

/// A new `id` moves the camera, else the user keeps it.
struct CameraRequest: Equatable {
    let id: Int
    let camera: MapMove
}

struct MapView: UIViewRepresentable {
    let regions: [MapFiles]
    let routes: [MapRoute]
    let marks: [Mark]
    /// The chosen route draws itself in when it is new.
    let reveal: Bool
    let camera: CameraRequest?
    let following: Bool
    let showsUser: Bool
    let inset: MapInset
    @Environment(\.colorScheme) var scheme

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SignMapView {
        // A style from the start: without one MapLibre fetches its demo style from the network.
        let map = SignMapView(frame: .zero, styleJSON: MapStyle.json(dark: scheme == .dark, regions: regions))
        context.coordinator.style = StyleKey(dark: scheme == .dark, regions: regions)
        map.delegate = context.coordinator
        map.logoView.isHidden = true
        // The credit of OpenStreetMap has to stay in sight.
        map.attributionButtonPosition = .bottomLeft
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        map.setCenter(CLLocationCoordinate2D(latitude: 30, longitude: 0), zoomLevel: 1, animated: false)
        map.accessibilityLabel = text("map_label")
        return map
    }

    func updateUIView(_ map: SignMapView, context: Context) {
        let state = context.coordinator
        let key = StyleKey(dark: scheme == .dark, regions: regions)
        if state.style != key {
            state.style = key
            map.styleJSON = MapStyle.json(dark: key.dark, regions: regions)
        }
        if state.marks != marks {
            state.marks = marks
            state.drawMarks(map)
        }
        state.show(routes, reveal: reveal, on: map)
        map.tintColor = UIColor(hex: Sign.water.hex(key.dark))
        if map.showsUserLocation != showsUser { map.showsUserLocation = showsUser }
        map.attributionButtonMargins = CGPoint(x: inset.left + 16, y: inset.bottom + 14)
        // Without a region there is no map to credit.
        map.attributionButton.isHidden = regions.isEmpty
        if let camera, !following {
            // A route is fitted again when the panel has grown around it.
            let refit = if case .fit = camera.camera { inset != state.inset } else { false }
            if camera.id != state.moved || refit {
                state.moved = camera.id
                state.inset = inset
                map.whenSized { apply(camera.camera, to: map) }
            }
        }
        if following != state.following {
            state.following = following
            if following {
                if case .center(let at, let zoom)? = camera?.camera {
                    map.setCenter(CLLocationCoordinate2D(latitude: at[0], longitude: at[1]), zoomLevel: zoom, animated: false)
                }
                map.userTrackingMode = .followWithCourse
            } else {
                map.userTrackingMode = .none
                map.resetNorth()
            }
        }
    }

    private func apply(_ camera: MapMove, to map: MLNMapView) {
        switch camera {
        case .center(let at, let zoom):
            map.setCenter(CLLocationCoordinate2D(latitude: at[0], longitude: at[1]), zoomLevel: zoom, animated: false)
        case .fit(let points):
            guard let lat = points.map({ $0[0] }).min(), let north = points.map({ $0[0] }).max(),
                  let lon = points.map({ $0[1] }).min(), let east = points.map({ $0[1] }).max() else { return }
            let bounds = MLNCoordinateBounds(sw: CLLocationCoordinate2D(latitude: lat, longitude: lon),
                                             ne: CLLocationCoordinate2D(latitude: north, longitude: east))
            // The destination flag stands on its point: it needs its own height above the way.
            var above = map.safeAreaInsets.top + inset.top + 56
            var below = map.safeAreaInsets.bottom + inset.bottom + 28
            // With large text the controls can cover nearly everything: keep a strip to fit into.
            let most = map.bounds.height * 0.8
            if above + below > most {
                let k = most / (above + below)
                above *= k
                below *= k
            }
            let left = min(inset.left + 28, map.bounds.width * 0.6)
            let padding = UIEdgeInsets(top: above, left: left, bottom: below, right: 28)
            map.setVisibleCoordinateBounds(bounds, edgePadding: padding, animated: false, completionHandler: nil)
        }
    }

    struct StyleKey: Equatable {
        let dark: Bool
        let regions: [MapFiles]
    }

    @MainActor final class Coordinator: NSObject, @preconcurrency MLNMapViewDelegate {
        var style: StyleKey?
        var routes: [MapRoute] = []
        var marks: [Mark] = []
        var moved = -1
        var inset = MapInset()
        var following = false
        /// The line that has drawn itself in, or is doing so, and how far it got.
        private var line: [LatLon] = []
        private var upTo = Double.greatestFiniteMagnitude
        private var drawing: Task<Void, Never>?

        func show(_ new: [MapRoute], reveal: Bool, on map: MLNMapView) {
            if new == routes { return }
            routes = new
            let chosen = new.first { $0.selected }?.route.line ?? []
            if !reveal || chosen != line {
                drawing?.cancel()
                drawing = nil
                upTo = .greatestFiniteMagnitude
            }
            if reveal, chosen != line, chosen.count > 1, !UIAccessibility.isReduceMotionEnabled {
                let length = running(chosen).last ?? 0
                upTo = 0
                drawing = Task { [weak self, weak map] in
                    // The camera sets off first.
                    try? await Task.sleep(for: .milliseconds(300))
                    for step in 1...30 {
                        if Task.isCancelled { return }
                        guard let self, let map else { return }
                        let rest = 1 - Double(step) / 30
                        self.upTo = step == 30 ? .greatestFiniteMagnitude : length * (1 - rest * rest * rest)
                        self.draw(map)
                        try? await Task.sleep(for: .milliseconds(30))
                    }
                }
            }
            line = reveal ? chosen : []
            draw(map)
        }

        private func set(_ data: Data, _ id: String, _ map: MLNMapView) {
            guard let source = map.style?.source(withIdentifier: id) as? MLNShapeSource else { return }
            source.shape = try? MLNShape(data: data, encoding: String.Encoding.utf8.rawValue)
        }

        func draw(_ map: MLNMapView) {
            var shown = routes
            for i in shown.indices where shown[i].selected { shown[i].to = min(shown[i].to, upTo) }
            set(routesJson(shown), routeSource, map)
        }

        func drawMarks(_ map: MLNMapView) { set(marksJson(marks), placeSource, map) }

        func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
            for (name, image) in mapImages(dark: self.style?.dark ?? false) { style.setImage(image, forName: name) }
            draw(mapView)
            drawMarks(mapView)
        }
    }
}

private let poiKinds = ["viewpoint", "beach", "park", "historic", "attraction", "water", "church", "art", "peak", "square", "cafe",
                        "drinking_water", "toilets", "lighthouse", "bench"]

/// The pictures of the marks: the destination as a small fingerpost and a diamond per kind of place.
private func mapImages(dark: Bool) -> [(String, UIImage)] {
    let ink = UIColor(hex: Sign.ink.hex(dark)), sheet = UIColor(hex: Sign.sheet.hex(dark))
    let blaze = UIColor(hex: Sign.blaze.hex(dark)), onBlaze = UIColor(hex: Sign.onBlaze.hex(dark))
    func polygon(_ points: [(CGFloat, CGFloat)]) -> UIBezierPath {
        let path = UIBezierPath()
        for (i, p) in points.enumerated() {
            if i == 0 { path.move(to: CGPoint(x: p.0, y: p.1)) } else { path.addLine(to: CGPoint(x: p.0, y: p.1)) }
        }
        path.close()
        path.lineJoinStyle = .round
        return path
    }
    func paint(_ path: UIBezierPath, fill: UIColor, stroke: UIColor, width: CGFloat) {
        fill.setFill()
        path.fill()
        stroke.setStroke()
        path.lineWidth = width
        path.stroke()
    }
    var images = poiKinds.map { kind -> (String, UIImage) in
        let image = UIGraphicsImageRenderer(size: CGSize(width: 36, height: 36)).image { _ in
            paint(polygon([(18, 3), (33, 18), (18, 33), (3, 18)]), fill: sheet, stroke: ink, width: 1.8)
            UIImage(named: placeIcon(kind))?.withTintColor(ink, renderingMode: .alwaysOriginal).draw(in: CGRect(x: 9.5, y: 9.5, width: 17, height: 17))
        }
        return ("poi-\(kind)", image)
    }
    // The post stands exactly on the destination (bottom middle of the picture).
    let pin = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 54)).image { _ in
        ink.setFill()
        UIBezierPath(roundedRect: CGRect(x: 29.5, y: 4, width: 5, height: 50), cornerRadius: 1.5).fill()
        paint(polygon([(14, 10), (48, 10), (57, 21), (48, 32), (14, 32)]), fill: blaze, stroke: blaze, width: 4)
        onBlaze.setFill()
        polygon([(31, 14), (38, 21), (31, 28), (24, 21)]).fill()
    }
    images.append(("pin", pin))
    return images
}

/// Camera moves wait until the view has a size.
final class SignMapView: MLNMapView {
    private var pending: (() -> Void)?

    func whenSized(_ action: @escaping () -> Void) {
        if bounds.width > 0 { action() } else { pending = action }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.width > 0, let action = pending {
            pending = nil
            action()
        }
    }
}
