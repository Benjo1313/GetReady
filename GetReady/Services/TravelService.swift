import Foundation
import MapKit
import CoreLocation

// MARK: - Protocol (enables test injection)

protocol TravelClient: Sendable {
    func eta(
        to coordinate: CLLocationCoordinate2D,
        mode: MKDirectionsTransportType,
        arrivalDate: Date?
    ) async throws -> TravelEstimate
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
    private let transitClient: TransitRoutingClient
    private let locationClient: CurrentLocationClient

    init(
        client: TravelClient = MapKitClient(),
        transitClient: TransitRoutingClient = TransitousTransitClient(),
        locationClient: CurrentLocationClient = CoreLocationCurrentLocationClient()
    ) {
        self.client = client
        self.transitClient = transitClient
        self.locationClient = locationClient
    }

    func eta(
        to coordinate: CLLocationCoordinate2D,
        mode: MKDirectionsTransportType,
        arrivalDate: Date? = nil
    ) async throws -> Int {
        try await estimate(to: coordinate, mode: mode, arrivalDate: arrivalDate).durationMinutes
    }

    func estimate(
        to coordinate: CLLocationCoordinate2D,
        mode: MKDirectionsTransportType,
        arrivalDate: Date? = nil
    ) async throws -> TravelEstimate {
        if mode == .transit,
           let targetDate = arrivalDate,
           let origin = await locationClient.currentCoordinate() {
            if let itineraries = try? await transitClient.itineraries(
                from: origin,
                to: coordinate,
                arriveBy: targetDate,
                limit: 4
            ), let best = itineraries.first {
                return TravelEstimate(
                    durationMinutes: best.requiredDurationMinutes(forDeadline: targetDate),
                    mode: .transit,
                    arrivalDate: targetDate,
                    expectedDepartureDate: best.startTime,
                    expectedArrivalDate: best.endTime,
                    isTimeAware: true,
                    transitItineraries: itineraries,
                    sourceLabel: best.agencyLabel.map { "\($0) schedule" } ?? "Scheduled transit"
                )
            }
        }

        return try await client.eta(to: coordinate, mode: mode, arrivalDate: arrivalDate)
    }

    func preview(
        to coordinate: CLLocationCoordinate2D,
        arrivalDate: Date?
    ) async -> TravelPreview {
        async let driving: TravelEstimate? = try? await estimate(
            to: coordinate,
            mode: .automobile,
            arrivalDate: arrivalDate
        )
        async let transit: TravelEstimate? = try? await estimate(
            to: coordinate,
            mode: .transit,
            arrivalDate: arrivalDate
        )

        return await TravelPreview(
            drivingEstimate: driving,
            transitEstimate: transit
        )
    }
}

// MARK: - Real MapKit implementation

private final class MapKitClient: TravelClient, @unchecked Sendable {
    func eta(
        to coordinate: CLLocationCoordinate2D,
        mode: MKDirectionsTransportType,
        arrivalDate: Date?
    ) async throws -> TravelEstimate {
        let futureArrival = arrivalDate.flatMap { $0 > Date() ? $0 : nil }

        do {
            let response = try await calculateETA(to: coordinate, mode: mode, arrivalDate: futureArrival)
            return Self.makeEstimate(from: response, mode: mode, requestedArrival: futureArrival)
        } catch {
            // If a far-future arrival date fails Apple Maps' predictive window, retry without arrivalDate
            // so the user still gets a real route estimate rather than a hard failure.
            if futureArrival != nil {
                let fallback = try await calculateETA(to: coordinate, mode: mode, arrivalDate: nil)
                return Self.makeEstimate(from: fallback, mode: mode, requestedArrival: nil)
            }
            throw error
        }
    }

    private func calculateETA(
        to coordinate: CLLocationCoordinate2D,
        mode: MKDirectionsTransportType,
        arrivalDate: Date?
    ) async throws -> MKDirections.ETAResponse {
        let request = MKDirections.Request()
        request.source = .forCurrentLocation()
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
        request.transportType = mode
        if let arrivalDate {
            request.arrivalDate = arrivalDate
        }

        let directions = MKDirections(request: request)
        do {
            return try await directions.calculateETA()
        } catch {
            throw error
        }
    }

    private static func makeEstimate(
        from response: MKDirections.ETAResponse,
        mode: MKDirectionsTransportType,
        requestedArrival: Date?
    ) -> TravelEstimate {
        let minutes = max(1, Int(ceil(response.expectedTravelTime / 60.0)))
        let isTimeAware = requestedArrival != nil
        let sourceLabel: String
        switch mode {
        case .automobile:
            sourceLabel = isTimeAware ? "Traffic estimate for arrival time" : "Live traffic estimate"
        case .transit:
            sourceLabel = isTimeAware ? "Scheduled transit estimate" : "Live transit estimate"
        case .walking:
            sourceLabel = "Walking route"
        default:
            sourceLabel = "Route estimate"
        }

        return TravelEstimate(
            durationMinutes: minutes,
            mode: mode,
            arrivalDate: requestedArrival,
            expectedDepartureDate: response.expectedDepartureDate,
            expectedArrivalDate: response.expectedArrivalDate,
            isTimeAware: isTimeAware,
            transitItineraries: [],
            sourceLabel: sourceLabel
        )
    }
}
