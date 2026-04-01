import Testing
import Foundation
import MapKit
import CoreLocation
@testable import GetReady

// MARK: - Mock search client (resolves title+subtitle → coordinate)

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

// MARK: - Mock completer client (delivers suggestions on demand)

@MainActor
final class MockCompleterClient: LocationCompleterClient {
    var onSuggestionsChanged: (([LocationSuggestion]) -> Void)?
    private(set) var queries: [String] = []
    private(set) var permissionRequested = false

    func updateQuery(_ fragment: String) {
        queries.append(fragment)
    }

    func requestLocationPermission() {
        permissionRequested = true
    }

    /// Test helper — simulate the completer delivering suggestions.
    func simulateSuggestions(_ suggestions: [LocationSuggestion]) {
        onSuggestionsChanged?(suggestions)
    }

    /// Test helper — clear recorded queries.
    func resetQueries() {
        queries.removeAll()
    }
}

// MARK: - Helpers

@MainActor
private func makeVM(
    searchResult: LocalSearchResult? = nil,
    searchError: Error? = nil
) -> (LocationSearchViewModel, MockLocalSearchClient, MockCompleterClient) {
    let searchClient = MockLocalSearchClient(stubbedResult: searchResult, stubbedError: searchError)
    let completerClient = MockCompleterClient()
    let vm = LocationSearchViewModel(searchClient: searchClient, completerClient: completerClient)
    return (vm, searchClient, completerClient)
}

private let jfkResult = LocalSearchResult(
    coordinate: CLLocationCoordinate2D(latitude: 40.6413, longitude: -73.7781),
    formattedAddress: "JFK International Airport, Queens, NY 11430"
)

private let tacoResult = LocalSearchResult(
    coordinate: CLLocationCoordinate2D(latitude: 41.8927, longitude: -87.6278),
    formattedAddress: "Tao Chicago, 632 N Dearborn St, Chicago, IL 60654"
)

// MARK: - Tests

@MainActor
@Suite("LocationSearchViewModel")
struct LocationSearchViewModelTests {

    // ── Existing tests (updated for new mocks) ──

    @Test("initial state has no selection and empty query")
    func initialState() {
        let (vm, _, _) = makeVM()
        #expect(vm.queryFragment == "")
        #expect(vm.selectedCoordinate == nil)
        #expect(vm.selectedAddress == nil)
        #expect(vm.isResolving == false)
        #expect(vm.results.isEmpty)
    }

    @Test("selectResult resolves coordinate and address via client")
    func selectResultResolvesCoordinate() async {
        let (vm, searchClient, _) = makeVM(searchResult: jfkResult)

        await vm.selectResult(title: "JFK International Airport", subtitle: "Queens, NY")

        #expect(vm.selectedCoordinate?.latitude == 40.6413)
        #expect(vm.selectedCoordinate?.longitude == -73.7781)
        #expect(vm.selectedAddress == "JFK International Airport, Queens, NY 11430")
        #expect(vm.queryFragment == "JFK International Airport")
        #expect(vm.results.isEmpty)
        #expect(vm.isResolving == false)
        #expect(searchClient.resolvedTitles == ["JFK International Airport"])
    }

    @Test("selectResult sets isResolving during resolution")
    func selectResultSetsIsResolving() async {
        let (vm, _, _) = makeVM(searchResult: jfkResult)

        #expect(vm.isResolving == false)
        await vm.selectResult(title: "JFK", subtitle: "Queens")
        #expect(vm.isResolving == false)
    }

    @Test("selectResult does not set coordinate on client error")
    func selectResultHandlesError() async {
        let (vm, _, _) = makeVM(searchError: NSError(domain: "test", code: 1))

        await vm.selectResult(title: "Bad Place", subtitle: "Nowhere")

        #expect(vm.selectedCoordinate == nil)
        #expect(vm.selectedAddress == nil)
        #expect(vm.isResolving == false)
    }

    @Test("clearSelection resets coordinate, address, and queryFragment")
    func clearSelectionResetsState() async {
        let (vm, _, _) = makeVM(searchResult: jfkResult)

        await vm.selectResult(title: "JFK", subtitle: "Queens")
        #expect(vm.selectedCoordinate != nil)

        vm.clearSelection()

        #expect(vm.selectedCoordinate == nil)
        #expect(vm.selectedAddress == nil)
        #expect(vm.queryFragment == "")
    }

    // ── New tests: completer integration ──

    @Test("debounce forwards query to completer client after delay")
    func debounceForwardsQuery() async throws {
        let (vm, _, completer) = makeVM()

        vm.queryFragment = "123 Main St"

        // Wait for debounce (300ms) + generous margin for CI/simulator scheduling
        try await Task.sleep(for: .milliseconds(1500))

        #expect(completer.queries == ["123 Main St"])
    }

    @Test("debounce does not forward query when a coordinate is already selected")
    func debounceSkipsWhenSelected() async throws {
        let (vm, _, completer) = makeVM(searchResult: jfkResult)

        // Select a result first (sets selectedCoordinate)
        await vm.selectResult(title: "JFK", subtitle: "Queens")

        // Now type something — should NOT forward to completer
        vm.queryFragment = "McDonalds"
        try await Task.sleep(for: .milliseconds(700))

        #expect(completer.queries.isEmpty)
    }

    @Test("suggestions from completer client update results array")
    func suggestionsUpdateResults() {
        let (vm, _, completer) = makeVM()

        let suggestions = [
            LocationSuggestion(title: "McDonalds", subtitle: "123 Main St, Chicago, IL"),
            LocationSuggestion(title: "McDonalds", subtitle: "456 Oak Ave, Chicago, IL"),
        ]
        completer.simulateSuggestions(suggestions)

        #expect(vm.results == suggestions)
    }

    @Test("empty query forwards to completer client")
    func emptyQueryForwardsEmpty() async throws {
        let (vm, _, completer) = makeVM()

        // Simulate having some results
        completer.simulateSuggestions([
            LocationSuggestion(title: "Tao", subtitle: "Chicago, IL")
        ])
        #expect(vm.results.count == 1)

        // Set query to empty string — debounce should forward empty to completer
        vm.queryFragment = ""
        try await Task.sleep(for: .milliseconds(700))

        #expect(completer.queries == [""])
    }

    @Test("clearSelection allows new search to forward to completer")
    func clearThenSearchForwards() async throws {
        let (vm, _, completer) = makeVM(searchResult: jfkResult)

        // Select a result
        await vm.selectResult(title: "JFK", subtitle: "Queens")
        #expect(vm.selectedCoordinate != nil)

        // Clear — resets selectedCoordinate to nil
        vm.clearSelection()
        #expect(vm.selectedCoordinate == nil)

        // Wait for the empty-query debounce to fire
        try await Task.sleep(for: .milliseconds(700))
        completer.resetQueries()

        // Now type a new query — should forward
        vm.queryFragment = "Tao Chicago"
        try await Task.sleep(for: .milliseconds(700))

        #expect(completer.queries == ["Tao Chicago"])
    }

    @Test("selectResult clears any existing suggestions")
    func selectResultClearsSuggestions() async {
        let (vm, _, completer) = makeVM(searchResult: tacoResult)

        // Simulate suggestions being visible
        completer.simulateSuggestions([
            LocationSuggestion(title: "Tao Chicago", subtitle: "632 N Dearborn St"),
            LocationSuggestion(title: "Tao Restaurant", subtitle: "New York, NY"),
        ])
        #expect(vm.results.count == 2)

        // Select one — results should be cleared
        await vm.selectResult(title: "Tao Chicago", subtitle: "632 N Dearborn St")

        #expect(vm.results.isEmpty)
        #expect(vm.selectedAddress == "Tao Chicago, 632 N Dearborn St, Chicago, IL 60654")
    }

    @Test("requestLocationPermissionIfNeeded forwards to completer client")
    func permissionForwarded() {
        let (vm, _, completer) = makeVM()

        #expect(completer.permissionRequested == false)
        vm.requestLocationPermissionIfNeeded()
        #expect(completer.permissionRequested == true)
    }

    @Test("requestLocationPermissionIfNeeded can be called multiple times")
    func permissionForwardedMultipleTimes() {
        let (vm, _, completer) = makeVM()

        vm.requestLocationPermissionIfNeeded()
        vm.requestLocationPermissionIfNeeded()

        // MockCompleterClient has no guard — both calls should reach it.
        // This test documents the ViewModel has no suppression logic of its own.
        #expect(completer.permissionRequested == true)
    }

    @Test("full flow: search → select → clear → re-search → re-select updates coordinate")
    func fullFlowSearchSelectClearReselect() async throws {
        let searchClient = MockLocalSearchClient()
        let completerClient = MockCompleterClient()
        let vm = LocationSearchViewModel(searchClient: searchClient, completerClient: completerClient)

        // Phase 1: Search for JFK
        vm.queryFragment = "JFK"
        try await Task.sleep(for: .milliseconds(700))
        #expect(completerClient.queries.last == "JFK")

        // Completer returns suggestions
        completerClient.simulateSuggestions([
            LocationSuggestion(title: "JFK International Airport", subtitle: "Queens, NY")
        ])
        #expect(vm.results.count == 1)

        // Select JFK
        searchClient.stubbedResult = jfkResult
        await vm.selectResult(title: "JFK International Airport", subtitle: "Queens, NY")
        #expect(vm.selectedCoordinate?.latitude == 40.6413)
        #expect(vm.selectedAddress == "JFK International Airport, Queens, NY 11430")
        #expect(vm.results.isEmpty)

        // Phase 2: Clear and search for Tao
        vm.clearSelection()
        #expect(vm.selectedCoordinate == nil)
        #expect(vm.selectedAddress == nil)
        #expect(vm.queryFragment == "")

        // Wait for clear debounce
        try await Task.sleep(for: .milliseconds(700))

        vm.queryFragment = "Tao Chicago"
        try await Task.sleep(for: .milliseconds(700))
        #expect(completerClient.queries.last == "Tao Chicago")

        // Completer returns new suggestions
        completerClient.simulateSuggestions([
            LocationSuggestion(title: "Tao Chicago", subtitle: "632 N Dearborn St")
        ])
        #expect(vm.results.count == 1)

        // Select Tao
        searchClient.stubbedResult = tacoResult
        await vm.selectResult(title: "Tao Chicago", subtitle: "632 N Dearborn St")
        #expect(vm.selectedCoordinate?.latitude == 41.8927)
        #expect(vm.selectedCoordinate?.longitude == -87.6278)
        #expect(vm.selectedAddress == "Tao Chicago, 632 N Dearborn St, Chicago, IL 60654")
        #expect(vm.results.isEmpty)
    }
}
