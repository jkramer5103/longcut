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
    /// The building being chosen.
    let outline: [LatLon]
    /// Places whose mark can be tapped, and what a tap on one does, by its index.
    let places: [LatLon]
    let onPlace: (Int) -> Void
    /// Set while a place is chosen on the map: every tap then picks.
    let onPick: ((Picked) -> Void)?
    let onLongPress: (LatLon) -> Void
    /// The map has come to rest, with its middle.
    let onIdle: (LatLon) -> Void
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
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        // Only once the map's own taps have passed, so that a double tap still zooms.
        for other in map.gestureRecognizers ?? [] where other is UITapGestureRecognizer { tap.require(toFail: other) }
        map.addGestureRecognizer(tap)
        map.addGestureRecognizer(UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pressed(_:))))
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
        state.places = places
        state.onPlace = onPlace
        state.onPick = onPick
        state.onLongPress = onLongPress
        state.onIdle = onIdle
        if state.outline != outline {
            state.outline = outline
            state.drawOutline(map)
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
        var outline: [LatLon] = []
        var places: [LatLon] = []
        var onPlace: (Int) -> Void = { _ in }
        var onPick: ((Picked) -> Void)?
        var onLongPress: (LatLon) -> Void = { _ in }
        var onIdle: (LatLon) -> Void = { _ in }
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
        func drawOutline(_ map: MLNMapView) { set(polygonJson(outline), pickSource, map) }

        @objc func tapped(_ gesture: UITapGestureRecognizer) {
            guard let map = gesture.view as? MLNMapView else { return }
            let point = gesture.location(in: map)
            if let onPick {
                let at = map.convert(point, toCoordinateFrom: map)
                if let ring = building(map, point, [at.latitude, at.longitude]) {
                    onPick(Picked(at: centroid(ring), ring: ring))
                } else {
                    // No building hit: the tapped point counts.
                    onPick(Picked(at: [at.latitude, at.longitude]))
                }
                return
            }
            // The mark nearest to the finger, at most 32 points away.
            let near = places.enumerated().map { i, p -> (Int, CGFloat) in
                let on = map.convert(CLLocationCoordinate2D(latitude: p[0], longitude: p[1]), toPointTo: map)
                return (i, hypot(on.x - point.x, on.y - point.y))
            }
            if let hit = near.filter({ $0.1 <= 32 }).min(by: { $0.1 < $1.1 }) { onPlace(hit.0) }
        }

        @objc func pressed(_ gesture: UILongPressGestureRecognizer) {
            guard gesture.state == .began, let map = gesture.view as? MLNMapView else { return }
            let at = map.convert(gesture.location(in: map), toCoordinateFrom: map)
            onLongPress([at.latitude, at.longitude])
        }

        /// Outline of the building under the finger, from the drawn tiles.
        private func building(_ map: MLNMapView, _ point: CGPoint, _ here: LatLon) -> [LatLon]? {
            let layers = Set((map.style?.layers ?? []).map(\.identifier).filter { $0.hasPrefix("building@") })
            if layers.isEmpty { return nil }
            var polygons: [MLNPolygon] = []
            for feature in map.visibleFeatures(at: point, styleLayerIdentifiers: layers) {
                if let one = feature as? MLNPolygonFeature { polygons.append(one) }
                if let many = feature as? MLNMultiPolygonFeature { polygons += many.polygons }
            }
            let rings = polygons.map { p in
                (0..<Int(p.pointCount)).map { i -> LatLon in [p.coordinates[i].latitude, p.coordinates[i].longitude] }
            }
            return rings.first { inside($0, here) }
        }

        func mapView(_ mapView: MLNMapView, regionDidChangeAnimated animated: Bool) {
            onIdle([mapView.centerCoordinate.latitude, mapView.centerCoordinate.longitude])
        }

        func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
            for (name, image) in mapImages(dark: self.style?.dark ?? false) { style.setImage(image, forName: name) }
            draw(mapView)
            drawMarks(mapView)
            drawOutline(mapView)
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
    images += SHOP_ICONS.map { kind -> (String, UIImage) in
        let image = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32)).image { _ in
            paint(UIBezierPath(roundedRect: CGRect(x: 4, y: 4, width: 24, height: 24), cornerRadius: 5), fill: sheet, stroke: ink, width: 1.8)
            shopGlyph(kind, ink: ink)
        }
        return ("shop-\(kind)", image)
    }
    return images
}

/// The sign on the square of a shop, the same lines as on Android.
private func shopGlyph(_ kind: String, ink: UIColor) {
    let path = UIBezierPath()
    func open(_ points: [(CGFloat, CGFloat)]) {
        for (i, p) in points.enumerated() {
            if i == 0 { path.move(to: CGPoint(x: p.0, y: p.1)) } else { path.addLine(to: CGPoint(x: p.0, y: p.1)) }
        }
    }
    func closed(_ points: [(CGFloat, CGFloat)]) {
        open(points)
        path.close()
    }
    var filled = false
    switch kind {
    case "supermarket":
        closed([(9, 14), (23, 14), (21, 23), (11, 23)])
        open([(12, 14), (15, 9)])
        open([(20, 14), (17, 9)])
    case "bakery":
        path.append(UIBezierPath(roundedRect: CGRect(x: 8, y: 12, width: 16, height: 10), cornerRadius: 5))
        open([(14, 12), (12, 17)])
        open([(20, 12), (18, 17)])
    case "pharmacy":
        filled = true
        closed([(13, 9), (19, 9), (19, 13), (23, 13), (23, 19), (19, 19), (19, 23), (13, 23), (13, 19), (9, 19), (9, 13), (13, 13)])
    case "fuel":
        closed([(10, 9), (18, 9), (18, 23), (10, 23)])
        open([(10, 14), (18, 14)])
        open([(18, 17), (22, 19), (22, 11)])
    case "charging":
        filled = true
        closed([(18, 7), (10, 18), (15, 18), (14, 25), (22, 14), (17, 14)])
    default:
        closed([(10, 13), (22, 13), (22, 23), (10, 23)])
        open([(13, 13), (13, 9), (19, 9), (19, 13)])
    }
    path.lineWidth = 2
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    if filled {
        ink.setFill()
        path.fill()
    } else {
        ink.setStroke()
        path.stroke()
    }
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
