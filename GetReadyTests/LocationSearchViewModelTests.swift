import Testing
import Foundation
import MapKit
import CoreLocation
@testable import GetReady

final class MockLocalSearchClient: LocalSearchClient, @unchecked Sendable {
    var stubbedResult: LocalSearchResult?
    var stubbedError: Error?
    private(set) var resolvedTitles: [String] = []

    init(stubbedResult: LocalSearchResult? = nil, stubbedError: Error? = nil) {
        self.stubbedResult = stubbedResult
        self.stubbedError = stubbedError
    }

    func resolve(title: String, subtitle: String) async throws -> LocalSearchResult {
        resolvedTitles.append(title)
        if let error = stubbedError { throw error }
        guard let result = stubbedResult else {
            throw NSError(domain: "MockLocalSearchClient", code: 0, userInfo: nil)
        }
        return result
    }
}

@MainActor
@Suite("LocationSearchViewModel")
struct LocationSearchViewModelTests {

    @Test("initial state has no selection and empty query")
    func initialState() {
        let vm = LocationSearchViewModel(searchClient: MockLocalSearchClient())
        #expect(vm.queryFragment == "")
        #expect(vm.selectedCoordinate == nil)
        #expect(vm.selectedAddress == nil)
        #expect(vm.isResolving == false)
        #expect(vm.results.isEmpty)
    }

    @Test("selectResult resolves coordinate and address via client")
    func selectResultResolvesCoordinate() async {
        let expectedResult = LocalSearchResult(
            coordinate: CLLocationCoordinate2D(latitude: 40.6413, longitude: -73.7781),
            formattedAddress: "JFK International Airport, Queens, NY 11430"
        )
        let client = MockLocalSearchClient(stubbedResult: expectedResult)
        let vm = LocationSearchViewModel(searchClient: client)

        await vm.selectResult(title: "JFK International Airport", subtitle: "Queens, NY")

        #expect(vm.selectedCoordinate?.latitude == 40.6413)
        #expect(vm.selectedCoordinate?.longitude == -73.7781)
        #expect(vm.selectedAddress == "JFK International Airport, Queens, NY 11430")
        #expect(vm.queryFragment == "JFK International Airport")
        #expect(vm.results.isEmpty)
        #expect(vm.isResolving == false)
        #expect(client.resolvedTitles == ["JFK International Airport"])
    }

    @Test("selectResult sets isResolving during resolution")
    func selectResultSetsIsResolving() async {
        let expectedResult = LocalSearchResult(
            coordinate: CLLocationCoordinate2D(latitude: 51.4700, longitude: -0.4543),
            formattedAddress: "Heathrow Airport, London"
        )
        let client = MockLocalSearchClient(stubbedResult: expectedResult)
        let vm = LocationSearchViewModel(searchClient: client)

        #expect(vm.isResolving == false)
        await vm.selectResult(title: "Heathrow", subtitle: "London")
        #expect(vm.isResolving == false)
    }

    @Test("selectResult does not set coordinate on client error")
    func selectResultHandlesError() async {
        let client = MockLocalSearchClient(stubbedError: NSError(domain: "test", code: 1))
        let vm = LocationSearchViewModel(searchClient: client)

        await vm.selectResult(title: "Bad Place", subtitle: "Nowhere")

        #expect(vm.selectedCoordinate == nil)
        #expect(vm.selectedAddress == nil)
        #expect(vm.isResolving == false)
    }

    @Test("clearSelection resets coordinate, address, and queryFragment")
    func clearSelectionResetsState() async {
        let expectedResult = LocalSearchResult(
            coordinate: CLLocationCoordinate2D(latitude: 40.6413, longitude: -73.7781),
            formattedAddress: "JFK Airport"
        )
        let client = MockLocalSearchClient(stubbedResult: expectedResult)
        let vm = LocationSearchViewModel(searchClient: client)

        await vm.selectResult(title: "JFK", subtitle: "Queens")
        #expect(vm.selectedCoordinate != nil)

        vm.clearSelection()

        #expect(vm.selectedCoordinate == nil)
        #expect(vm.selectedAddress == nil)
        #expect(vm.queryFragment == "")
    }
}
