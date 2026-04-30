# GetReady — iOS App

Reverse-scheduling time management app. User picks a template, answers an AI-powered questionnaire, and gets a personalised checkpoint timeline with alarms working backward from their arrival deadline.

## Tech Stack

- **Swift 6 / SwiftUI** — iOS 17+, strict concurrency
- **SwiftData** — persistence (Event, Checkpoint, Template)
- **Swift Testing** — `@Suite`, `@Test`, `#expect` (not XCTest)
- **XCTest UI Testing** — smoke UI automation in `GetReadyUITests`
- **UNUserNotificationCenter** — local alarms
- **AlarmKit** — native alarms for task expiration when supported/authorized
- **DeepSeek API** — `deepseek-chat` model, `response_format: json_object`
- **xcodegen** — auto-discovers `.swift` files; run `xcodegen generate` after adding/removing files
- **MapKit** — `MKDirections` for travel ETA, `MKLocalSearchCompleter` + `MKLocalSearch` for destination autocomplete
- **ActivityKit** — Live Activity + Dynamic Island (current checkpoint countdown display)
- **WidgetKit** — Widget extension target (`GetReadyWidget`) for Live Activity views

## Project Structure

```
GetReady/
├── App/
│   ├── GetReadyApp.swift              — Entry point, SwiftData container, environment injection
│   ├── AppRootView.swift              — Startup gate for UI-test bootstrap before rendering ContentView
│   ├── ContentView.swift              — Onboarding gate, then HomeView
│   ├── AlarmServiceEnvironment.swift  — @Entry key for AlarmService
│   ├── AIServiceEnvironment.swift     — @Entry key for AIService
│   ├── AlarmDiagnosticsEnvironment.swift — @Entry key for AlarmDiagnosticsStore
│   ├── LiveActivityManagerEnvironment.swift — @Entry key for LiveActivityManager
│   ├── TaskExpirationSchedulerEnvironment.swift — @Entry key for TaskExpirationScheduler
│   ├── TaskExpirationSettingsEnvironment.swift — @Entry key for TaskExpirationSettingsStore
│   ├── TravelServiceEnvironment.swift — @Entry key for TravelService
│   ├── UITestLaunchOptions.swift      — Typed parser for UI-test launch arguments
│   └── UITestBootstrap.swift          — Reset/seed bootstrap for deterministic UI tests
├── Config/
│   ├── Secrets.swift                  — GITIGNORED — real DeepSeek API key
│   └── Secrets.swift.example          — Committed placeholder
├── Models/
│   ├── Event.swift                    — SwiftData: id, name, arrivalTime, createdAt, checkpoints
│   ├── Checkpoint.swift               — SwiftData: id, name, startTime, durationMinutes, isCompleted, event?
│   ├── Template.swift                 — SwiftData Template + TaskDefinition value type (Codable, Identifiable)
│   ├── QuestionnaireModels.swift      — QuestionnaireQuestion, QuestionOption, QuestionAnswer
│   └── QuestionKind.swift             — QuestionKind enum (grooming, transport, meal, packing, checkIn, general)
├── Templates/
│   ├── BuiltInTemplates.swift         — Static Entry structs: Going Out, Going to Work, Casual Day Out, Catching a Flight
│   └── QuestionnaireQuestions.swift   — Hardcoded questions per template, dispatched by template.name
├── ViewModels/
│   ├── ActiveEventViewModel.swift     — Sorted checkpoints, toggle completion, live activity updates
│   ├── CheckpointProgress.swift       — Checkpoint timing/progress helpers incl. effective start logic
│   ├── CreateEventViewModel.swift     — Step enum, event fields, destination, applyTravelETA(tasks:answers:travelService:), transportMode(from:)
│   ├── LocationSearchViewModel.swift  — Autocomplete + resolve VM; injects LocalSearchClient + LocationCompleterClient
│   ├── LocationCompleterClient.swift  — LocationSuggestion value type + LocationCompleterClient protocol
│   ├── QuestionnaireViewModel.swift   — Question state, selectedAnswers, allAnswered, answers, buildTasks(aiService:template:)
│   └── TaskExpirationSettingsStore.swift — Persistent task-expiration alert settings
├── Views/
│   ├── ActiveEventView.swift          — Next-up + full checkpoint list
│   ├── CreateEventView.swift          — Multi-step sheet with 4 private sub-views
│   ├── HomeView.swift                 — Event list + empty state + create/settings sheets
│   ├── OnboardingView.swift           — First-launch 4-page onboarding: welcome, notifications, location, get started
│   ├── QuestionnaireStep.swift        — Question cards + OptionChip tap-to-select
│   └── SettingsView.swift             — Task expiration alert settings, native alarm permission, diagnostics
└── Services/
    ├── AIService.swift                — DeepSeek actor, injectable HTTPClient protocol
    ├── AlarmDiagnosticsStore.swift    — Persisted AlarmKit diagnostic log
    ├── AlarmService.swift             — UNUserNotificationCenter wrapper
    ├── LiveActivityManager.swift      — ActivityKit actor, injectable LiveActivityClient protocol
    ├── MapKitCompleterClient.swift    — MKLocalSearchCompleter wrapper (real LocationCompleterClient impl)
    ├── NativeAlarmService.swift       — AlarmKit-backed native alarm service + diagnostics
    ├── ScheduleEngine.swift           — Pure backward-scheduling: schedule(tasks:deadline:) → [ScheduledCheckpoint]
    ├── TaskExpirationScheduler.swift  — Warning/expiration planning, native alarm scheduling, fallback notifications
    └── TravelService.swift            — MapKit ETA actor, injectable TravelClient protocol
Shared/
└── GetReadyAttributes.swift           — ActivityAttributes (compiled into app + widget targets)
GetReadyWidget/
├── GetReadyWidgetBundle.swift         — Widget extension entry point (@main WidgetBundle)
└── GetReadyLiveActivity.swift         — Dynamic Island + Lock Screen Live Activity views
GetReadyUITests/
├── GetReadyUITestCase.swift           — Shared app launcher for seeded smoke tests
└── GetReadySmokeUITests.swift         — Seeded home/settings smoke coverage
```

## Build & Test

```bash
# After adding/removing .swift files
cd /Users/benkaul/Projects/GetReady && xcodegen generate

# Run the full suite (replace simulator id with an available local device)
xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'platform=iOS Simulator,id=<simulator-uuid>'

# Run only the smoke UI tests
xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'platform=iOS Simulator,id=<simulator-uuid>' \
  -only-testing:GetReadyUITests/GetReadySmokeUITests
```

Current verified state:
- `186` Swift tests across `18` suites passing
- `2` smoke UI tests passing

## Key Conventions

**App startup** — `GetReadyApp` renders `AppRootView`, not `ContentView` directly. `AppRootView` is where deterministic UI-test bootstrap happens before the normal onboarding/home flow.

**Environment injection** — Services are injected via `@Entry` custom `EnvironmentValues` keys, not singletons. Access with `@Environment(\.aiService)` etc.

**Task expiration alerts** — exact task expiration is a separate system from the legacy checkpoint-start notifications. `TaskExpirationScheduler` computes warning + expiration alerts from checkpoint end times. Warnings are always notifications. Exact expirations prefer AlarmKit when `useNativeAlarmsWhenSupported && playSound && native alarms are available`, with notification fallback on failure.

**Native alarm diagnostics** — AlarmKit authorization/scheduling/cancel/fallback events are persisted in `AlarmDiagnosticsStore` and surfaced in `SettingsView`. On-device debugging should start there.

**ViewModel pattern** — `@Observable @MainActor final class`. No `@Published`. All VMs live as `@State` in views.

**`AIService` is an `actor`** — must `await` calls from `@MainActor` context. The injectable `HTTPClient: Sendable` protocol (`URLSession` satisfies it) enables test mocking without network.

**`TravelService` is an `actor`** — same pattern as AIService. Injectable `TravelClient: Sendable` protocol; real implementation is `MapKitClient` (private, `@unchecked Sendable`). Coordinate-based routing via `MKDirections` (no geocoding). `MockTravelClient` lives in `TravelServiceTests.swift` and is shared with `CreateEventViewModelTests.swift` (same test target).

**`LocationSearchViewModel`** — `@Observable @MainActor final class` with 300ms debounce. Two injectable protocols: `LocalSearchClient: Sendable` (resolves a suggestion to coordinate + address; real impl `MapKitSearchClient`) and `LocationCompleterClient` (streams autocomplete suggestions; real impl `MapKitCompleterClient` wrapping `MKLocalSearchCompleter` with `.address` + `.pointOfInterest` result types). `LocationSuggestion` is a `Hashable, Sendable, Identifiable` value type replacing `MKLocalSearchCompletion` in the ViewModel's public API. `MockLocalSearchClient` and `MockCompleterClient` live in `LocationSearchViewModelTests.swift`. `MapKitCompleterClient.requestLocationPermission()` guards on `authorizationStatus == .notDetermined` (not a boolean flag) to avoid suppressing repeated calls.

**`MockHTTPClient`** is defined in `AIServiceTests.swift` and used in `QuestionnaireViewModelTests.swift` — both are in the same test target so this works. If more test files need it, extract to a shared test helper file.

**`QuestionKind` enum** — `QuestionnaireQuestion` carries a `kind: QuestionKind` field (`.grooming`, `.transport`, `.meal`, `.packing`, `.checkIn`, `.general`). `transportMode(from:)` matches on `.transport` kind instead of question text. `QuestionAnswer` propagates the kind as `questionKind`.

**xcodegen** — never manually edit `GetReady.xcodeproj`. Add files, then regenerate.

**Unit vs UI tests** — `GetReadyTests` uses Swift Testing. `GetReadyUITests` uses XCTest and should be kept to stable smoke coverage.

**UI smoke harness** — UI smoke tests seed state via launch arguments handled by `UITestLaunchOptions` + `UITestBootstrap`:
- `UITests.BypassOnboarding=1`
- `UITests.ResetData=1`
- `UITests.SeedShortEvent=1`

**No `notificationID` on Checkpoint** — alarms are keyed by `"\(eventId)-\(index)"` where index is the checkpoint's position in the scheduled array.

**`TaskDefinition` has a stable `UUID id`** — important for `ForEach($vm.tasks)` to work correctly without duplicate-key issues.

**`LiveActivityManager` is an `actor`** — same injectable protocol pattern as `AlarmService`/`TravelService`. `LiveActivityClient: Sendable` protocol; real implementation is `SystemLiveActivityClient` (`@unchecked Sendable` — stores `Activity<GetReadyAttributes>?`). `MockLiveActivityClient` lives in `LiveActivityManagerTests.swift` and is shared with `ActiveEventViewModelTests.swift` (same test target).

**`GetReadyAttributes`** lives in `Shared/` and is compiled into both the app target and `GetReadyWidget` target. No shared framework — xcodegen includes `Shared/` in both targets' sources. The widget extension has no target dependency on the main app.

**`ActiveEventViewModel` live activity methods** — `startLiveActivity(manager:)` starts the Live Activity from the first non-completed checkpoint. `toggleAndUpdate(_:manager:)` toggles a checkpoint then either updates the activity (new current/next state) or ends it (when all complete). Both are `@MainActor`.

## Event Creation Flow

```
Template Picker → Details → [Questionnaire*] → Task Review → (create)
```

`*` Questionnaire step only appears when a template is selected. "Start from scratch" skips it.

- **Template Picker** — shows `BuiltInTemplates.all` + "Start from scratch"
- **Details** — event name + arrival time DatePicker + destination autocomplete (`LocationSearchViewModel` with `MKLocalSearchCompleter`, compact map preview + resolved address label)
- **Questionnaire** — loads hardcoded questions for the template, user taps chips, taps "Build My Schedule" → `QuestionnaireViewModel.buildTasks` calls DeepSeek → returns `[TaskDefinition]` → `applyTravelETA` overwrites the Travel task duration with a real MapKit ETA (if destination entered)
- **Task Review** — editable list (stepper per task, delete/reorder), "Create Event" button

## Data Models (actual, as built)

```swift
@Model final class Event {
    var id: UUID
    var name: String
    var arrivalTime: Date       // the hard deadline
    var createdAt: Date
    var location: String?       // destination address, nil if not entered
    var latitude: Double?       // resolved coordinate, nil if no autocomplete selection
    var longitude: Double?
    @Relationship(deleteRule: .cascade) var checkpoints: [Checkpoint]
}

@Model final class Checkpoint {
    var id: UUID
    var name: String
    var startTime: Date
    var durationMinutes: Int
    var isCompleted: Bool
    var event: Event?
}

struct TaskDefinition: Codable, Identifiable {
    var id: UUID
    var name: String
    var defaultDurationMinutes: Int
}
```

**`Event.location`** — optional destination address stored on creation. Set from `CreateEventViewModel.destination` (trimmed, nil if empty).

## AIService

- `actor AIService` with `init(apiKey: String, client: HTTPClient = URLSession.shared)`
- Calls `https://api.deepseek.com/chat/completions` with `model: "deepseek-chat"`, `response_format: json_object`
- Response is double-encoded: outer API envelope → `choices[0].message.content` string → parse as `{"tasks":[{"name":..., "minutes":...}]}`
- Errors: `AIServiceError.badResponse(statusCode:)`, `.emptyChoices`, `.invalidJSON(String)`

## Secrets

`GetReady/Config/Secrets.swift` is gitignored. Copy `Secrets.swift.example` → `Secrets.swift` and fill in your DeepSeek API key:

```swift
enum Secrets {
    static let deepSeekAPIKey = "your-real-key-here"
}
```

## Implementation Status

| Phase | Status |
|-------|--------|
| Phase 1: Foundation (scheduling, alarms, home, create flow, active view) | ✅ Complete |
| Phase 2: AI questionnaire (AIService, QuestionnaireViewModel, QuestionnaireStep) | ✅ Complete |
| Phase 3: TravelService (MapKit ETA for Travel task) | ✅ Complete |
| Phase 4: Polish (animations, haptics, onboarding, tech debt) | ✅ Complete |
| Phase 5: Live Activity + Dynamic Island | ✅ Complete |
| Phase 6: Task expiration alerts + native alarm diagnostics | ✅ Complete in workspace |
| Phase 7: Initial UI smoke automation harness | ✅ Complete in workspace |

## Phase 3 Design Decisions (resolved)

1. **Destination input** — optional text field in the Details step, bound to `vm.destination`
2. **ETA vs AI estimate** — MapKit ETA *replaces* the AI's travel task duration after `buildTasks` returns
3. **Fallback** — on any TravelService failure (permission denied, geocoding failed, no route), original AI estimate is kept and a non-blocking alert is shown (`vm.travelWarning`)
4. **"Catching a Flight"** — "Travel to airport" task uses TravelService via the same `travelTaskNames` set
5. **"Start from scratch"** — TravelService runs for all paths; if user enters a destination and adds a "Travel" task manually, ETA applies at creation time (no ETA during the scratch flow since no questionnaire step runs)

## TravelService

- `actor TravelService` with `init(client: TravelClient = MapKitClient())`
- `TravelClient: Sendable` protocol — `func eta(from origin: CLLocationCoordinate2D, to destination: CLLocationCoordinate2D, mode: MKDirectionsTransportType) async throws -> Int`
- `TravelServiceError`: `.noRouteFound` (`LocalizedError` + `Equatable`)
- `MapKitClient` (private, `@unchecked Sendable`) — coordinate-based routing via `MKDirections`, returns `Int(ceil(seconds / 60))`. No geocoding — coordinates come from `LocationSearchViewModel`.
- Transport mode matching uses `QuestionKind.transport` on `QuestionAnswer` — no longer dependent on question prose strings. Safe to reword questions freely.

## Phase 5 Design Decisions (resolved)

1. **Current checkpoint only** — Live Activity shows only the current checkpoint, not full timeline progress
2. **Dual start triggers** — Auto-starts when first checkpoint time arrives; "Start Early" button for optional early start
3. **Dual end triggers** — Ends when last checkpoint completes OR arrival time passes (whichever first)
4. **7-hour cap** — ActivityKit has an 8-hour hard limit; 7 hours gives a safety margin
5. **`Shared/` compilation** — Single `GetReadyAttributes.swift` compiled into both targets; no shared framework
6. **No widget target dependency** — `GetReadyWidget` target does NOT depend on `GetReady` target; shared code via `Shared/` source path only (framework embedding in extension = App Store rejection)
7. **`staleDate`** — Set to checkpoint end time (`startTime + durationMinutes * 60`) so ActivityKit shows stale UI if app fails to update after a checkpoint finishes
