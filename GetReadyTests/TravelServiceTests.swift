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
    private(set) var capturedArrivalDates: [Date?] = []

    init(stubbedMinutes: Int, stubbedError: Error? = nil) {
        self.stubbedMinutes = stubbedMinutes
        self.stubbedError = stubbedError
    }

    func eta(
        to coordinate: CLLocationCoordinate2D,
        mode: MKDirectionsTransportType,
        arrivalDate: Date?
    ) async throws -> TravelEstimate {
        capturedCoordinates.append(coordinate)
        capturedModes.append(mode)
        capturedArrivalDates.append(arrivalDate)
        if let error = stubbedError { throw error }
        return TravelEstimate(
            durationMinutes: stubbedMinutes,
            mode: mode,
            arrivalDate: arrivalDate,
            isTimeAware: arrivalDate != nil,
            sourceLabel: arrivalDate != nil ? "Traffic estimate for arrival time" : "Live traffic estimate"
        )
    }
}

final class MockCurrentLocationClient: CurrentLocationClient, @unchecked Sendable {
    let stubbedCoordinate: CLLocationCoordinate2D?

    init(coordinate: CLLocationCoordinate2D?) {
        self.stubbedCoordinate = coordinate
    }

    func currentCoordinate() async -> CLLocationCoordinate2D? {
        stubbedCoordinate
    }
}

final class MockTransitRoutingClient: TransitRoutingClient, @unchecked Sendable {
    var stubbedItineraries: [TransitItinerary]
    var stubbedError: Error?
    private(set) var capturedRequests: Int = 0

    init(itineraries: [TransitItinerary] = [], error: Error? = nil) {
        self.stubbedItineraries = itineraries
        self.stubbedError = error
    }

    func itineraries(
        from origin: CLLocationCoordinate2D,
        to destination: CLLocationCoordinate2D,
        arriveBy arrivalDate: Date,
        limit: Int
    ) async throws -> [TransitItinerary] {
        capturedRequests += 1
        if let stubbedError { throw stubbedError }
        return stubbedItineraries
    }
}

@Suite("TravelService")
struct TravelServiceTests {

    @Test("eta returns value from client")
    func etaReturnsClientValue() async throws {
        let client = MockTravelClient(stubbedMinutes: 42)
        let service = TravelService(
            client: client,
            transitClient: UnavailableTransitRoutingClient(),
            locationClient: MockCurrentLocationClient(coordinate: nil)
        )
        let coordinate = CLLocationCoordinate2D(latitude: 40.6413, longitude: -73.7781)
        let result = try await service.eta(to: coordinate, mode: .automobile)
        #expect(result == 42)
    }

    @Test("estimate forwards arrivalDate for time-aware driving traffic")
    func estimateForwardsArrivalDate() async throws {
        let client = MockTravelClient(stubbedMinutes: 31)
        let service = TravelService(
            client: client,
            transitClient: UnavailableTransitRoutingClient(),
            locationClient: MockCurrentLocationClient(coordinate: nil)
        )
        let coordinate = CLLocationCoordinate2D(latitude: 41.8827, longitude: -87.6233)
        let targetArrival = Date(timeIntervalSince1970: 1_900_000_000)

        let estimate = try await service.estimate(to: coordinate, mode: .automobile, arrivalDate: targetArrival)

        #expect(estimate.durationMinutes == 31)
        #expect(estimate.isTimeAware == true)
        #expect(client.capturedArrivalDates == [targetArrival])
    }

    @Test("eta propagates no-route failure")
    func etaPropagatesNoRouteFailure() async throws {
        let client = MockTravelClient(stubbedMinutes: 0, stubbedError: TravelServiceError.noRouteFound)
        let service = TravelService(
            client: client,
            transitClient: UnavailableTransitRoutingClient(),
            locationClient: MockCurrentLocationClient(coordinate: nil)
        )
        let coordinate = CLLocationCoordinate2D(latitude: 51.4700, longitude: -0.4543)
        await #expect(throws: TravelServiceError.noRouteFound) {
            try await service.eta(to: coordinate, mode: .walking)
        }
    }

    @Test("transit estimate uses scheduled transit itineraries when origin and arrivalDate are available")
    func transitEstimateUsesTransitClient() async throws {
        let deadline = Date(timeIntervalSince1970: 1_900_000_000)
        let busStart = deadline.addingTimeInterval(-25 * 60)
        let busEnd = deadline.addingTimeInterval(-5 * 60)
        let itinerary = TransitItinerary(
            id: "cta-9",
            startTime: busStart,
            endTime: busEnd,
            durationMinutes: 20,
            legs: [
                TransitLeg(
                    id: "leg-1",
                    mode: .bus,
                    agencyName: "Chicago Transit Authority",
                    routeShortName: "9",
                    routeLongName: "Ashland",
                    routeColorHex: "414145",
                    routeTextColorHex: "ffffff",
                    headsign: "95th",
                    fromName: "Ashland & North Ave",
                    toName: "Ashland & Fulton",
                    startTime: busStart.addingTimeInterval(120),
                    endTime: busEnd.addingTimeInterval(-120),
                    isRealTime: false
                )
            ]
        )

        let mapKitClient = MockTravelClient(stubbedMinutes: 99)
        let transitClient = MockTransitRoutingClient(itineraries: [itinerary])
        let locationClient = MockCurrentLocationClient(
            coordinate: CLLocationCoordinate2D(latitude: 41.9103, longitude: -87.6672)
        )
        let service = TravelService(
            client: mapKitClient,
            transitClient: transitClient,
            locationClient: locationClient
        )

        let estimate = try await service.estimate(
            to: CLLocationCoordinate2D(latitude: 41.8858, longitude: -87.6672),
            mode: .transit,
            arrivalDate: deadline
        )

        #expect(transitClient.capturedRequests == 1)
        #expect(mapKitClient.capturedModes.isEmpty)
        #expect(estimate.durationMinutes == 25) // anchored to busStart so user leaves on time
        #expect(estimate.transitItineraries == [itinerary])
        #expect(estimate.sourceLabel == "CTA schedule")
    }

    @Test("transit estimate falls back to MapKit when transit client fails")
    func transitEstimateFallsBackToMapKit() async throws {
        let deadline = Date(timeIntervalSince1970: 1_900_000_000)
        let mapKitClient = MockTravelClient(stubbedMinutes: 28)
        let transitClient = MockTransitRoutingClient(error: URLError(.notConnectedToInternet))
        let locationClient = MockCurrentLocationClient(
            coordinate: CLLocationCoordinate2D(latitude: 41.9103, longitude: -87.6672)
        )
        let service = TravelService(
            client: mapKitClient,
            transitClient: transitClient,
            locationClient: locationClient
        )

        let estimate = try await service.estimate(
            to: CLLocationCoordinate2D(latitude: 41.8858, longitude: -87.6672),
            mode: .transit,
            arrivalDate: deadline
        )

        #expect(estimate.durationMinutes == 28)
        #expect(mapKitClient.capturedModes == [.transit])
        #expect(mapKitClient.capturedArrivalDates == [deadline])
    }

    @Test("Transitous decoder parses Chicago CTA bus and Red Line itineraries and sorts latest on-time first")
    func transitousDecoderParsesCTAItineraries() throws {
        let json = """
        {
          "itineraries": [
            {
              "duration": 840,
              "startTime": "2026-12-10T14:15:00Z",
              "endTime": "2026-12-10T14:29:00Z",
              "legs": [
                {
                  "mode": "WALK",
                  "from": { "name": "START" },
                  "to": { "name": "Ashland & North Ave" },
                  "startTime": "2026-12-10T14:15:00Z",
                  "endTime": "2026-12-10T14:17:00Z"
                },
                {
                  "mode": "BUS",
                  "agencyName": "Chicago Transit Authority",
                  "routeShortName": "9",
                  "routeLongName": "Ashland",
                  "routeColor": "414145",
                  "routeTextColor": "ffffff",
                  "headsign": "95th",
                  "from": { "name": "Ashland & North Ave" },
                  "to": { "name": "Ashland & Fulton" },
                  "startTime": "2026-12-10T14:17:00Z",
                  "endTime": "2026-12-10T14:27:00Z",
                  "realTime": false
                }
              ]
            },
            {
              "duration": 1560,
              "startTime": "2026-12-10T14:24:00Z",
              "endTime": "2026-12-10T14:50:00Z",
              "legs": [
                {
                  "mode": "SUBWAY",
                  "agencyName": "Chicago Transit Authority",
                  "routeShortName": "",
                  "routeLongName": "Red Line",
                  "routeColor": "c60c30",
                  "routeTextColor": "ffffff",
                  "headsign": "95th/Dan Ryan",
                  "from": { "name": "Belmont" },
                  "to": { "name": "Lake (Subway)" },
                  "startTime": "2026-12-10T14:25:00Z",
                  "endTime": "2026-12-10T14:45:00Z",
                  "realTime": true
                }
              ]
            }
          ]
        }
        """

        let formatter = ISO8601DateFormatter()
        let deadline = formatter.date(from: "2026-12-10T15:00:00Z")!

        let itineraries = try TransitousTransitClient.decodeItineraries(
            from: Data(json.utf8),
            arriveBy: deadline,
            limit: 4
        )

        #expect(itineraries.count == 2)
        // Latest on-time departure (14:24Z Red Line) ranks first
        #expect(itineraries[0].primaryTransitLeg?.badgeLabel == "Red Line")
        #expect(itineraries[0].agencyLabel == "CTA")
        #expect(itineraries[0].primaryTransitLeg?.routeColorHex == "c60c30")
        // Second is CTA Bus #9 Ashland
        #expect(itineraries[1].primaryTransitLeg?.badgeLabel == "#9")
        #expect(itineraries[1].primaryTransitLeg?.displayTitle == "Bus #9 · Ashland")
        #expect(itineraries[1].boardingStopName == "Ashland & North Ave")
    }
}
