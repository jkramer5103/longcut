import MapLibre
import SwiftUI

enum MapMove: Equatable {
    case center(LatLon, zoom: Double)
    case fit([LatLon])
}

/// A new `id` moves the camera, else the user keeps it.
struct CameraRequest: Equatable {
    let id: Int
    let camera: MapMove
}

struct MapView: UIViewRepresentable {
    let regions: [MapFiles]
    let routes: Data
    let camera: CameraRequest?
    let following: Bool
    let showsUser: Bool
    /// Height of the panel over the bottom of the map.
    let inset: CGFloat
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
        if state.routes != routes {
            state.routes = routes
            state.draw(map)
        }
        map.tintColor = UIColor(hex: Sign.water.hex(key.dark))
        if map.showsUserLocation != showsUser { map.showsUserLocation = showsUser }
        map.attributionButtonMargins = CGPoint(x: 16, y: inset + 14)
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
            // Search field above, the panel of the routes below.
            let below = min(inset + map.safeAreaInsets.bottom + 40, map.bounds.height * 0.66)
            let padding = UIEdgeInsets(top: 140, left: 48, bottom: below, right: 48)
            map.setVisibleCoordinateBounds(bounds, edgePadding: padding, animated: false, completionHandler: nil)
        }
    }

    struct StyleKey: Equatable {
        let dark: Bool
        let regions: [MapFiles]
    }

    @MainActor final class Coordinator: NSObject, @preconcurrency MLNMapViewDelegate {
        var style: StyleKey?
        var routes = Data()
        var moved = -1
        var inset: CGFloat = 0
        var following = false

        func draw(_ map: MLNMapView) {
            guard let source = map.style?.source(withIdentifier: routeSource) as? MLNShapeSource else { return }
            source.shape = try? MLNShape(data: routes, encoding: String.Encoding.utf8.rawValue)
        }

        func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) { draw(mapView) }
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
