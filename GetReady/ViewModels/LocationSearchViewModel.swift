import Foundation
import MapKit
import CoreLocation
import Observation

// MARK: - Protocol (enables test injection of MKLocalSearch resolution)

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
final class LocationSearchViewModel {
    var queryFragment: String = "" {
        didSet { scheduleCompleterUpdate() }
    }
    var results: [LocationSuggestion] = []
    var selectedCoordinate: CLLocationCoordinate2D?
    var selectedAddress: String?
    var isResolving: Bool = false

    private let searchClient: LocalSearchClient
    private let completerClient: LocationCompleterClient
    private var debounceTask: Task<Void, Never>?

    init(
        searchClient: LocalSearchClient = MapKitSearchClient(),
        completerClient: LocationCompleterClient = MapKitCompleterClient()
    ) {
        self.searchClient = searchClient
        self.completerClient = completerClient
        self.completerClient.onSuggestionsChanged = { [weak self] suggestions in
            self?.results = suggestions
        }
    }

    // MARK: - Public

    func requestLocationPermissionIfNeeded() {
        completerClient.requestLocationPermission()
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
            self.completerClient.updateQuery(fragment)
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
