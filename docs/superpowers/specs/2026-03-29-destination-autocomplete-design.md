# Destination Autocomplete & Map Preview

## Overview

Replace the plain-text destination field in the CreateEventView Details step with an address autocomplete powered by `MKLocalSearchCompleter`, a compact map preview with pin, and a resolved address label. Store coordinates on `Event` to eliminate redundant geocoding in `TravelService`.

## Decisions

| Decision | Choice | Rationale |
|----------|--------|-----------|
| Autocomplete UX | Inline dropdown below text field | Keeps user in form context; simplest to build |
| Map preview | Compact map (~80pt) + resolved address label | Visual + textual confirmation without dominating the form |
| Location permission | Request on first destination field interaction | Natural context; completer works without it (just unbiased) |
| TravelService API | Replace string with coordinate | Single call site; eliminates geocoding step and failure mode |
| Autocomplete ownership | New `LocationSearchViewModel` | UI-bound state; doesn't fit actor/service pattern |

---

## 1. Data Model Changes

### Event

Add two optional fields:

```swift
@Model final class Event {
    // ... existing fields ...
    var latitude: Double?
    var longitude: Double?
}
```

Both nil when no destination is selected. Set together from the autocomplete-resolved coordinate. `Event.location` (String?) is retained for display.

Update `init` to accept optional `latitude`/`longitude`:

```swift
init(name: String, arrivalTime: Date, location: String? = nil,
     latitude: Double? = nil, longitude: Double? = nil)
```

### TravelClient Protocol

```swift
// Before
protocol TravelClient: Sendable {
    func eta(to destination: String, mode: MKDirectionsTransportType) async throws -> Int
}

// After
protocol TravelClient: Sendable {
    func eta(to coordinate: CLLocationCoordinate2D, mode: MKDirectionsTransportType) async throws -> Int
}
```

### TravelServiceError

Remove `.geocodingFailed`. Keep `.noRouteFound`.

---

## 2. LocationSearchViewModel

New `@Observable @MainActor final class` that wraps `MKLocalSearchCompleter`.

### State

| Property | Type | Purpose |
|----------|------|---------|
| `queryFragment` | `String` | Bound to text field, forwarded to completer (debounced ~300ms) |
| `results` | `[MKLocalSearchCompletion]` | Autocomplete suggestions |
| `selectedAddress` | `String?` | Resolved display name (e.g. "JFK International Airport, Queens, NY") |
| `selectedCoordinate` | `CLLocationCoordinate2D?` | Resolved coordinates for map pin + TravelService |
| `isResolving` | `Bool` | Loading state during MKLocalSearch resolution |

### Behavior

- Creates `MKLocalSearchCompleter` on init with `.query` result type, sets itself as delegate
- `queryFragment` changes debounced (~300ms) before forwarding to `completer.queryFragment`
- `completerDidUpdateResults(_:)` populates `results`
- `select(_ completion: MKLocalSearchCompletion)` → calls `MKLocalSearch` to resolve → sets `selectedCoordinate`, `selectedAddress`, replaces `queryFragment` with selected text, clears `results`
- Clear action resets `selectedCoordinate`, `selectedAddress`, and `queryFragment`

### Location Permission

- Uses `CLLocationManager` to request "when in use" permission on first text field interaction
- If granted, biases `completer.region` to user's current location
- If denied, completer still functions with unbiased results

### Testability

Injectable `LocalSearchClient` protocol for `MKLocalSearch` resolution:

```swift
protocol LocalSearchClient: Sendable {
    func resolve(title: String, subtitle: String) async throws -> LocalSearchResult
}

struct LocalSearchResult: Sendable {
    let coordinate: CLLocationCoordinate2D
    let formattedAddress: String
}
```

The real implementation (`MapKitSearchClient`) creates an `MKLocalSearch.Request` from the title/subtitle strings. The protocol takes plain strings instead of `MKLocalSearchCompletion` because `MKLocalSearchCompletion` has no public initializer and can't be constructed in tests.

`MKLocalSearchCompleter` itself is delegate-based with read-only results — tests verify VM reactions to state changes rather than driving the completer.

---

## 3. UI Changes (DetailsStep)

### Three States

**Empty / typing:**
- Text field with magnifying glass icon
- As user types, dropdown list of `MKLocalSearchCompletion` results appears below the field within the Form section
- Each row shows completion's `title` (bold) and `subtitle` (secondary)

**Result selected:**
- Text field shows selected address with "x" clear button
- Below: compact SwiftUI `Map` view (~80pt) with `Annotation` at resolved coordinate
- Below map: resolved address as text label (e.g. "JFK International Airport, Queens, NY 11430")
- Footer text: "Used to calculate real travel time."

**No results / fallback:**
- Text field remains editable, no dropdown shown
- Without a resolved coordinate: no map preview, TravelService ETA skipped (AI estimate kept, same as today's error fallback)

### Integration with CreateEventViewModel

New properties on `CreateEventViewModel`:

```swift
var destinationLatitude: Double?
var destinationLongitude: Double?
```

`LocationSearchViewModel` lives as `@State` in `DetailsStep`. On "Next" tap:
- `vm.destination` = selected address string
- `vm.destinationLatitude` = selected coordinate latitude
- `vm.destinationLongitude` = selected coordinate longitude

`createEvent()` passes all three to the `Event` initializer.

---

## 4. TravelService Changes

### MapKitClient

Remove `CLGeocoder` dependency. Build `MKMapItem` directly from coordinate:

```swift
let placemark = MKPlacemark(coordinate: coordinate)
let destination = MKMapItem(placemark: placemark)
```

Rest of the `MKDirections` logic unchanged.

### applyTravelETA

Updated signature:

```swift
func applyTravelETA(
    tasks: [TaskDefinition],
    answers: [QuestionAnswer],
    travelService: TravelService,
    coordinate: CLLocationCoordinate2D?
) async -> [TaskDefinition]
```

Guard on `coordinate != nil` instead of trimming a destination string. Pass coordinate directly to `travelService.eta(to:mode:)`.

### Call Site (buildAndAdvance)

```swift
let updatedTasks = await vm.applyTravelETA(
    tasks: aiTasks,
    answers: questionnaireVM.answers,
    travelService: travelService,
    coordinate: locationSearchVM.selectedCoordinate
)
```

---

## 5. Testing

### New: LocationSearchViewModelTests

- Completer delegate populates `results`
- `select()` resolves coordinate and address via `MockLocalSearchClient`
- `select()` clears results and updates `queryFragment`
- Clear resets coordinate/address to nil
- Debounce: rapid keystrokes only fire last value

### Updated: TravelServiceTests

- `MockTravelClient` accepts `CLLocationCoordinate2D` instead of `String`
- Remove geocoding failure test case
- Keep route-not-found test

### Updated: CreateEventViewModelTests

- `applyTravelETA` passes test coordinate (`CLLocationCoordinate2D(latitude: 40.6413, longitude: -73.7781)`)
- Test nil-coordinate guard (returns tasks unmodified)
- Remove string-destination test cases

---

## 6. Files Affected

### New Files
- `GetReady/ViewModels/LocationSearchViewModel.swift`
- `GetReadyTests/LocationSearchViewModelTests.swift`

### Modified Files
- `GetReady/Models/Event.swift` — add `latitude`, `longitude`
- `GetReady/Services/TravelService.swift` — coordinate-based protocol, remove geocoder
- `GetReady/ViewModels/CreateEventViewModel.swift` — `destinationLatitude`/`destinationLongitude`, updated `applyTravelETA` signature
- `GetReady/Views/CreateEventView.swift` — `DetailsStep` autocomplete UI, map preview, wire `LocationSearchViewModel`
- `GetReadyTests/TravelServiceTests.swift` — coordinate-based mocks
- `GetReadyTests/CreateEventViewModelTests.swift` — coordinate-based tests

### Not Changed
- `ActiveEventView` — no map display in active event view
- `HomeView` — no changes
- `LiveActivityManager` — no changes
- `GetReadyWidget` — no changes
