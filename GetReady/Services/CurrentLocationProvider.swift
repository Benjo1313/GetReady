import CoreLocation
import Foundation

protocol CurrentLocationClient: Sendable {
    func currentCoordinate() async -> CLLocationCoordinate2D?
}

final class CoreLocationCurrentLocationClient: CurrentLocationClient, @unchecked Sendable {
    func currentCoordinate() async -> CLLocationCoordinate2D? {
        await MainActor.run {
            SingleLocationFetcher()
        }.fetch(timeout: .seconds(4))
    }
}

@MainActor
private final class SingleLocationFetcher: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocationCoordinate2D?, Never>?
    private var timeoutTask: Task<Void, Never>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func fetch(timeout: Duration) async -> CLLocationCoordinate2D? {
        let status = manager.authorizationStatus
        guard status == .authorizedWhenInUse || status == .authorizedAlways else {
            return nil
        }

        if let cached = manager.location,
           cached.horizontalAccuracy >= 0,
           abs(cached.timestamp.timeIntervalSinceNow) < 300 {
            return cached.coordinate
        }

        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            self.timeoutTask = Task { [weak self] in
                try? await Task.sleep(for: timeout)
                self?.finish(with: self?.manager.location?.coordinate)
            }
            manager.requestLocation()
        }
    }

    private func finish(with coordinate: CLLocationCoordinate2D?) {
        timeoutTask?.cancel()
        timeoutTask = nil
        guard let continuation else { return }
        self.continuation = nil
        continuation.resume(returning: coordinate)
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let coordinate = locations.last?.coordinate
        Task { @MainActor [weak self] in
            self?.finish(with: coordinate)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let fallback = manager.location?.coordinate
        Task { @MainActor [weak self] in
            self?.finish(with: fallback)
        }
    }
}
