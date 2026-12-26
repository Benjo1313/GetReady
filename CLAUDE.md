# GetReady — iOS App

Reverse-scheduling time management app. User picks a template, answers a quick questionnaire, and gets a personalised checkpoint timeline with alarms working backward from their arrival deadline.

## Tech Stack

- **Swift 6 / SwiftUI** — iOS 17+, strict concurrency
- **SwiftData** — persistence (Event, Checkpoint, Template, SharedEvent, SharedCheckpoint, Participant)
- **Swift Testing** — `@Suite`, `@Test`, `#expect` (not XCTest)
- **XCTest UI Testing** — smoke UI automation in `GetReadyUITests`
- **UNUserNotificationCenter** — local alarms
- **AlarmKit** — native alarms for task expiration when supported/authorized
- **xcodegen** — auto-discovers `.swift` files; run `xcodegen generate` after adding/removing files
- **MapKit** — `MKDirections` for travel ETA, `MKLocalSearchCompleter` + `MKLocalSearch` for destination autocomplete
- **ActivityKit** — Live Activity + Dynamic Island (current checkpoint countdown display)
- **WidgetKit** — Widget extension target (`GetReadyWidget`) for Live Activity views
- **Supabase Swift SDK** — Postgres + RLS + Auth + Realtime for dormant group plan future work
- **AuthenticationServices** — OAuth browser session support for dormant group plan auth

## Project Structure

```
GetReady/
├── App/
│   ├── GetReadyApp.swift              — Entry point, SwiftData container, environment injection
│   ├── AppRootView.swift              — Startup gate for UI-test bootstrap + group-plan-gated deep-link routing before ContentView
│   ├── ContentView.swift              — Onboarding gate, then HomeView
│   ├── AppFeatureFlags.swift          — Compile-time feature flags; group plans currently disabled
│   ├── AppDeepLink.swift              — Deep link URL parser (invite/<token> universal + custom scheme)
│   ├── AlarmServiceEnvironment.swift  — @Entry key for AlarmService
│   ├── AlarmDiagnosticsEnvironment.swift — @Entry key for AlarmDiagnosticsStore
│   ├── LiveActivityManagerEnvironment.swift — @Entry key for LiveActivityManager
│   ├── TaskExpirationSchedulerEnvironment.swift — @Entry key for TaskExpirationScheduler
│   ├── TaskExpirationSettingsEnvironment.swift — @Entry key for TaskExpirationSettingsStore
│   ├── TravelServiceEnvironment.swift — @Entry key for TravelService
│   ├── GroupPlanAuthServiceEnvironment.swift — @Entry key for GroupPlanAuthService
│   ├── SharedEventCreationServiceEnvironment.swift — @Entry key for SharedEventCreating
│   ├── GroupInviteAcceptanceServiceEnvironment.swift — @Entry key for GroupInviteAccepting
│   ├── SharedEventSyncServiceEnvironment.swift — @Entry key for SharedEventSyncing
│   ├── SharedEventRealtimeClientEnvironment.swift — @Entry key for SupabaseRealtimeClient
│   ├── ParticipantStatusSyncServiceEnvironment.swift — @Entry key for ParticipantStatusSyncing
│   ├── GroupPlanPushRegistrationServiceEnvironment.swift — @Entry key for GroupPlanPushRegistering
│   ├── GroupPlanPushBridge.swift      — UIApplicationDelegate bridge for APNs token registration
│   ├── UITestBootstrap.swift          — Reset/seed bootstrap for deterministic UI tests
│   ├── UITestSharedEventCreator.swift — UI-test mock: seeded shared-event creation without live Supabase
│   ├── UITestGroupInviteServices.swift — UI-test mocks: invite preview + acceptance + sync
│   └── UITestLaunchOptions.swift      — Typed parser for UI-test launch arguments
├── Config/
│   ├── Secrets.swift                  — GITIGNORED — local Supabase values for dormant group plan work
│   └── Secrets.swift.example          — Committed placeholder
├── Models/
│   ├── Event.swift                    — SwiftData: id, name, arrivalTime, bufferMinutes, createdAt, sharedEventID?, checkpoints
│   ├── Checkpoint.swift               — SwiftData: id, name, startTime, durationMinutes, isCompleted, event?
│   ├── SharedEvent.swift              — SwiftData mirror of Supabase shared_events + children
│   ├── Template.swift                 — SwiftData personal Template + buffer/default destination + TaskDefinition value type
│   ├── QuestionnaireModels.swift      — QuestionnaireQuestion, QuestionOption, QuestionAnswer
│   └── QuestionKind.swift             — QuestionKind enum (grooming, transport, meal, packing, checkIn, general)
├── Templates/
│   ├── BuiltInTemplates.swift         — Static Entry structs: Going Out, Going to Work, Casual Day Out, Catching a Flight
│   └── QuestionnaireQuestions.swift   — Hardcoded questions per template, dispatched by template.name
├── ViewModels/
│   ├── ActiveEventViewModel.swift     — Sorted checkpoints, toggle completion, live activity updates
│   ├── CheckpointProgress.swift       — Checkpoint timing/progress helpers incl. effective start logic
│   ├── CreateEventViewModel.swift     — Step enum, event fields, buffer scheduling, custom-template selection
│   ├── CreateSharedEventViewModel.swift — Manual checkpoint editor, share-link exposure, duplicate-submit guard
│   ├── InviteAcceptViewModel.swift    — Invite preview loading, display-name validation, acceptance, error state
│   ├── LocationSearchViewModel.swift  — Autocomplete + resolve VM; injects LocalSearchClient + LocationCompleterClient
│   ├── LocationCompleterClient.swift  — LocationSuggestion value type + LocationCompleterClient protocol
│   ├── QuestionnaireViewModel.swift   — Question state, selectedAnswers, allAnswered, answers, buildTasks(template:)
│   ├── QuestionnaireRules.swift       — Pure deterministic rule engine that adjusts template tasks from answers
│   ├── PersonalTemplateViewModels.swift — Create/save reusable personal templates from scratch or events
│   └── TaskExpirationSettingsStore.swift — Persistent task-expiration alert settings
├── Views/
│   ├── ActiveEventView.swift          — Next-up + full checkpoint list
│   ├── CreateEventView.swift          — Multi-step sheet; SharedPrepConfiguration support is dormant while group plans are disabled
│   ├── CreateSharedEventView.swift    — Dormant host-only manual checkpoint editor + share link sheet
│   ├── HomeView.swift                 — Personal event list + quick-start custom templates; group-plan rows/actions are gated off
│   ├── InviteAcceptView.swift         — Dormant deep-link entry: preview → display name → join
│   ├── OnboardingView.swift           — First-launch 4-page onboarding: welcome, notifications, location, get started
│   ├── QuestionnaireStep.swift        — Question cards + OptionChip tap-to-select
│   ├── SettingsView.swift             — Task expiration alert settings, native alarm permission, diagnostics
│   ├── TemplateEditorView.swift       — Custom template editor + save-event-as-template sheet
│   └── SharedEventDetailHostView.swift — Shared-event detail (typealias → SharedEventDetailView)
└── Services/
    ├── AlarmDiagnosticsStore.swift    — Persisted AlarmKit diagnostic log
    ├── AlarmService.swift             — UNUserNotificationCenter wrapper
    ├── GroupInviteAcceptanceService.swift — Invite preview + accept orchestration via RPCs; anonymous-auth guest path
    ├── GroupPlanAuthService.swift     — Dormant auth state actor: Apple/Google host auth + anonymous guest + sign-out
    ├── GroupPlanPushRegistrationService.swift — APNs token registration + upsert into push_tokens
    ├── GroupPlanSupabaseContracts.swift — All group-plan protocols + domain types (SupabaseAuthClient, SupabaseDatabaseClient, SupabaseRealtimeClient, etc.)
    ├── LiveActivityManager.swift      — ActivityKit actor, injectable LiveActivityClient protocol
    ├── LiveSupabaseGroupPlanClients.swift — Supabase SDK wrappers implementing group-plan protocols
    ├── MapKitCompleterClient.swift    — MKLocalSearchCompleter wrapper (real LocationCompleterClient impl)
    ├── NativeAlarmService.swift       — AlarmKit-backed native alarm service + diagnostics
    ├── ParticipantStatusSyncService.swift — Derives on_track/behind/arrived from linked prep schedule; publishes to Supabase
    ├── ScheduleEngine.swift           — Pure backward-scheduling: schedule(tasks:deadline:) → [ScheduledCheckpoint]
    ├── SharedEventCreationService.swift — Host-only: validate, create shared_events + checkpoints + host participant + invite token
    ├── SharedEventLocalStore.swift    — Upserts Supabase snapshots into SwiftData mirror; no duplicate rows
    ├── SharedEventSyncService.swift   — Pulls SharedEventSnapshot from Supabase and replaces local mirror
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
- 2026-06-20 app build passing on iPhone 17 simulator
- 2026-06-20 `5` smoke UI tests passing

## Android App

`android/` is a native Kotlin / Jetpack Compose port of the personal planner (`com.benkaul.getready`, Android 8+). It shares no code with the iOS app, so change templates, questionnaire rules, scheduling and recovery logic in both places. Group plans are not ported (the iOS feature flag is off).

- `logic/` pure scheduling, recovery and questionnaire rules; `alerts/` exact alarms, notifications and the full-screen alarm; `travel/` network lookups; `data/` JSON store and settings; `ui/` Compose screens
- Travel uses free services that need no key: Photon (search), OSRM (driving and walking, **no live traffic**), Transitous (transit), OpenStreetMap tiles
- The Live Activity equivalent is an ongoing countdown notification, updated by the alarm receiver even when the app is closed
- Release builds are signed with this Mac's debug key; an APK built on another machine won't install over it

```bash
cd android && ./gradlew testDebugUnitTest assembleRelease
```

## Key Conventions

**App startup** — `GetReadyApp` renders `AppRootView`, not `ContentView` directly. `AppRootView` is where deterministic UI-test bootstrap happens before the normal onboarding/home flow.

**Feature flags** — `AppFeatureFlags.groupPlansEnabled` is currently `false`. Group plan code remains compiled and preserved for future work, but the visible app is personal-only: Home does not show shared events, `+` opens personal event creation directly, invite URLs are ignored, and group sync/realtime/push work is guarded off.

**Environment injection** — Services are injected via `@Entry` custom `EnvironmentValues` keys, not singletons. Access with `@Environment(\.alarmService)` etc.

**Task expiration alerts** — exact task expiration is a separate system from the legacy checkpoint-start notifications. `TaskExpirationScheduler` computes warning + expiration alerts from checkpoint end times. Warnings are always notifications. Exact expirations prefer AlarmKit when `useNativeAlarmsWhenSupported && playSound && native alarms are available`, with notification fallback on failure.

**Native alarm diagnostics** — AlarmKit authorization/scheduling/cancel/fallback events are persisted in `AlarmDiagnosticsStore` and surfaced in `SettingsView`. On-device debugging should start there.

**ViewModel pattern** — `@Observable @MainActor final class`. No `@Published`. All VMs live as `@State` in views.

**`QuestionnaireRules`** — pure synchronous enum with one entry point `adjustedTasks(template:answers:)`. Per-template `switch` on `(questionText, optionLabel)`. Default durations live in a private `Durations` enum at the top for easy tuning. Replaces the prior DeepSeek call; no network, no key, no failure modes.

**`TravelService` is an `actor`** — Injectable `TravelClient: Sendable` protocol; real implementation is `MapKitClient` (private, `@unchecked Sendable`). Coordinate-based routing via `MKDirections` (no geocoding). `MockTravelClient` lives in `TravelServiceTests.swift` and is shared with `CreateEventViewModelTests.swift` (same test target).

**`LocationSearchViewModel`** — `@Observable @MainActor final class` with 300ms debounce. Two injectable protocols: `LocalSearchClient: Sendable` (resolves a suggestion to coordinate + address; real impl `MapKitSearchClient`) and `LocationCompleterClient` (streams autocomplete suggestions; real impl `MapKitCompleterClient` wrapping `MKLocalSearchCompleter` with `.address` + `.pointOfInterest` result types). `LocationSuggestion` is a `Hashable, Sendable, Identifiable` value type replacing `MKLocalSearchCompletion` in the ViewModel's public API. `MockLocalSearchClient` and `MockCompleterClient` live in `LocationSearchViewModelTests.swift`. `MapKitCompleterClient.requestLocationPermission()` guards on `authorizationStatus == .notDetermined` (not a boolean flag) to avoid suppressing repeated calls.

**`QuestionKind` enum** — `QuestionnaireQuestion` carries a `kind: QuestionKind` field (`.grooming`, `.transport`, `.meal`, `.packing`, `.checkIn`, `.general`). `transportMode(from:)` matches on `.transport` kind instead of question text. `QuestionAnswer` propagates the kind as `questionKind`.

**xcodegen** — never manually edit `GetReady.xcodeproj`. Add files, then regenerate.

**Unit vs UI tests** — `GetReadyTests` uses Swift Testing. `GetReadyUITests` uses XCTest and should be kept to stable smoke coverage.

**UI smoke harness** — UI smoke tests seed state via launch arguments handled by `UITestLaunchOptions` + `UITestBootstrap`:
- `UITests.BypassOnboarding=1`
- `UITests.ResetData=1`
- `UITests.SeedShortEvent=1`
- `UITests.MockSharedEventCreation=1` — retained for dormant group-plan smoke paths; not active while `groupPlansEnabled == false`
- `UITests.MockInviteAcceptance=1` — retained for dormant invite smoke paths; invite UI is suppressed while `groupPlansEnabled == false`
- `UITests.InviteURL=<url>` — simulates a deep-linked invite URL only when group plans are re-enabled

**Group plan auth** — Dormant while `AppFeatureFlags.groupPlansEnabled == false`. The preserved future code supports three identity tiers: (1) solo flow uses no auth; (2) hosts use Supabase OAuth through `GroupPlanAuthService` (Google OAuth is currently wired in `CreateSharedEventView`; Apple code remains in the service/protocol); (3) invitees use Supabase anonymous auth with a display name. Auth state lives in `GroupPlanAuthService` actor; session is persisted by the Supabase SDK (Keychain), never `UserDefaults`.

**Supabase client injection** — All Supabase communication goes through narrow `Sendable` protocols in `GroupPlanSupabaseContracts.swift` (`SupabaseAuthClient`, `SupabaseDatabaseClient`, `SupabaseRealtimeClient`, `SupabasePushNotificationClient`). Real implementations live in `LiveSupabaseGroupPlanClients.swift`. Unavailable stubs (`Unavailable*`) are injected in UI tests or when `Secrets.swift` is missing/invalid — never crash on missing config.

**SharedEvent local mirror** — Supabase is the source of truth. The local SwiftData mirror (`SharedEvent`, `SharedCheckpoint`, `Participant`) is populated by `SharedEventSyncService`. `SharedEventLocalStore` handles upserts without creating duplicates; it replaces children (checkpoints, participants) on each sync.

**Participant status derivation** — Dormant while group plans are disabled. `ParticipantStatusSyncService` computes the invitee's `on_track`/`behind`/`arrived` status and optional ETA from the linked personal prep `Event` (keyed via `sharedEventID`). ETA is rounded to the minute to prevent second-by-second Supabase writes. When re-enabled, status is published on appearance, foreground, periodic refresh, and checkpoint toggles.

**Invite token security** — Raw invite tokens are returned exactly once (at creation time) and never stored in the app or readable Supabase rows. The backend stores only a hash. Invite acceptance goes through the `accept_group_invite` RPC which validates atomically. Clients never query `shared_event_invites` directly.

**Realtime subscriptions** — Dormant while group plans are disabled. When re-enabled, `HomeView` subscribes to `SupabaseRealtimeClient` channels for each locally mirrored `SharedEvent`. On any Postgres-change event, it triggers a full mirror refresh via `SharedEventSyncService`. Channels are managed per shared event ID and unsubscribed on disappear.

**`Event.sharedEventID`** — Optional UUID FK linking a personal prep `Event` to a parent `SharedEvent`. While group plans are disabled, linked prep events are hidden from the personal-only top-level home list. When group plans are re-enabled, linked prep events should appear nested inside `SharedEventDetailView`.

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

- **Template Picker** — shows saved personal templates, `BuiltInTemplates.all`, "Start from scratch", and "Create Custom Template"
- **Details** — event name + arrival time DatePicker + buffer stepper + destination autocomplete (`LocationSearchViewModel` with `MKLocalSearchCompleter`, compact map preview + resolved address label)
- **Questionnaire** — loads hardcoded questions for the template, user taps chips, taps "Build My Schedule" → `QuestionnaireViewModel.buildTasks` runs `QuestionnaireRules.adjustedTasks` synchronously → returns `[TaskDefinition]` → `applyTravelETA` overwrites the Travel task duration with a real MapKit ETA (if destination entered)
- **Task Review** — editable list (stepper per task, delete/reorder), "Create Event" button

**Personal templates** — User-created `Template` rows store reusable task lists, default buffer minutes, and optional default destination copied from saved events. `HomeView` shows templates as Quick Start rows. `ActiveEventView` can save an existing event's chronological checkpoints back as a reusable template.

**Buffers** — `CreateEventViewModel.bufferMinutes` defaults to 10 for new personal events. Scheduling uses `arrivalTime - bufferMinutes` as the deadline, while `Event.arrivalTime` remains the real arrival deadline.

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
    var sharedEventID: UUID?    // non-nil = personal prep anchored to a SharedEvent
    var bufferMinutes: Int      // schedule finishes this many minutes before arrivalTime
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

@Model final class Template {
    var id: UUID
    var name: String
    var taskDefinitions: [TaskDefinition]
    var bufferMinutes: Int
    var defaultLocation: String?
    var defaultLatitude: Double?
    var defaultLongitude: Double?
    var createdAt: Date
}

// Group plan — local mirrors of Supabase rows

@Model final class SharedEvent {
    var id: UUID
    var name: String
    var arrivalTime: Date
    var hostUserID: String
    var hostDisplayName: String
    var location: String?
    var latitude: Double?
    var longitude: Double?
    var timelineRevision: Int
    var createdAt: Date
    var updatedAt: Date
    @Relationship(deleteRule: .cascade) var checkpoints: [SharedCheckpoint]
    @Relationship(deleteRule: .cascade) var participants: [Participant]
}

@Model final class SharedCheckpoint {
    var id: UUID
    var name: String
    var startTime: Date
    var position: Int
    var sharedEvent: SharedEvent?
}

@Model final class Participant {
    var id: UUID
    var sharedEventID: UUID
    var userID: String
    var displayName: String
    var role: String            // GroupPlanRole.rawValue ("host" | "invitee")
    var sharingTier: String     // GroupPlanSharingTier.rawValue ("status" | "eta" | "full")
    var status: String          // GroupPlanParticipantStatus.rawValue
    var etaArrivalTime: Date?   // nil unless sharingTier == "eta"
    var etaUpdatedAt: Date?
    var lastSeenTimelineRevision: Int?
    var lastSeenAt: Date?
    var joinedAt: Date
}

struct TaskDefinition: Codable, Identifiable {
    var id: UUID
    var name: String
    var defaultDurationMinutes: Int
}
```

**`Event.location`** — optional destination address stored on creation. Set from `CreateEventViewModel.destination` (trimmed, nil if empty).

**`Event.bufferMinutes`** — personal scheduling cushion. Checkpoints are scheduled backward from `arrivalTime - bufferMinutes`, but arrival display and Live Activity deadline remain `arrivalTime`.

**Group plan enums** (all in `GroupPlanSupabaseContracts.swift`): `GroupPlanRole` (`.host`/`.invitee`), `GroupPlanSharingTier` (`.status`/`.eta`/`.full`), `GroupPlanParticipantStatus` (`.notStarted`/`.onTrack`/`.behind`/`.arrived`). Raw values match Supabase column check constraints.

## Secrets

`GetReady/Config/Secrets.swift` is gitignored. Copy `Secrets.swift.example` → `Secrets.swift` and fill in the Supabase config only when working on dormant group-plan features:

```swift
enum Secrets {
    static let supabaseURL = "https://<project>.supabase.co"
    static let supabasePublishableKey = "eyJ..."
}
```

Missing or invalid Supabase secrets cause `GetReadyApp` to fall back to `Unavailable*` stub services. The app remains usable because group plans are currently gated off.

## Implementation Status

| Phase | Status |
|-------|--------|
| Phase 1: Foundation (scheduling, alarms, home, create flow, active view) | ✅ Complete |
| Phase 2: Questionnaire (deterministic `QuestionnaireRules`, `QuestionnaireViewModel`, `QuestionnaireStep`) | ✅ Complete |
| Phase 3: TravelService (MapKit ETA for Travel task) | ✅ Complete |
| Phase 4: Polish (animations, haptics, onboarding, tech debt) | ✅ Complete |
| Phase 5: Live Activity + Dynamic Island | ✅ Complete |
| Phase 6: Task expiration alerts + native alarm diagnostics | ✅ Complete |
| Phase 7: Initial UI smoke automation harness | ✅ Complete |
| Phase 8A: Supabase foundation (schema, RLS, RPCs, Swift SDK wiring) | Preserved but UI-gated off |
| Phase 8B: Auth + identity layer (Google/Apple host auth, anonymous guest) | Preserved but UI-gated off |
| Phase 8C: Host shared-event creation (editor, share link, local mirror, sync) | Preserved but UI-gated off |
| Phase 8D: Invite deep-link + acceptance flow | Preserved but UI-gated off |
| Phase 8E: Invitee shared event view + optional personal prep | Preserved but UI-gated off |
| Phase 8F: Status/ETA sync, realtime subscriptions, APNs registration | Preserved but runtime-gated off |
| Phase 8G: Polish + 2-device E2E verification | Deferred |

## Group Plan Architecture

Current status: group-plan code and docs are preserved for future work, but the feature is off in the main app via `AppFeatureFlags.groupPlansEnabled = false`. The current user-facing app is personal-only.

**Backend:** Supabase (Postgres + RLS + Auth + Realtime). Cross-platform priority ruled out CloudKit; relational visibility rules ruled out Firestore. See `plans/2026-04-30-group-plan-feature.md` for full decision log.

**Supabase tables:** `shared_events`, `shared_event_invites` (hashed tokens only), `shared_checkpoints`, `participants`, `push_tokens`, `notifications`. Migrations live in `supabase/migrations/`. SQL/pgTAP RLS tests in `supabase/tests/`.

**Sync strategy:**
- Solo `Event`/`Checkpoint` — device-local SwiftData only, never synced
- `SharedEvent`/`SharedCheckpoint`/`Participant` — Supabase canonical, SwiftData mirror for offline reads
- Local alarms — device-local, fire correctly offline; only group-awareness (partner status) needs connectivity

**Auth tiers:**
| Tier | When | Method |
|------|------|--------|
| No auth | Solo flow | Supabase not involved |
| Google OAuth / Sign in with Apple | Hosting a shared event | Supabase OAuth / `signInWithIdToken(provider: .apple, ...)` |
| Supabase anonymous | Invitee guest mode | `signInAnonymously(data: ["display_name": ...])` |

Anonymous users use the `authenticated` Postgres role. RLS checks `(auth.jwt()->>'is_anonymous')::boolean` where host-only behavior matters.

**HomeView layout:** Current app mode is personal-only: Quick Start templates appear above personal events, the `+` button opens `CreateEventView` directly, shared rows are hidden, invite URLs are ignored, and group sync/realtime/push work returns early. When group plans are re-enabled, the preserved layout includes shared rows sorted by arrival time with type badges and linked personal prep nested inside `SharedEventDetailView`.

**Deferred (post-POC):** Full-timeline sharing tier, host edit propagation, N-person/wedding scale, anonymous→Apple upgrade UX, carpool grouping.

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
