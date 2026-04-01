# Destination Autocomplete & Map Preview Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the plain-text destination field with MKLocalSearchCompleter-powered autocomplete, a compact map preview with pin, and resolved address label — storing coordinates on Event to eliminate redundant geocoding in TravelService.

**Architecture:** New `LocationSearchViewModel` owns the `MKLocalSearchCompleter` delegate and an injectable `LocalSearchClient` protocol for `MKLocalSearch` resolution. `TravelClient` protocol changes from string-based to coordinate-based. `Event` model gains optional `latitude`/`longitude` fields. UI changes are scoped to `DetailsStep` in `CreateEventView`.

**Tech Stack:** SwiftUI, MapKit (`MKLocalSearchCompleter`, `MKLocalSearch`, `Map` view), CoreLocation (`CLLocationManager`), SwiftData, Swift Testing

---

## File Map

| File | Action | Responsibility |
|------|--------|---------------|
| `GetReady/Models/Event.swift` | Modify | Add `latitude: Double?`, `longitude: Double?` |
| `GetReady/Services/TravelService.swift` | Modify | Change `TravelClient` to accept `CLLocationCoordinate2D`, remove geocoder from `MapKitClient`, remove `.geocodingFailed` |
| `GetReady/ViewModels/LocationSearchViewModel.swift` | Create | `MKLocalSearchCompleter` wrapper, `LocalSearchClient` protocol, `LocalSearchResult`, location permission |
| `GetReady/ViewModels/CreateEventViewModel.swift` | Modify | Add `destinationLatitude`/`destinationLongitude`, update `applyTravelETA` to accept coordinate, update `createEvent` to pass coordinates |
| `GetReady/Views/CreateEventView.swift` | Modify | Replace destination `TextField` with autocomplete + map preview in `DetailsStep`, wire `LocationSearchViewModel` |
| `project.yml` | Modify | Add `INFOPLIST_KEY_NSLocationWhenInUseUsageDescription` |
| `GetReadyTests/TravelServiceTests.swift` | Modify | Update `MockTravelClient` to accept coordinate, remove geocoding failure test |
| `GetReadyTests/CreateEventViewModelTests.swift` | Modify | Update `applyTravelETA` tests to use coordinate, add coordinate-related tests |
| `GetReadyTests/LocationSearchViewModelTests.swift` | Create | Tests for select, clear, nil-coordinate state |

---

### Task 1: Add coordinates to Event model

**Files:**
- Modify: `GetReady/Models/Event.swift`

- [ ] **Step 1: Write the failing test**

Add to `GetReadyTests/CreateEventViewModelTests.swift` (which already exercises `Event` creation):

```swift
@Test("createEvent stores coordinates on event when latitude and longitude are set")
func createEventStoresCoordinates() async throws {
    let container = try makeContainer()
    let context = ModelContext(container)
    let alarmService = AlarmService(scheduler: MockNotificationScheduler())

    let vm = CreateEventViewModel()
    vm.eventName = "Airport Run"
    vm.arrivalTime = Date().addingTimeInterval(7200)
    vm.destination = "JFK Airport, Queens, NY"
    vm.destinationLatitude = 40.6413
    vm.destinationLongitude = -73.7781
    vm.tasks = [TaskDefinition(name: "Travel", defaultDurationMinutes: 30)]

    try await vm.createEvent(in: context, alarmService: alarmService)

    let events = try context.fetch(FetchDescriptor<Event>())
    #expect(events[0].latitude == 40.6413)
    #expect(events[0].longitude == -73.7781)
}

@Test("createEvent stores nil coordinates when no destination selected")
func createEventStoresNilCoordinates() async throws {
    let container = try makeContainer()
    let context = ModelContext(container)
    let alarmService = AlarmService(scheduler: MockNotificationScheduler())

    let vm = CreateEventViewModel()
    vm.eventName = "Night Out"
    vm.arrivalTime = Date().addingTimeInterval(7200)
    vm.tasks = [TaskDefinition(name: "Get dressed", defaultDurationMinutes: 10)]

    try await vm.createEvent(in: context, alarmService: alarmService)

    let events = try context.fetch(FetchDescriptor<Event>())
    #expect(events[0].latitude == nil)
    #expect(events[0].longitude == nil)
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `xcodebuild test -project GetReady.xcodeproj -scheme GetReady -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' 2>&1 | grep -E "(✔|✗|passed|failed)"`
Expected: FAIL — `Event` has no `latitude`/`longitude` properties, `CreateEventViewModel` has no `destinationLatitude`/`destinationLongitude`.

- [ ] **Step 3: Add latitude/longitude to Event**

In `GetReady/Models/Event.swift`, add the two optional fields and update `init`:

```swift
import SwiftData
import Foundation

@Model
final class Event {
    var id: UUID
    var name: String
    var arrivalTime: Date
    var createdAt: Date
    var location: String?
    var latitude: Double?
    var longitude: Double?
    @Relationship(deleteRule: .cascade) var checkpoints: [Checkpoint]

    init(name: String, arrivalTime: Date, location: String? = nil,
         latitude: Double? = nil, longitude: Double? = nil) {
        self.id = UUID()
        self.name = name
        self.arrivalTime = arrivalTime
        self.location = location
        self.latitude = latitude
        self.longitude = longitude
        self.createdAt = Date()
        self.checkpoints = []
    }
}
```

- [ ] **Step 4: Add destinationLatitude/destinationLongitude to CreateEventViewModel and pass them through createEvent**

In `GetReady/ViewModels/CreateEventViewModel.swift`, add two new properties after `destination`:

```swift
var destinationLatitude: Double?
var destinationLongitude: Double?
```

Update `createEvent` to pass them to the `Event` initializer:

```swift
let event = Event(
    name: eventName,
    arrivalTime: arrivalTime,
    location: trimmedDestination.isEmpty ? nil : trimmedDestination,
    latitude: destinationLatitude,
    longitude: destinationLongitude
)
```

- [ ] **Step 5: Regenerate Xcode project and run tests**

Run: `cd /Users/benkaul/Projects/GetReady && xcodegen generate`
Run: `xcodebuild test -project GetReady.xcodeproj -scheme GetReady -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' 2>&1 | grep -E "(✔|✗|passed|failed)"`
Expected: All tests PASS (including the two new coordinate tests).

- [ ] **Step 6: Commit**

```bash
git add GetReady/Models/Event.swift GetReady/ViewModels/CreateEventViewModel.swift GetReadyTests/CreateEventViewModelTests.swift
git commit -m "feat: add latitude/longitude to Event model and CreateEventViewModel"
```

---

### Task 2: Change TravelClient to coordinate-based API

**Files:**
- Modify: `GetReady/Services/TravelService.swift`
- Modify: `GetReadyTests/TravelServiceTests.swift`

- [ ] **Step 1: Update MockTravelClient and tests to use coordinate**

In `GetReadyTests/TravelServiceTests.swift`, replace the entire file:

```swift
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
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `xcodebuild test -project GetReady.xcodeproj -scheme GetReady -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' 2>&1 | grep -E "(✔|✗|passed|failed)"`
Expected: FAIL — `TravelClient` protocol still expects `String`, not `CLLocationCoordinate2D`.

- [ ] **Step 3: Update TravelService to coordinate-based API**

Replace `GetReady/Services/TravelService.swift` entirely:

```swift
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
```

- [ ] **Step 4: Run tests to verify TravelServiceTests pass**

Run: `xcodebuild test -project GetReady.xcodeproj -scheme GetReady -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' 2>&1 | grep -E "(✔|✗|passed|failed)"`
Expected: `TravelServiceTests` PASS. `CreateEventViewModelTests` will have compilation errors (still using string-based API) — that's expected and fixed in Task 3.

- [ ] **Step 5: Commit**

```bash
git add GetReady/Services/TravelService.swift GetReadyTests/TravelServiceTests.swift
git commit -m "refactor: change TravelClient to coordinate-based API, remove geocoding"
```

---

### Task 3: Update CreateEventViewModel.applyTravelETA to use coordinate

**Files:**
- Modify: `GetReady/ViewModels/CreateEventViewModel.swift`
- Modify: `GetReadyTests/CreateEventViewModelTests.swift`

- [ ] **Step 1: Update applyTravelETA tests to use coordinate**

In `GetReadyTests/CreateEventViewModelTests.swift`, replace the `// MARK: - applyTravelETA` section. Replace every `applyTravelETA` test. The key changes:
- `applyTravelETA` now takes a `coordinate: CLLocationCoordinate2D?` parameter instead of reading `vm.destination`
- Tests that checked empty/whitespace destination are replaced with nil-coordinate tests
- Tests that captured `capturedDestinations` now capture `capturedCoordinates`

Replace from `// MARK: - applyTravelETA` through the end of the `applyETAPassesWalkingMode` test (keeping `// MARK: - transportMode` and everything after it unchanged):

```swift
// MARK: - applyTravelETA

@Test("applyTravelETA skips when coordinate is nil")
func applyETASkipsNilCoordinate() async {
    let vm = CreateEventViewModel()
    let tasks = [TaskDefinition(name: "Travel", defaultDurationMinutes: 20)]
    let service = TravelService(client: MockTravelClient(stubbedMinutes: 45))

    let result = await vm.applyTravelETA(tasks: tasks, answers: [], travelService: service, coordinate: nil)

    #expect(result[0].defaultDurationMinutes == 20)
    #expect(vm.travelWarning == nil)
}

@Test("applyTravelETA skips when no travel task present")
func applyETASkipsNoTravelTask() async {
    let vm = CreateEventViewModel()
    let tasks = [TaskDefinition(name: "Get dressed", defaultDurationMinutes: 15)]
    let service = TravelService(client: MockTravelClient(stubbedMinutes: 30))
    let coordinate = CLLocationCoordinate2D(latitude: 40.6413, longitude: -73.7781)

    let result = await vm.applyTravelETA(tasks: tasks, answers: [], travelService: service, coordinate: coordinate)

    #expect(result[0].defaultDurationMinutes == 15)
}

@Test("applyTravelETA updates Travel task duration with ETA")
func applyETAUpdatesTravelTask() async {
    let vm = CreateEventViewModel()
    let tasks = [
        TaskDefinition(name: "Get dressed", defaultDurationMinutes: 15),
        TaskDefinition(name: "Travel", defaultDurationMinutes: 20),
    ]
    let service = TravelService(client: MockTravelClient(stubbedMinutes: 35))
    let coordinate = CLLocationCoordinate2D(latitude: 40.6413, longitude: -73.7781)

    let result = await vm.applyTravelETA(tasks: tasks, answers: [], travelService: service, coordinate: coordinate)

    #expect(result[0].defaultDurationMinutes == 15) // unchanged
    #expect(result[1].defaultDurationMinutes == 35) // updated to ETA
    #expect(vm.travelWarning == nil)
}

@Test("applyTravelETA updates Travel to airport task duration with ETA")
func applyETAUpdatesTravelToAirportTask() async {
    let vm = CreateEventViewModel()
    let tasks = [TaskDefinition(name: "Travel to airport", defaultDurationMinutes: 45)]
    let service = TravelService(client: MockTravelClient(stubbedMinutes: 52))
    let coordinate = CLLocationCoordinate2D(latitude: 51.4700, longitude: -0.4543)

    let result = await vm.applyTravelETA(tasks: tasks, answers: [], travelService: service, coordinate: coordinate)

    #expect(result[0].defaultDurationMinutes == 52)
}

@Test("applyTravelETA falls back to original duration and sets warning on error")
func applyETAFallsBackOnError() async {
    let vm = CreateEventViewModel()
    let tasks = [TaskDefinition(name: "Travel", defaultDurationMinutes: 20)]
    let service = TravelService(client: MockTravelClient(stubbedMinutes: 0, stubbedError: TravelServiceError.noRouteFound))
    let coordinate = CLLocationCoordinate2D(latitude: 0.0, longitude: 0.0)

    let result = await vm.applyTravelETA(tasks: tasks, answers: [], travelService: service, coordinate: coordinate)

    #expect(result[0].defaultDurationMinutes == 20)
    #expect(vm.travelWarning != nil)
}

@Test("applyTravelETA clears travelWarning on subsequent successful call")
func applyETAClearsWarningOnSuccess() async {
    let vm = CreateEventViewModel()
    let tasks = [TaskDefinition(name: "Travel", defaultDurationMinutes: 20)]
    let coordinate = CLLocationCoordinate2D(latitude: 40.6413, longitude: -73.7781)

    let failService = TravelService(client: MockTravelClient(stubbedMinutes: 0, stubbedError: TravelServiceError.noRouteFound))
    _ = await vm.applyTravelETA(tasks: tasks, answers: [], travelService: failService, coordinate: coordinate)
    #expect(vm.travelWarning != nil)

    let successService = TravelService(client: MockTravelClient(stubbedMinutes: 30))
    let result = await vm.applyTravelETA(tasks: tasks, answers: [], travelService: successService, coordinate: coordinate)
    #expect(result[0].defaultDurationMinutes == 30)
    #expect(vm.travelWarning == nil)
}

@Test("applyTravelETA passes automobile mode for Driving answer")
func applyETAPassesAutomobileMode() async {
    let vm = CreateEventViewModel()
    let tasks = [TaskDefinition(name: "Travel", defaultDurationMinutes: 20)]
    let answers = [QuestionAnswer(
        questionID: UUID(),
        questionText: "How are you getting there?",
        selectedOptionLabel: "Driving (~20 min)",
        questionKind: .transport
    )]
    let client = MockTravelClient(stubbedMinutes: 30)
    let service = TravelService(client: client)
    let coordinate = CLLocationCoordinate2D(latitude: 40.6413, longitude: -73.7781)

    _ = await vm.applyTravelETA(tasks: tasks, answers: answers, travelService: service, coordinate: coordinate)

    #expect(client.capturedModes == [.automobile])
    #expect(client.capturedCoordinates.count == 1)
    #expect(client.capturedCoordinates[0].latitude == 40.6413)
    #expect(client.capturedCoordinates[0].longitude == -73.7781)
}

@Test("applyTravelETA passes transit mode for Public transit answer")
func applyETAPassesTransitMode() async {
    let vm = CreateEventViewModel()
    let tasks = [TaskDefinition(name: "Travel", defaultDurationMinutes: 20)]
    let answers = [QuestionAnswer(
        questionID: UUID(),
        questionText: "How are you commuting?",
        selectedOptionLabel: "Public transit (~30 min)",
        questionKind: .transport
    )]
    let client = MockTravelClient(stubbedMinutes: 30)
    let service = TravelService(client: client)
    let coordinate = CLLocationCoordinate2D(latitude: 40.6413, longitude: -73.7781)

    _ = await vm.applyTravelETA(tasks: tasks, answers: answers, travelService: service, coordinate: coordinate)

    #expect(client.capturedModes == [.transit])
}

@Test("applyTravelETA passes walking mode for Walking answer")
func applyETAPassesWalkingMode() async {
    let vm = CreateEventViewModel()
    let tasks = [TaskDefinition(name: "Travel", defaultDurationMinutes: 20)]
    let answers = [QuestionAnswer(
        questionID: UUID(),
        questionText: "How are you getting there?",
        selectedOptionLabel: "Walking (~15 min)",
        questionKind: .transport
    )]
    let client = MockTravelClient(stubbedMinutes: 30)
    let service = TravelService(client: client)
    let coordinate = CLLocationCoordinate2D(latitude: 40.6413, longitude: -73.7781)

    _ = await vm.applyTravelETA(tasks: tasks, answers: answers, travelService: service, coordinate: coordinate)

    #expect(client.capturedModes == [.walking])
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `xcodebuild test -project GetReady.xcodeproj -scheme GetReady -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' 2>&1 | grep -E "(✔|✗|passed|failed)"`
Expected: FAIL — `applyTravelETA` doesn't accept `coordinate` parameter yet.

- [ ] **Step 3: Update applyTravelETA in CreateEventViewModel**

In `GetReady/ViewModels/CreateEventViewModel.swift`, replace the `applyTravelETA` method:

```swift
func applyTravelETA(
    tasks: [TaskDefinition],
    answers: [QuestionAnswer],
    travelService: TravelService,
    coordinate: CLLocationCoordinate2D?
) async -> [TaskDefinition] {
    guard let coordinate else { return tasks }

    let travelTaskNames: Set<String> = ["Travel", "Travel to airport"]
    guard let travelIndex = tasks.firstIndex(where: { travelTaskNames.contains($0.name) }) else {
        return tasks
    }

    let mode = Self.transportMode(from: answers)
    do {
        let minutes = try await travelService.eta(to: coordinate, mode: mode)
        var updated = tasks
        updated[travelIndex].defaultDurationMinutes = minutes
        travelWarning = nil
        return updated
    } catch {
        travelWarning = "Couldn't get live travel time — using estimated duration instead."
        return tasks
    }
}
```

Also add `import CoreLocation` at the top of the file (needed for `CLLocationCoordinate2D`).

- [ ] **Step 4: Run tests to verify they pass**

Run: `xcodebuild test -project GetReady.xcodeproj -scheme GetReady -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' 2>&1 | grep -E "(✔|✗|passed|failed)"`
Expected: All tests PASS.

- [ ] **Step 5: Commit**

```bash
git add GetReady/ViewModels/CreateEventViewModel.swift GetReadyTests/CreateEventViewModelTests.swift
git commit -m "refactor: update applyTravelETA to accept coordinate instead of string"
```

---

### Task 4: Create LocationSearchViewModel with LocalSearchClient protocol

**Files:**
- Create: `GetReady/ViewModels/LocationSearchViewModel.swift`
- Create: `GetReadyTests/LocationSearchViewModelTests.swift`

- [ ] **Step 1: Write the failing tests**

Create `GetReadyTests/LocationSearchViewModelTests.swift`:

```swift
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

        // isResolving should be false before and after (async test can't observe mid-call)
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
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `cd /Users/benkaul/Projects/GetReady && xcodegen generate`
Run: `xcodebuild test -project GetReady.xcodeproj -scheme GetReady -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' 2>&1 | grep -E "(✔|✗|passed|failed)"`
Expected: FAIL — `LocationSearchViewModel`, `LocalSearchClient`, and `LocalSearchResult` don't exist.

- [ ] **Step 3: Implement LocationSearchViewModel**

Create `GetReady/ViewModels/LocationSearchViewModel.swift`:

```swift
import Foundation
import MapKit
import CoreLocation
import Observation

// MARK: - Protocol (enables test injection)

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
final class LocationSearchViewModel: NSObject, MKLocalSearchCompleterDelegate, CLLocationManagerDelegate {
    var queryFragment: String = "" {
        didSet { scheduleCompleterUpdate() }
    }
    var results: [MKLocalSearchCompletion] = []
    var selectedCoordinate: CLLocationCoordinate2D?
    var selectedAddress: String?
    var isResolving: Bool = false

    private let searchClient: LocalSearchClient
    private let completer: MKLocalSearchCompleter
    private let locationManager: CLLocationManager
    private var debounceTask: Task<Void, Never>?
    private var hasRequestedPermission = false

    init(searchClient: LocalSearchClient = MapKitSearchClient()) {
        self.searchClient = searchClient
        self.completer = MKLocalSearchCompleter()
        self.locationManager = CLLocationManager()
        super.init()
        completer.delegate = self
        completer.resultTypes = .query
        locationManager.delegate = self
    }

    // MARK: - Public

    func requestLocationPermissionIfNeeded() {
        guard !hasRequestedPermission else { return }
        hasRequestedPermission = true
        locationManager.requestWhenInUseAuthorization()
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
            if fragment.trimmingCharacters(in: .whitespaces).isEmpty {
                self.results = []
            } else {
                self.completer.queryFragment = fragment
            }
        }
    }

    // MARK: - MKLocalSearchCompleterDelegate

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        Task { @MainActor in
            self.results = completer.results
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        Task { @MainActor in
            self.results = []
        }
    }

    // MARK: - CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            if manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways {
                if let location = manager.location {
                    let region = MKCoordinateRegion(
                        center: location.coordinate,
                        latitudinalMeters: 50_000,
                        longitudinalMeters: 50_000
                    )
                    self.completer.region = region
                }
            }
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

- [ ] **Step 4: Regenerate Xcode project and run tests**

Run: `cd /Users/benkaul/Projects/GetReady && xcodegen generate`
Run: `xcodebuild test -project GetReady.xcodeproj -scheme GetReady -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' 2>&1 | grep -E "(���|✗|passed|failed)"`
Expected: All tests PASS.

- [ ] **Step 5: Commit**

```bash
git add GetReady/ViewModels/LocationSearchViewModel.swift GetReadyTests/LocationSearchViewModelTests.swift
git commit -m "feat: add LocationSearchViewModel with LocalSearchClient protocol"
```

---

### Task 5: Add location permission key to project.yml

**Files:**
- Modify: `project.yml`

- [ ] **Step 1: Add NSLocationWhenInUseUsageDescription to project.yml**

In `project.yml`, under `targets.GetReady.settings.base`, add:

```yaml
INFOPLIST_KEY_NSLocationWhenInUseUsageDescription: "GetReady uses your location to show nearby places and calculate accurate travel times."
```

- [ ] **Step 2: Regenerate Xcode project**

Run: `cd /Users/benkaul/Projects/GetReady && xcodegen generate`

- [ ] **Step 3: Verify the key is in the generated project**

Run: `grep -r "NSLocationWhenInUseUsageDescription" /Users/benkaul/Projects/GetReady/GetReady.xcodeproj/project.pbxproj`
Expected: The key appears in the build settings.

- [ ] **Step 4: Commit**

```bash
git add project.yml
git commit -m "chore: add location permission usage description to project.yml"
```

---

### Task 6: Wire autocomplete UI into DetailsStep

**Files:**
- Modify: `GetReady/Views/CreateEventView.swift`

- [ ] **Step 1: Add LocationSearchViewModel as @State and wire to DetailsStep**

In `CreateEventView`, add a new `@State`:

```swift
@State private var locationSearchVM = LocationSearchViewModel()
```

Pass it to `DetailsStep`:

```swift
case .details:
    DetailsStep(vm: vm, locationSearchVM: locationSearchVM)
```

Update `buildAndAdvance()` to sync location data and pass coordinate:

```swift
private func buildAndAdvance() async {
    isCreating = true
    defer { isCreating = false }
    guard let template = vm.selectedTemplate else { return }
    do {
        let aiTasks = try await questionnaireVM.buildTasks(aiService: aiService, template: template)
        let updatedTasks = await vm.applyTravelETA(
            tasks: aiTasks,
            answers: questionnaireVM.answers,
            travelService: travelService,
            coordinate: locationSearchVM.selectedCoordinate
        )
        withAnimation(.easeInOut(duration: 0.3)) {
            vm.tasks = updatedTasks
            vm.currentStep = .taskReview
        }
    } catch {
        errorMessage = error.localizedDescription
    }
}
```

- [ ] **Step 2: Replace DetailsStep destination section with autocomplete UI**

Replace the entire `DetailsStep` struct:

```swift
private struct DetailsStep: View {
    @Bindable var vm: CreateEventViewModel
    @Bindable var locationSearchVM: LocationSearchViewModel

    var body: some View {
        Form {
            Section("Event name") {
                TextField("e.g. Saturday night out", text: $vm.eventName)
            }

            Section("Arrival / deadline time") {
                DatePicker(
                    "When do you need to be there?",
                    selection: $vm.arrivalTime,
                    in: Date.now...,
                    displayedComponents: [.date, .hourAndMinute]
                )
                .datePickerStyle(.graphical)
            }

            Section {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Search for a place", text: $locationSearchVM.queryFragment)
                        .autocorrectionDisabled()
                        .textContentType(.fullStreetAddress)
                        .onTapGesture {
                            locationSearchVM.requestLocationPermissionIfNeeded()
                        }
                    if locationSearchVM.selectedCoordinate != nil {
                        Button {
                            locationSearchVM.clearSelection()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }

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

                if locationSearchVM.isResolving {
                    HStack {
                        ProgressView()
                        Text("Resolving location...")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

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

                if let address = locationSearchVM.selectedAddress {
                    Text(address)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Where are you going?")
            } footer: {
                Text("Used to calculate real travel time.")
                    .font(.caption)
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                syncLocationToVM()
                withAnimation(.easeInOut(duration: 0.3)) {
                    vm.currentStep = vm.nextStepAfterDetails
                }
            } label: {
                Text("Next")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .padding()
            .disabled(vm.eventName.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private func syncLocationToVM() {
        vm.destination = locationSearchVM.selectedAddress ?? locationSearchVM.queryFragment
        vm.destinationLatitude = locationSearchVM.selectedCoordinate?.latitude
        vm.destinationLongitude = locationSearchVM.selectedCoordinate?.longitude
    }
}
```

- [ ] **Step 3: Add `import MapKit` to CreateEventView.swift**

Add at the top of the file alongside the other imports:

```swift
import MapKit
```

- [ ] **Step 4: Regenerate Xcode project and build**

Run: `cd /Users/benkaul/Projects/GetReady && xcodegen generate`
Run: `xcodebuild build -project GetReady.xcodeproj -scheme GetReady -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' 2>&1 | tail -5`
Expected: BUILD SUCCEEDED.

- [ ] **Step 5: Run full test suite**

Run: `xcodebuild test -project GetReady.xcodeproj -scheme GetReady -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' 2>&1 | grep -E "(✔|✗|passed|failed)"`
Expected: All tests PASS.

- [ ] **Step 6: Commit**

```bash
git add GetReady/Views/CreateEventView.swift
git commit -m "feat: replace destination text field with autocomplete and map preview"
```

---

### Task 7: Update CLAUDE.md and plan

**Files:**
- Modify: `CLAUDE.md`
- Modify: `docs/superpowers/plans/2026-03-29-destination-autocomplete.md` (mark complete)

- [ ] **Step 1: Update CLAUDE.md**

Add `LocationSearchViewModel` to the project structure under `ViewModels/`.

Update the "Where are you going?" section description under **Event Creation Flow** to mention autocomplete.

Add under **Key Conventions**:

```
**`LocationSearchViewModel`** — `@Observable @MainActor final class`, wraps `MKLocalSearchCompleter` (delegate-based). Injectable `LocalSearchClient: Sendable` protocol enables test mocking of `MKLocalSearch` resolution. `MapKitSearchClient` is the real implementation.
```

Update `Event` model in the Data Models section to include `latitude: Double?` and `longitude: Double?`.

Update `TravelService` section to note coordinate-based API (no longer geocodes strings).

Update test count.

- [ ] **Step 2: Commit everything**

```bash
git add CLAUDE.md docs/superpowers/plans/2026-03-29-destination-autocomplete.md
git commit -m "docs: update CLAUDE.md for destination autocomplete feature"
```

---

## Self-Review

**Spec coverage:**
- ✅ Section 1 (Data Model): Task 1 adds `latitude`/`longitude` to `Event`
- ✅ Section 2 (LocationSearchViewModel): Task 4 creates it with `LocalSearchClient` protocol
- ✅ Section 3 (UI Changes): Task 6 builds the autocomplete + map preview in `DetailsStep`
- ✅ Section 4 (TravelService Changes): Tasks 2 + 3 handle `TravelClient` protocol change and `applyTravelETA` update
- ✅ Section 5 (Testing): Tests written in Tasks 1, 2, 3, 4
- ✅ Section 6 (Files Affected): All files covered
- ✅ Location permission: Task 5 adds `INFOPLIST_KEY`, Task 4 implements `CLLocationManager` request

**Placeholder scan:** No TBD/TODO/placeholders found.

**Type consistency:** `LocalSearchClient`, `LocalSearchResult`, `MockLocalSearchClient`, `selectedCoordinate`, `selectedAddress`, `queryFragment`, `selectResult(title:subtitle:)`, `clearSelection()` — all consistent across Tasks 4 and 6.
