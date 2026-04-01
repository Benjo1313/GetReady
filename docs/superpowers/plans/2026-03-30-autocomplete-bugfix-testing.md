# Autocomplete Bugfix & Testing Harness Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix two bugs in the destination autocomplete (results stop appearing for addresses/POIs; map doesn't update on re-selection) and build a robust, injectable testing harness that enables comprehensive unit tests for the entire autocomplete flow.

**Architecture:** Extract `MKLocalSearchCompleter` interaction into an injectable `LocationCompleterClient` protocol with a `MapKitCompleterClient` real implementation and a `MockCompleterClient` for tests. Replace `[MKLocalSearchCompletion]` with a Sendable `LocationSuggestion` value type so results can be created and asserted in tests. Fix `resultTypes` to include addresses and POIs. Fix Map view identity to force re-render on coordinate change.

**Tech Stack:** Swift 6 / SwiftUI, MapKit (`MKLocalSearchCompleter`, `MKLocalSearch`), Swift Testing (`@Suite`, `@Test`, `#expect`), xcodegen

---

## File Map

| Action | File | Responsibility |
|--------|------|----------------|
| Create | `GetReady/ViewModels/LocationCompleterClient.swift` | `LocationSuggestion` value type + `LocationCompleterClient` protocol |
| Create | `GetReady/Services/MapKitCompleterClient.swift` | Real `MKLocalSearchCompleter` wrapper — owns completer + CLLocationManager, fixes `resultTypes` bug |
| Modify | `GetReady/ViewModels/LocationSearchViewModel.swift` | Remove `NSObject`/delegate conformances, inject `LocationCompleterClient`, use `LocationSuggestion` |
| Modify | `GetReady/Views/CreateEventView.swift` | Use `LocationSuggestion` in `ForEach`, add `.id()` to `Map` to fix re-render bug |
| Modify | `GetReadyTests/LocationSearchViewModelTests.swift` | Update existing tests + add 8 new tests covering debounce, re-selection, full flow |

---

### Task 1: Create `LocationSuggestion` and `LocationCompleterClient` protocol

**Files:**
- Create: `GetReady/ViewModels/LocationCompleterClient.swift`

- [ ] **Step 1: Create the protocol file**

```swift
// GetReady/ViewModels/LocationCompleterClient.swift
import Foundation
import MapKit

// MARK: - Value type (replaces MKLocalSearchCompletion in public API)

struct LocationSuggestion: Hashable, Sendable, Identifiable {
    let title: String
    let subtitle: String
    var id: String { "\(title)|\(subtitle)" }
}

// MARK: - Protocol (enables test injection of MKLocalSearchCompleter)

@MainActor
protocol LocationCompleterClient: AnyObject {
    /// Called by the client whenever suggestions change (new results or error/empty).
    var onSuggestionsChanged: (([LocationSuggestion]) -> Void)? { get set }

    /// Forward the user's current search text to the completer.
    func updateQuery(_ fragment: String)

    /// Request location permission (for region-biasing autocomplete results).
    func requestLocationPermission()
}
```

- [ ] **Step 2: Run xcodegen to pick up the new file**

```bash
cd /Users/benkaul/Projects/GetReady && xcodegen generate
```

- [ ] **Step 3: Build to confirm it compiles**

```bash
xcodebuild build \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | tail -5
```

Expected: BUILD SUCCEEDED

- [ ] **Step 4: Commit**

```bash
git add GetReady/ViewModels/LocationCompleterClient.swift
git commit -m "feat: add LocationSuggestion value type and LocationCompleterClient protocol"
```

---

### Task 2: Create `MapKitCompleterClient` (real implementation — fixes `resultTypes` bug)

**Files:**
- Create: `GetReady/Services/MapKitCompleterClient.swift`

The current bug: `completer.resultTypes = .query` only returns search-suggestion completions. Addresses like "123 Main St" and POIs like "McDonalds" or "Tao Chicago" return no results because `.query` excludes `.address` and `.pointOfInterest` types.

- [ ] **Step 1: Create the real implementation**

```swift
// GetReady/Services/MapKitCompleterClient.swift
import Foundation
import MapKit
import CoreLocation

@MainActor
final class MapKitCompleterClient: NSObject, LocationCompleterClient,
    @preconcurrency MKLocalSearchCompleterDelegate,
    @preconcurrency CLLocationManagerDelegate {

    var onSuggestionsChanged: (([LocationSuggestion]) -> Void)?

    private let completer: MKLocalSearchCompleter
    private let locationManager: CLLocationManager
    private var hasRequestedPermission = false

    override init() {
        self.completer = MKLocalSearchCompleter()
        self.locationManager = CLLocationManager()
        super.init()
        completer.delegate = self
        // BUG FIX: was `.query` — now includes addresses ("123 Main St")
        // and points of interest ("McDonalds", "Tao Chicago").
        completer.resultTypes = [.address, .pointOfInterest]
        locationManager.delegate = self
    }

    // MARK: - LocationCompleterClient

    func updateQuery(_ fragment: String) {
        if fragment.trimmingCharacters(in: .whitespaces).isEmpty {
            onSuggestionsChanged?([])
        } else {
            completer.queryFragment = fragment
        }
    }

    func requestLocationPermission() {
        guard !hasRequestedPermission else { return }
        hasRequestedPermission = true
        locationManager.requestWhenInUseAuthorization()
    }

    // MARK: - MKLocalSearchCompleterDelegate

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        onSuggestionsChanged?(completer.results.map {
            LocationSuggestion(title: $0.title, subtitle: $0.subtitle)
        })
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        onSuggestionsChanged?([])
    }

    // MARK: - CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways {
            if let location = manager.location {
                completer.region = MKCoordinateRegion(
                    center: location.coordinate,
                    latitudinalMeters: 50_000,
                    longitudinalMeters: 50_000
                )
            }
        }
    }
}
```

- [ ] **Step 2: Run xcodegen and build**

```bash
cd /Users/benkaul/Projects/GetReady && xcodegen generate
xcodebuild build \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | tail -5
```

Expected: BUILD SUCCEEDED

- [ ] **Step 3: Commit**

```bash
git add GetReady/Services/MapKitCompleterClient.swift
git commit -m "feat: add MapKitCompleterClient with address + POI result types (fixes autocomplete bug)"
```

---

### Task 3: Refactor `LocationSearchViewModel` to use `LocationCompleterClient`

**Files:**
- Modify: `GetReady/ViewModels/LocationSearchViewModel.swift`

Key changes:
- Remove `NSObject` superclass and `MKLocalSearchCompleterDelegate` / `CLLocationManagerDelegate` conformances
- Remove the private `completer`, `locationManager`, `hasRequestedPermission` properties
- Inject `LocationCompleterClient` alongside existing `LocalSearchClient`
- Change `results` from `[MKLocalSearchCompletion]` to `[LocationSuggestion]`
- Wire `completerClient.onSuggestionsChanged` to update `results`
- Debounce calls `completerClient.updateQuery()` instead of setting `completer.queryFragment` directly

- [ ] **Step 1: Replace the entire LocationSearchViewModel**

Replace the full contents of `GetReady/ViewModels/LocationSearchViewModel.swift` with:

```swift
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
```

- [ ] **Step 2: Build to confirm it compiles**

```bash
xcodebuild build \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | tail -5
```

Expected: BUILD SUCCEEDED (the view file may have warnings about `MKLocalSearchCompletion` — that's fixed in Task 5)

- [ ] **Step 3: Run existing tests (they may need minor updates — see Task 4)**

```bash
xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(✔|✗|passed|failed)"
```

- [ ] **Step 4: Commit**

```bash
git add GetReady/ViewModels/LocationSearchViewModel.swift
git commit -m "refactor: extract completer into injectable LocationCompleterClient, use LocationSuggestion"
```

---

### Task 4: Update existing tests and add comprehensive new tests

**Files:**
- Modify: `GetReadyTests/LocationSearchViewModelTests.swift`

Replace the entire test file. This includes:
- `MockCompleterClient` — test double for `LocationCompleterClient`
- Updated `MockLocalSearchClient` — unchanged from before
- 5 existing tests (updated to inject `MockCompleterClient`)
- 8 new tests covering debounce forwarding, suggestion delivery, re-selection after clear, empty query handling, permission forwarding, and a full end-to-end flow

- [ ] **Step 1: Write the updated test file**

Replace the full contents of `GetReadyTests/LocationSearchViewModelTests.swift` with:

```swift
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

        // Wait for debounce (300ms) + margin
        try await Task.sleep(for: .milliseconds(450))

        #expect(completer.queries == ["123 Main St"])
    }

    @Test("debounce does not forward query when a coordinate is already selected")
    func debounceSkipsWhenSelected() async throws {
        let (vm, _, completer) = makeVM(searchResult: jfkResult)

        // Select a result first (sets selectedCoordinate)
        await vm.selectResult(title: "JFK", subtitle: "Queens")

        // Now type something — should NOT forward to completer
        vm.queryFragment = "McDonalds"
        try await Task.sleep(for: .milliseconds(450))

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

    @Test("empty query clears suggestions via completer")
    func emptyQueryForwardsEmpty() async throws {
        let (vm, _, completer) = makeVM()

        // Simulate having some results
        completer.simulateSuggestions([
            LocationSuggestion(title: "Tao", subtitle: "Chicago, IL")
        ])
        #expect(vm.results.count == 1)

        // Set query to empty string — debounce should forward empty to completer
        vm.queryFragment = ""
        try await Task.sleep(for: .milliseconds(450))

        // updateQuery("") is called by completerClient, which calls onSuggestionsChanged([])
        // The completer client calls updateQuery("") which is an empty string.
        // In the real implementation, MapKitCompleterClient.updateQuery fires onSuggestionsChanged([])
        // for empty queries. In the mock, we need to verify the query was forwarded.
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

        // clearSelection sets queryFragment to "" which triggers debounce,
        // but the guard `selectedCoordinate == nil` now passes.
        // Wait for the empty-query debounce to fire
        try await Task.sleep(for: .milliseconds(450))
        completer.queries.removeAll()

        // Now type a new query — should forward
        vm.queryFragment = "Tao Chicago"
        try await Task.sleep(for: .milliseconds(450))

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

    @Test("full flow: search → select → clear → re-search → re-select updates coordinate")
    func fullFlowSearchSelectClearReselect() async throws {
        // Set up search client to return different results based on title
        let searchClient = MockLocalSearchClient()
        let completerClient = MockCompleterClient()
        let vm = LocationSearchViewModel(searchClient: searchClient, completerClient: completerClient)

        // Phase 1: Search for JFK
        vm.queryFragment = "JFK"
        try await Task.sleep(for: .milliseconds(450))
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
        try await Task.sleep(for: .milliseconds(450))

        vm.queryFragment = "Tao Chicago"
        try await Task.sleep(for: .milliseconds(450))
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
```

- [ ] **Step 2: Run tests to verify all pass**

```bash
xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(✔|✗|passed|failed)"
```

Expected: All 13 LocationSearchViewModel tests pass (5 existing + 8 new). 108 total tests across 11 suites.

- [ ] **Step 3: Commit**

```bash
git add GetReadyTests/LocationSearchViewModelTests.swift
git commit -m "test: add comprehensive autocomplete flow tests with MockCompleterClient"
```

---

### Task 5: Fix Map view not updating on re-selection

**Files:**
- Modify: `GetReady/Views/CreateEventView.swift`

Two changes:
1. `ForEach` — change from `[MKLocalSearchCompletion]` (using `id: \.self`) to `[LocationSuggestion]` (which is `Identifiable`)
2. `Map` — add `.id()` modifier keyed on the coordinate so SwiftUI destroys and recreates the Map when the pin location changes. Without this, `Map(initialPosition:)` only sets the camera once at creation time.

- [ ] **Step 1: Update the DetailsStep ForEach to use LocationSuggestion**

In `GetReady/Views/CreateEventView.swift`, find the `ForEach` in the destination section (around line 217):

Replace:
```swift
                if !locationSearchVM.results.isEmpty && locationSearchVM.selectedCoordinate == nil {
                    ForEach(locationSearchVM.results, id: \.self) { completion in
                        Button {
                            Task {
                                await locationSearchVM.selectResult(
                                    title: completion.title,
                                    subtitle: completion.subtitle
                                )
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(completion.title)
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                if !completion.subtitle.isEmpty {
                                    Text(completion.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
```

With:
```swift
                if !locationSearchVM.results.isEmpty && locationSearchVM.selectedCoordinate == nil {
                    ForEach(locationSearchVM.results) { suggestion in
                        Button {
                            Task {
                                await locationSearchVM.selectResult(
                                    title: suggestion.title,
                                    subtitle: suggestion.subtitle
                                )
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(suggestion.title)
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                if !suggestion.subtitle.isEmpty {
                                    Text(suggestion.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
```

- [ ] **Step 2: Add `.id()` to the Map view to force re-creation on coordinate change**

In the same file, find the `Map` block (around line 249):

Replace:
```swift
                if let coordinate = locationSearchVM.selectedCoordinate {
                    Map(initialPosition: .region(MKCoordinateRegion(
                        center: coordinate,
                        latitudinalMeters: 1000,
                        longitudinalMeters: 1000
                    ))) {
                        Marker("", coordinate: coordinate)
                    }
                    .frame(height: 80)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .allowsHitTesting(false)
                }
```

With:
```swift
                if let coordinate = locationSearchVM.selectedCoordinate {
                    Map(initialPosition: .region(MKCoordinateRegion(
                        center: coordinate,
                        latitudinalMeters: 1000,
                        longitudinalMeters: 1000
                    ))) {
                        Marker("", coordinate: coordinate)
                    }
                    .frame(height: 80)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .allowsHitTesting(false)
                    .id("\(coordinate.latitude),\(coordinate.longitude)")
                }
```

The `.id()` modifier tells SwiftUI to treat this as a new view whenever the coordinate changes, forcing the `Map` to re-initialize with the new `initialPosition`.

- [ ] **Step 3: Build and run full test suite**

```bash
cd /Users/benkaul/Projects/GetReady && xcodegen generate
xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(✔|✗|passed|failed)"
```

Expected: 108 tests passing across 11 suites, BUILD SUCCEEDED.

- [ ] **Step 4: Commit**

```bash
git add GetReady/Views/CreateEventView.swift
git commit -m "fix: Map view updates on re-selection, use LocationSuggestion in ForEach"
```

---

### Task 6: Update CLAUDE.md and final verification

**Files:**
- Modify: `GetReady/CLAUDE.md`

- [ ] **Step 1: Update project structure**

Add `LocationCompleterClient.swift` to the ViewModels section and `MapKitCompleterClient.swift` to the Services section in the project structure tree.

In the ViewModels section, add after `LocationSearchViewModel.swift`:
```
│   ├── LocationCompleterClient.swift  — LocationSuggestion value type + LocationCompleterClient protocol
```

In the Services section, add after `TravelService.swift`:
```
│   └── MapKitCompleterClient.swift    — MKLocalSearchCompleter wrapper (real LocationCompleterClient impl)
```

- [ ] **Step 2: Update LocationSearchViewModel convention**

Find the `LocationSearchViewModel` key convention and update it:

Replace:
```
**`LocationSearchViewModel`** — `@Observable @MainActor final class`, wraps `MKLocalSearchCompleter` (delegate-based) with 300ms debounce. Injectable `LocalSearchClient: Sendable` protocol enables test mocking of `MKLocalSearch` resolution. `MapKitSearchClient` is the real implementation. `CLLocationManager` biases results to user's location when permitted. `MockLocalSearchClient` lives in `LocationSearchViewModelTests.swift`.
```

With:
```
**`LocationSearchViewModel`** — `@Observable @MainActor final class` with 300ms debounce. Two injectable protocols: `LocalSearchClient: Sendable` (resolves a suggestion to coordinate + address; real impl `MapKitSearchClient`) and `LocationCompleterClient` (streams autocomplete suggestions; real impl `MapKitCompleterClient` wrapping `MKLocalSearchCompleter` with `.address` + `.pointOfInterest` result types). `LocationSuggestion` is a `Hashable, Sendable, Identifiable` value type replacing `MKLocalSearchCompletion` in the ViewModel's public API. `MockLocalSearchClient` and `MockCompleterClient` live in `LocationSearchViewModelTests.swift`.
```

- [ ] **Step 3: Update test count**

Update the test count line from:
```
100 tests currently passing across 11 suites.
```
To:
```
108 tests currently passing across 11 suites.
```

- [ ] **Step 4: Run full test suite one final time**

```bash
xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(✔|✗|passed|failed)"
```

Expected: 108 tests passing, 0 failures.

- [ ] **Step 5: Commit**

```bash
git add GetReady/CLAUDE.md
git commit -m "docs: update CLAUDE.md for LocationCompleterClient refactor and new tests"
```
