import Foundation
import MapKit
import CoreLocation

@MainActor
final class MapKitCompleterClient: NSObject, LocationCompleterClient,
    @preconcurrency MKLocalSearchCompleterDelegate,
    @preconcurrency CLLocationManagerDelegate {

    var onSuggestionsChanged: (([LocationSuggestion]) -> Void)?

    private let completer: MKLocalSearchCompleter
    private let locationManager: CLLocationManager
    private var hasRequestedPermission = false

    override init() {
        self.completer = MKLocalSearchCompleter()
        self.locationManager = CLLocationManager()
        super.init()
        completer.delegate = self
        // BUG FIX: was `.query` — now includes addresses ("123 Main St")
        // and points of interest ("McDonalds", "Tao Chicago").
        completer.resultTypes = [.address, .pointOfInterest]
        locationManager.delegate = self
    }

    // MARK: - LocationCompleterClient

    func updateQuery(_ fragment: String) {
        if fragment.trimmingCharacters(in: .whitespaces).isEmpty {
            onSuggestionsChanged?([])
        } else {
            completer.queryFragment = fragment
        }
    }

    func requestLocationPermission() {
        guard !hasRequestedPermission else { return }
        hasRequestedPermission = true
        locationManager.requestWhenInUseAuthorization()
    }

    // MARK: - MKLocalSearchCompleterDelegate

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        onSuggestionsChanged?(completer.results.map {
            LocationSuggestion(title: $0.title, subtitle: $0.subtitle)
        })
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        onSuggestionsChanged?([])
    }

    // MARK: - CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways {
            if let location = manager.location {
                completer.region = MKCoordinateRegion(
                    center: location.coordinate,
                    latitudinalMeters: 50_000,
                    longitudinalMeters: 50_000
                )
            }
        }
    }
}
