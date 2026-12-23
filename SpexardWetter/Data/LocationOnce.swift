import CoreLocation
import Foundation

/// The rough location of the iPhone, asked once on a tap and rounded to two decimals (about 1 km).
/// Nothing is stored and nothing runs in the background.
@MainActor
final class LocationOnce: NSObject {
    enum Answer {
        case place(Place)
        case denied
        case failed
    }

    static let shared = LocationOnce()

    private let manager = CLLocationManager()
    private var waiting: CheckedContinuation<Answer, Never>?

    private override init() {
        super.init()
        manager.delegate = self
        // the weather model has a grid of about 2 km: no need for more
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func ask() async -> Answer {
        guard waiting == nil else { return .failed }
        return await withCheckedContinuation { continuation in
            waiting = continuation
            proceed(manager.authorizationStatus, first: true)
        }
    }

    private func proceed(_ status: CLAuthorizationStatus, first: Bool) {
        guard waiting != nil else { return }
        switch status {
        case .notDetermined:
            if first { manager.requestWhenInUseAuthorization() }
        case .authorizedWhenInUse, .authorizedAlways:
            manager.requestLocation()
        default:
            finish(.denied)
        }
    }

    private func finish(_ answer: Answer) {
        waiting?.resume(returning: answer)
        waiting = nil
    }

    private func found(_ latitude: Double, _ longitude: Double) {
        let lat = (latitude * 100).rounded() / 100
        let lon = (longitude * 100).rounded() / 100
        finish(.place(Place(id: Place.hereId, name: "Mein Standort", region: nil, lat: lat, lon: lon, hoeheM: nil)))
    }
}

extension LocationOnce: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in self.proceed(status, first: false) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        let latitude = last.coordinate.latitude
        let longitude = last.coordinate.longitude
        Task { @MainActor in self.found(latitude, longitude) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(.failed) }
    }
}
