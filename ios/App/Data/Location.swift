import CoreLocation
import Observation

@MainActor @Observable
final class Location: NSObject, CLLocationManagerDelegate {
    private(set) var last: CLLocation?
    private(set) var status: CLAuthorizationStatus = .notDetermined
    var onFix: ((CLLocation) -> Void)?
    private let manager = CLLocationManager()

    var allowed: Bool { status == .authorizedWhenInUse || status == .authorizedAlways }
    var at: LatLon? { last.map { [$0.coordinate.latitude, $0.coordinate.longitude] } }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        status = manager.authorizationStatus
    }

    func start() {
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
    }

    /// Guidance goes on with the screen off; "while using" is enough for that.
    func guide(_ on: Bool) {
        manager.desiredAccuracy = on ? kCLLocationAccuracyBestForNavigation : kCLLocationAccuracyNearestTenMeters
        manager.pausesLocationUpdatesAutomatically = !on
        manager.allowsBackgroundLocationUpdates = on
        manager.showsBackgroundLocationIndicator = on
        manager.stopUpdatingLocation()
        manager.startUpdatingLocation()
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let fix = locations.last else { return }
        MainActor.assumeIsolated {
            last = fix
            onFix?(fix)
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let now = manager.authorizationStatus
        MainActor.assumeIsolated {
            status = now
            if allowed { self.manager.startUpdatingLocation() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}
