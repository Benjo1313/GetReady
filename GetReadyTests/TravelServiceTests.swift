import Testing
import Foundation
import MapKit
import CoreLocation
@testable import GetReady

// MockTravelClient is used here and in CreateEventViewModelTests.swift.
// Both files are in the same test target so this compiles fine.
// @unchecked Sendable: safe because each test creates its own instance — no shared state across tests.
final class MockTravelClient: TravelClient, @unchecked Sendable {
    var stubbedMinutes: Int
    var stubbedError: Error?
    private(set) var capturedModes: [MKDirectionsTransportType] = []
    private(set) var capturedCoordinates: [CLLocationCoordinate2D] = []

    init(stubbedMinutes: Int, stubbedError: Error? = nil) {
        self.stubbedMinutes = stubbedMinutes
        self.stubbedError = stubbedError
    }

    func eta(to coordinate: CLLocationCoordinate2D, mode: MKDirectionsTransportType) async throws -> Int {
        capturedCoordinates.append(coordinate)
        capturedModes.append(mode)
        if let error = stubbedError { throw error }
        return stubbedMinutes
    }
}

@Suite("TravelService")
struct TravelServiceTests {

    @Test("eta returns value from client")
    func etaReturnsClientValue() async throws {
        let client = MockTravelClient(stubbedMinutes: 42)
        let service = TravelService(client: client)
        let coordinate = CLLocationCoordinate2D(latitude: 40.6413, longitude: -73.7781)
        let result = try await service.eta(to: coordinate, mode: .automobile)
        #expect(result == 42)
    }

    @Test("eta propagates no-route failure")
    func etaPropagatesNoRouteFailure() async throws {
        let client = MockTravelClient(stubbedMinutes: 0, stubbedError: TravelServiceError.noRouteFound)
        let service = TravelService(client: client)
        let coordinate = CLLocationCoordinate2D(latitude: 51.4700, longitude: -0.4543)
        await #expect(throws: TravelServiceError.noRouteFound) {
            try await service.eta(to: coordinate, mode: .walking)
        }
    }
}
