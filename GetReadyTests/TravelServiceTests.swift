import Testing
import Foundation
import MapKit
@testable import GetReady

// MockTravelClient is used here and in CreateEventViewModelTests.swift.
// Both files are in the same test target so this compiles fine.
// @unchecked Sendable: safe because each test creates its own instance — no shared state across tests.
final class MockTravelClient: TravelClient, @unchecked Sendable {
    var stubbedMinutes: Int
    var stubbedError: Error?
    private(set) var capturedModes: [MKDirectionsTransportType] = []
    private(set) var capturedDestinations: [String] = []

    init(stubbedMinutes: Int, stubbedError: Error? = nil) {
        self.stubbedMinutes = stubbedMinutes
        self.stubbedError = stubbedError
    }

    func eta(to destination: String, mode: MKDirectionsTransportType) async throws -> Int {
        capturedDestinations.append(destination)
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
        let result = try await service.eta(to: "123 Main St", mode: .automobile)
        #expect(result == 42)
    }

    @Test("eta propagates geocoding failure")
    func etaPropagatesGeocodingFailure() async throws {
        let client = MockTravelClient(stubbedMinutes: 0, stubbedError: TravelServiceError.geocodingFailed)
        let service = TravelService(client: client)
        await #expect(throws: TravelServiceError.geocodingFailed) {
            try await service.eta(to: "Nowhere", mode: .automobile)
        }
    }

    @Test("eta propagates no-route failure")
    func etaPropagatesNoRouteFailure() async throws {
        let client = MockTravelClient(stubbedMinutes: 0, stubbedError: TravelServiceError.noRouteFound)
        let service = TravelService(client: client)
        await #expect(throws: TravelServiceError.noRouteFound) {
            try await service.eta(to: "Unknown", mode: .walking)
        }
    }
}
