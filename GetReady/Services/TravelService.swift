import Foundation
import MapKit
import CoreLocation

// MARK: - Protocol (enables test injection)

protocol TravelClient: Sendable {
    func eta(to coordinate: CLLocationCoordinate2D, mode: MKDirectionsTransportType) async throws -> Int
}

// MARK: - Errors

enum TravelServiceError: Error, LocalizedError, Equatable {
    case noRouteFound

    var errorDescription: String? {
        switch self {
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

    func eta(to coordinate: CLLocationCoordinate2D, mode: MKDirectionsTransportType) async throws -> Int {
        try await client.eta(to: coordinate, mode: mode)
    }
}

// MARK: - Real MapKit implementation

private final class MapKitClient: TravelClient, @unchecked Sendable {
    func eta(to coordinate: CLLocationCoordinate2D, mode: MKDirectionsTransportType) async throws -> Int {
        let request = MKDirections.Request()
        request.source = .forCurrentLocation()
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
        request.transportType = mode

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

        return Int(ceil(travelTimeSeconds / 60.0))
    }
}
