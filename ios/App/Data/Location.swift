import CoreLocation
import Observation

@MainActor @Observable
final class Location: NSObject, CLLocationManagerDelegate {
    private(set) var last: CLLocation?
    private(set) var status: CLAuthorizationStatus = .notDetermined
    /// Only the approximate position is allowed.
    private(set) var reduced = false
    var onFix: ((CLLocation) -> Void)?
    private let manager = CLLocationManager()

    var allowed: Bool { status == .authorizedWhenInUse || status == .authorizedAlways }
    /// Allowed, and to the metre.
    var precise: Bool { allowed && !reduced }
    var fix: Fix? {
        last.map { Fix(at: [$0.coordinate.latitude, $0.coordinate.longitude], acc: max($0.horizontalAccuracy, 0), t: Int($0.timestamp.timeIntervalSince1970 * 1000)) }
    }
    var at: LatLon? { last.map { [$0.coordinate.latitude, $0.coordinate.longitude] } }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        status = manager.authorizationStatus
        reduced = manager.accuracyAuthorization == .reducedAccuracy
    }

    /// At app start: fixes if already allowed. The question itself waits for the welcome or a tap.
    func start() {
        if allowed { manager.startUpdatingLocation() }
    }

    /// The question of the welcome.
    func ask() { manager.requestWhenInUseAuthorization() }

    /// Asks for what is missing: first the permission, then the precise position for this use.
    /// False if one still has no precise position afterwards.
    func askPrecise() async -> Bool {
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
            while manager.authorizationStatus == .notDetermined {
                do { try await Task.sleep(for: .milliseconds(200)) } catch { return false }
            }
        }
        status = manager.authorizationStatus
        guard allowed else { return false }
        if manager.accuracyAuthorization == .reducedAccuracy {
            await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                // The key of NSLocationTemporaryUsageDescriptionDictionary.
                manager.requestTemporaryFullAccuracyAuthorization(withPurposeKey: "Guidance") { _ in done.resume() }
            }
        }
        reduced = manager.accuracyAuthorization == .reducedAccuracy
        if precise { manager.startUpdatingLocation() }
        return precise
    }

    /// A position of the last two minutes, else the next one within 12 seconds.
    func position() async -> LatLon? {
        if reduced { _ = await askPrecise() }
        // Not asked yet: no fix would come.
        if status == .notDetermined || status == .denied || status == .restricted || reduced { return nil }
        if let last, -last.timestamp.timeIntervalSinceNow < 120 { return at }
        let since = Date()
        // Standing still, no new fix comes by itself.
        manager.stopUpdatingLocation()
        manager.startUpdatingLocation()
        for _ in 0..<48 {
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return nil }
            if reduced { return nil }
            if let last, last.timestamp > since.addingTimeInterval(-10) { return at }
        }
        return nil
    }

    /// Guidance goes on with the screen off, "while using" is enough for that; nil ends it.
    func guide(_ profile: Profile?) {
        let on = profile != nil
        manager.desiredAccuracy = on ? kCLLocationAccuracyBestForNavigation : kCLLocationAccuracyNearestTenMeters
        // Every fix, as Android asks: each second, no minimum distance.
        manager.distanceFilter = kCLDistanceFilterNone
        switch profile {
        case .car: manager.activityType = .automotiveNavigation
        case .foot, .bike: manager.activityType = .fitness
        case .scooter: manager.activityType = .otherNavigation
        case nil: manager.activityType = .other
        }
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
        let coarse = manager.accuracyAuthorization == .reducedAccuracy
        MainActor.assumeIsolated {
            status = now
            reduced = coarse
            if allowed { self.manager.startUpdatingLocation() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}

extension CLLocation {
    /// What the core gets; nil for a position the receiver calls invalid.
    var fix: Fix? {
        guard horizontalAccuracy >= 0 else { return nil }
        return Fix(
            at: [coordinate.latitude, coordinate.longitude],
            acc: horizontalAccuracy,
            t: Int(timestamp.timeIntervalSince1970 * 1000),
            speed: speed >= 0 ? speed : nil,
            bearing: course >= 0 ? course : nil,
            elapsedMs: uptimeMs() - Int(max(-timestamp.timeIntervalSinceNow, 0) * 1000)
        )
    }
}
