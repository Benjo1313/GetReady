import Foundation
import MapKit
import CoreLocation

// MARK: - Protocol (enables test injection)

protocol TravelClient: Sendable {
    func eta(to destination: String, mode: MKDirectionsTransportType) async throws -> Int
}

// MARK: - Errors

enum TravelServiceError: Error, LocalizedError, Equatable {
    case geocodingFailed
    case noRouteFound

    var errorDescription: String? {
        switch self {
        case .geocodingFailed: "Could not find that location."
        case .noRouteFound: "No route found to destination."
        }
    }
}

// MARK: - Service

actor TravelService {
    private let client: TravelClient

    init(client: TravelClient = MapKitClient()) {
        self.client = client
    }

    func eta(to destination: String, mode: MKDirectionsTransportType) async throws -> Int {
        try await client.eta(to: destination, mode: mode)
    }
}

// MARK: - Real MapKit implementation

private final class MapKitClient: TravelClient, @unchecked Sendable {
    func eta(to destination: String, mode: MKDirectionsTransportType) async throws -> Int {
        // Step 1: geocode the address string to get map coordinates
        let placemarks: [CLPlacemark] = try await withCheckedThrowingContinuation { continuation in
            let geocoder = CLGeocoder()
            geocoder.geocodeAddressString(destination) { placemarks, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: placemarks ?? [])
                }
            }
        }
        guard let placemark = placemarks.first else {
            throw TravelServiceError.geocodingFailed
        }

        // Step 2: build and calculate directions from current location
        let request = MKDirections.Request()
        request.source = .forCurrentLocation()
        request.destination = MKMapItem(placemark: MKPlacemark(placemark: placemark))
        request.transportType = mode

        // Extract travel time inside the callback to avoid sending non-Sendable
        // MKDirections.Response across the concurrency boundary.
        let travelTimeSeconds: TimeInterval = try await withCheckedThrowingContinuation { continuation in
            let directions = MKDirections(request: request)
            directions.calculate { response, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let route = response?.routes.first {
                    continuation.resume(returning: route.expectedTravelTime)
                } else {
                    continuation.resume(throwing: TravelServiceError.noRouteFound)
                }
            }
        }

        // expectedTravelTime is in seconds; round up to nearest minute
        return Int(ceil(travelTimeSeconds / 60.0))
    }
}
