import Foundation
import MapKit
import CoreLocation
import Observation

// MARK: - Protocol (enables test injection)

protocol LocalSearchClient: Sendable {
    func resolve(title: String, subtitle: String) async throws -> LocalSearchResult
}

struct LocalSearchResult: Sendable {
    let coordinate: CLLocationCoordinate2D
    let formattedAddress: String
}

// MARK: - ViewModel

@Observable
@MainActor
final class LocationSearchViewModel: NSObject, @preconcurrency MKLocalSearchCompleterDelegate, @preconcurrency CLLocationManagerDelegate {
    var queryFragment: String = "" {
        didSet { scheduleCompleterUpdate() }
    }
    var results: [MKLocalSearchCompletion] = []
    var selectedCoordinate: CLLocationCoordinate2D?
    var selectedAddress: String?
    var isResolving: Bool = false

    private let searchClient: LocalSearchClient
    private let completer: MKLocalSearchCompleter
    private let locationManager: CLLocationManager
    private var debounceTask: Task<Void, Never>?
    private var hasRequestedPermission = false

    init(searchClient: LocalSearchClient = MapKitSearchClient()) {
        self.searchClient = searchClient
        self.completer = MKLocalSearchCompleter()
        self.locationManager = CLLocationManager()
        super.init()
        completer.delegate = self
        completer.resultTypes = .query
        locationManager.delegate = self
    }

    // MARK: - Public

    func requestLocationPermissionIfNeeded() {
        guard !hasRequestedPermission else { return }
        hasRequestedPermission = true
        locationManager.requestWhenInUseAuthorization()
    }

    func selectResult(title: String, subtitle: String) async {
        isResolving = true
        defer { isResolving = false }

        do {
            let result = try await searchClient.resolve(title: title, subtitle: subtitle)
            selectedCoordinate = result.coordinate
            selectedAddress = result.formattedAddress
            queryFragment = title
            results = []
        } catch {
            selectedCoordinate = nil
            selectedAddress = nil
        }
    }

    func clearSelection() {
        selectedCoordinate = nil
        selectedAddress = nil
        queryFragment = ""
        results = []
    }

    // MARK: - Debounce

    private func scheduleCompleterUpdate() {
        debounceTask?.cancel()
        guard selectedCoordinate == nil else { return }
        let fragment = queryFragment
        debounceTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            if fragment.trimmingCharacters(in: .whitespaces).isEmpty {
                self.results = []
            } else {
                self.completer.queryFragment = fragment
            }
        }
    }

    // MARK: - MKLocalSearchCompleterDelegate

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        self.results = completer.results
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        self.results = []
    }

    // MARK: - CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways {
            if let location = manager.location {
                let region = MKCoordinateRegion(
                    center: location.coordinate,
                    latitudinalMeters: 50_000,
                    longitudinalMeters: 50_000
                )
                self.completer.region = region
            }
        }
    }
}

// MARK: - Real MapKit search client

final class MapKitSearchClient: LocalSearchClient, @unchecked Sendable {
    func resolve(title: String, subtitle: String) async throws -> LocalSearchResult {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = subtitle.isEmpty ? title : "\(title), \(subtitle)"

        let search = MKLocalSearch(request: request)
        let response = try await search.start()

        guard let item = response.mapItems.first else {
            throw NSError(domain: "MapKitSearchClient", code: 0,
                          userInfo: [NSLocalizedDescriptionKey: "No results found"])
        }

        let placemark = item.placemark
        let address = [
            item.name,
            placemark.locality,
            placemark.administrativeArea,
            placemark.postalCode
        ].compactMap { $0 }.joined(separator: ", ")

        return LocalSearchResult(
            coordinate: placemark.coordinate,
            formattedAddress: address
        )
    }
}
