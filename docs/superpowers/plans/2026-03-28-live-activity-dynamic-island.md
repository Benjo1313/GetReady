# Phase 5: Live Activity + Dynamic Island — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a Live Activity and Dynamic Island display that shows the current checkpoint with a countdown timer, progress bar, and peek at the next task — updating in real time as the user progresses through their GetReady schedule.

**Architecture:** A shared `GetReadyAttributes` struct defines the activity's static and dynamic data, compiled into both the main app and a new widget extension target. A `LiveActivityManager` actor (following the existing AlarmService pattern) manages the ActivityKit lifecycle. `ActiveEventViewModel` calls the manager explicitly on checkpoint toggle, and `ActiveEventView` gains a "Start Early" button.

**Tech Stack:** ActivityKit, WidgetKit, SwiftUI (widget views), xcodegen (new target), Swift Testing

---

## File Map

| Action | Path | Responsibility |
|--------|------|----------------|
| Create | `Shared/GetReadyAttributes.swift` | `ActivityAttributes` struct — compiled into both app and widget targets |
| Create | `GetReadyWidget/GetReadyWidgetBundle.swift` | Widget extension entry point (`@main WidgetBundle`) |
| Create | `GetReadyWidget/GetReadyLiveActivity.swift` | Live Activity widget views (compact, expanded, lock screen) |
| Create | `GetReady/Services/LiveActivityManager.swift` | `LiveActivityClient` protocol + `LiveActivityManager` actor |
| Create | `GetReady/App/LiveActivityManagerEnvironment.swift` | `@Entry` environment key |
| Modify | `GetReady/ViewModels/ActiveEventViewModel.swift` | Add `liveActivityManager` property, call `start`/`update`/`end` |
| Modify | `GetReady/Views/ActiveEventView.swift` | Add "Start Early" button, inject environment, wire lifecycle |
| Modify | `GetReady/App/GetReadyApp.swift` | Instantiate + inject `LiveActivityManager` |
| Modify | `project.yml` | Add widget extension target, add `Shared/` to both targets' sources |
| Create | `GetReadyTests/LiveActivityManagerTests.swift` | Unit tests for LiveActivityManager |
| Modify | `GetReadyTests/ActiveEventViewModelTests.swift` | Tests for live activity integration in toggle/start/end |
| Modify | `CLAUDE.md` | Phase 5 status, new files, conventions |

---

## Parallelization Map

```
Task 1 (GetReadyAttributes + project.yml)
    ├── Task 2 (LiveActivityManager + tests)  ←  can parallel with Task 3
    │       ├── Task 4 (Environment + GetReadyApp wiring)
    │       └── Task 5 (ActiveEventViewModel integration + tests)
    │               └── Task 6 (ActiveEventView "Start Early" + UI)
    └── Task 3 (Widget extension views)  ←  can parallel with Task 2
                        │
Task 7 (Documentation)  ←  after all above
```

**Parallel windows:**
- After Task 1: dispatch Task 2 and Task 3 simultaneously (independent: service logic vs widget views)
- After Task 2: dispatch Task 4 and Task 5 simultaneously (independent: environment wiring vs ViewModel logic)

---

## Task 1: Shared Attributes + xcodegen Setup

**Files:**
- Create: `Shared/GetReadyAttributes.swift`
- Modify: `project.yml`

This task creates the shared data type and configures xcodegen so both the app and widget extension can compile it. Must be done first — everything else depends on this.

- [ ] **Step 1: Create `Shared/GetReadyAttributes.swift`**

```swift
import ActivityKit
import Foundation

struct GetReadyAttributes: ActivityAttributes {
    /// Static data — set once when the activity starts.
    let eventName: String
    let arrivalTime: Date

    /// Dynamic data — updated as checkpoints progress.
    struct ContentState: Codable, Hashable {
        let currentCheckpointName: String
        let currentCheckpointStart: Date
        let currentCheckpointDurationMinutes: Int
        let nextCheckpointName: String?
    }
}
```

- [ ] **Step 2: Create `GetReadyWidget/GetReadyWidgetBundle.swift`** (empty shell — views come in Task 3)

```swift
import SwiftUI
import WidgetKit

@main
struct GetReadyWidgetBundle: WidgetBundle {
    var body: some Widget {
        GetReadyLiveActivity()
    }
}
```

- [ ] **Step 3: Create `GetReadyWidget/GetReadyLiveActivity.swift`** (minimal stub so xcodegen compiles)

```swift
import ActivityKit
import SwiftUI
import WidgetKit

struct GetReadyLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: GetReadyAttributes.self) { context in
            Text(context.state.currentCheckpointName)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(context.state.currentCheckpointName)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("--:--")
                }
            } compactLeading: {
                Text(context.state.currentCheckpointName)
            } compactTrailing: {
                Text("--:--")
            } minimal: {
                Image(systemName: "clock")
            }
        }
    }
}
```

- [ ] **Step 4: Update `project.yml` with widget target and shared sources**

Replace the entire file with:

```yaml
name: GetReady
options:
  bundleIdPrefix: com.benkaul
  deploymentTarget:
    iOS: "17.0"
  createIntermediateGroups: true
  generateEmptyDirectories: false

settings:
  base:
    SWIFT_VERSION: "6.0"
    IPHONEOS_DEPLOYMENT_TARGET: "17.0"
    ENABLE_STRICT_CONCURRENCY_CHECKING: complete

targets:
  GetReady:
    type: application
    platform: iOS
    sources:
      - path: GetReady
      - path: Shared
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.benkaul.GetReady
        GENERATE_INFOPLIST_FILE: YES
        CURRENT_PROJECT_VERSION: 1
        MARKETING_VERSION: 1.0
        INFOPLIST_KEY_UIApplicationSceneManifest_Generation: YES
        INFOPLIST_KEY_UILaunchScreen_Generation: YES
        INFOPLIST_KEY_NSSupportsLiveActivities: YES
    dependencies:
      - sdk: SwiftData.framework
      - sdk: UserNotifications.framework

  GetReadyWidget:
    type: app-extension
    platform: iOS
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.benkaul.GetReady.GetReadyWidget
        GENERATE_INFOPLIST_FILE: YES
        CURRENT_PROJECT_VERSION: 1
        MARKETING_VERSION: 1.0
        INFOPLIST_KEY_NSExtension_NSExtensionPointIdentifier: com.apple.widgetkit-extension
    sources:
      - path: GetReadyWidget
      - path: Shared
    dependencies:
      - target: GetReady

  GetReadyTests:
    type: bundle.unit-test
    platform: iOS
    sources:
      - path: GetReadyTests
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.benkaul.GetReadyTests
        GENERATE_INFOPLIST_FILE: YES
        TEST_HOST: $(BUILT_PRODUCTS_DIR)/GetReady.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/GetReady
        BUNDLE_LOADER: $(TEST_HOST)
    dependencies:
      - target: GetReady
```

Key changes:
- `GetReady` target gains `- path: Shared` in `sources` and `INFOPLIST_KEY_NSSupportsLiveActivities: YES`
- New `GetReadyWidget` target includes `Shared` sources and depends on `GetReady`

- [ ] **Step 5: Regenerate Xcode project and verify it compiles**

Run:
```bash
cd /Users/benkaul/Projects/GetReady && xcodegen generate
```

Then build:
```bash
xcodebuild build \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | tail -5
```

Expected: BUILD SUCCEEDED

- [ ] **Step 6: Run existing tests to confirm nothing broke**

```bash
xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(✔|✗|passed|failed)"
```

Expected: 83 tests passed, 0 failed

- [ ] **Step 7: Commit**

```bash
git add Shared/GetReadyAttributes.swift GetReadyWidget/GetReadyWidgetBundle.swift GetReadyWidget/GetReadyLiveActivity.swift project.yml
git commit -m "feat: add GetReadyAttributes and widget extension target scaffold"
```

---

## Task 2: LiveActivityManager Service + Tests

**Files:**
- Create: `GetReady/Services/LiveActivityManager.swift`
- Create: `GetReadyTests/LiveActivityManagerTests.swift`

**Can run in parallel with Task 3.** This task builds the service that manages ActivityKit lifecycle. Follows the same actor + injectable protocol pattern as `AlarmService`/`TravelService`.

- [ ] **Step 1: Write failing tests for LiveActivityManager**

Create `GetReadyTests/LiveActivityManagerTests.swift`:

```swift
import Testing
import Foundation
@testable import GetReady

// MARK: - Mock

final class MockLiveActivityClient: LiveActivityClient, @unchecked Sendable {
    private(set) var startCalls: [(eventName: String, arrivalTime: Date, state: GetReadyAttributes.ContentState)] = []
    private(set) var updateCalls: [GetReadyAttributes.ContentState] = []
    private(set) var endCalls: Int = 0
    private(set) var isRunning = false

    func start(attributes: GetReadyAttributes, state: GetReadyAttributes.ContentState) async throws {
        startCalls.append((attributes.eventName, attributes.arrivalTime, state))
        isRunning = true
    }

    func update(state: GetReadyAttributes.ContentState) async {
        updateCalls.append(state)
    }

    func end() async {
        endCalls += 1
        isRunning = false
    }
}

// MARK: - Tests

@Suite("LiveActivityManager")
struct LiveActivityManagerTests {

    private func makeState(
        name: String = "Get Dressed",
        start: Date = Date(),
        duration: Int = 15,
        next: String? = "Do Hair"
    ) -> GetReadyAttributes.ContentState {
        GetReadyAttributes.ContentState(
            currentCheckpointName: name,
            currentCheckpointStart: start,
            currentCheckpointDurationMinutes: duration,
            nextCheckpointName: next
        )
    }

    @Test("start creates a live activity with correct attributes")
    func startCreatesActivity() async throws {
        let mock = MockLiveActivityClient()
        let manager = LiveActivityManager(client: mock)
        let arrivalTime = Date().addingTimeInterval(3600)
        let state = makeState()

        try await manager.start(eventName: "Dinner", arrivalTime: arrivalTime, initialState: state)

        #expect(mock.startCalls.count == 1)
        #expect(mock.startCalls[0].eventName == "Dinner")
        #expect(mock.startCalls[0].arrivalTime == arrivalTime)
    }

    @Test("update forwards content state to client")
    func updateForwardsState() async throws {
        let mock = MockLiveActivityClient()
        let manager = LiveActivityManager(client: mock)
        let state = makeState(name: "Do Hair", next: "Makeup")

        try await manager.start(eventName: "Dinner", arrivalTime: Date(), initialState: makeState())
        await manager.update(state: state)

        #expect(mock.updateCalls.count == 1)
        #expect(mock.updateCalls[0].currentCheckpointName == "Do Hair")
        #expect(mock.updateCalls[0].nextCheckpointName == "Makeup")
    }

    @Test("end tears down the activity")
    func endTearsDown() async throws {
        let mock = MockLiveActivityClient()
        let manager = LiveActivityManager(client: mock)

        try await manager.start(eventName: "Dinner", arrivalTime: Date(), initialState: makeState())
        await manager.end()

        #expect(mock.endCalls == 1)
    }

    @Test("update without start is a no-op")
    func updateWithoutStartIsNoOp() async {
        let mock = MockLiveActivityClient()
        let manager = LiveActivityManager(client: mock)

        await manager.update(state: makeState())

        #expect(mock.updateCalls.isEmpty)
    }

    @Test("end without start is a no-op")
    func endWithoutStartIsNoOp() async {
        let mock = MockLiveActivityClient()
        let manager = LiveActivityManager(client: mock)

        await manager.end()

        #expect(mock.endCalls == 0)
    }

    @Test("isActive is true after start and false after end")
    func isActiveTracksLifecycle() async throws {
        let mock = MockLiveActivityClient()
        let manager = LiveActivityManager(client: mock)

        #expect(await manager.isActive == false)

        try await manager.start(eventName: "Dinner", arrivalTime: Date(), initialState: makeState())
        #expect(await manager.isActive == true)

        await manager.end()
        #expect(await manager.isActive == false)
    }

    @Test("start refuses if arrival time is more than 7 hours away")
    func startRefusesIfTooFarOut() async throws {
        let mock = MockLiveActivityClient()
        let manager = LiveActivityManager(client: mock)
        let farAway = Date().addingTimeInterval(8 * 3600) // 8 hours out

        do {
            try await manager.start(eventName: "Dinner", arrivalTime: farAway, initialState: makeState())
            Issue.record("Expected LiveActivityError.tooEarlyToStart")
        } catch let error as LiveActivityError {
            #expect(error == .tooEarlyToStart)
        }

        #expect(mock.startCalls.isEmpty)
    }

    @Test("start succeeds if arrival time is exactly 7 hours away")
    func startSucceedsAtSevenHours() async throws {
        let mock = MockLiveActivityClient()
        let manager = LiveActivityManager(client: mock)
        let sevenHours = Date().addingTimeInterval(7 * 3600)

        try await manager.start(eventName: "Dinner", arrivalTime: sevenHours, initialState: makeState())

        #expect(mock.startCalls.count == 1)
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(✔|✗|passed|failed|error:)"
```

Expected: compilation errors — `LiveActivityClient`, `LiveActivityManager`, `LiveActivityError` not defined.

- [ ] **Step 3: Implement `LiveActivityManager`**

Create `GetReady/Services/LiveActivityManager.swift`:

```swift
import ActivityKit
import Foundation

// MARK: - Protocol (enables test injection)

protocol LiveActivityClient: Sendable {
    func start(attributes: GetReadyAttributes, state: GetReadyAttributes.ContentState) async throws
    func update(state: GetReadyAttributes.ContentState) async
    func end() async
}

// MARK: - Errors

enum LiveActivityError: Error, LocalizedError, Equatable {
    case tooEarlyToStart

    var errorDescription: String? {
        switch self {
        case .tooEarlyToStart: "Live Activity can't start more than 7 hours before arrival."
        }
    }
}

// MARK: - Service

actor LiveActivityManager {
    private let client: any LiveActivityClient
    private(set) var isActive = false

    /// Maximum seconds before arrival that a Live Activity may start (7 hours).
    static let maxLeadTimeSeconds: TimeInterval = 7 * 3600

    init(client: any LiveActivityClient = SystemLiveActivityClient()) {
        self.client = client
    }

    func start(eventName: String, arrivalTime: Date, initialState: GetReadyAttributes.ContentState) async throws {
        let leadTime = arrivalTime.timeIntervalSinceNow
        if leadTime > Self.maxLeadTimeSeconds {
            throw LiveActivityError.tooEarlyToStart
        }

        let attributes = GetReadyAttributes(eventName: eventName, arrivalTime: arrivalTime)
        try await client.start(attributes: attributes, state: initialState)
        isActive = true
    }

    func update(state: GetReadyAttributes.ContentState) async {
        guard isActive else { return }
        await client.update(state: state)
    }

    func end() async {
        guard isActive else { return }
        await client.end()
        isActive = false
    }
}

// MARK: - Real ActivityKit implementation

final class SystemLiveActivityClient: LiveActivityClient {
    private var currentActivity: Activity<GetReadyAttributes>?

    func start(attributes: GetReadyAttributes, state: GetReadyAttributes.ContentState) async throws {
        let content = ActivityContent(state: state, staleDate: nil)
        let activity = try Activity.request(attributes: attributes, content: content, pushType: nil)
        currentActivity = activity
    }

    func update(state: GetReadyAttributes.ContentState) async {
        guard let activity = currentActivity else { return }
        let content = ActivityContent(state: state, staleDate: nil)
        await activity.update(content)
    }

    func end() async {
        guard let activity = currentActivity else { return }
        await activity.end(nil, dismissalPolicy: .immediate)
        currentActivity = nil
    }
}
```

- [ ] **Step 4: Regenerate and run tests**

```bash
cd /Users/benkaul/Projects/GetReady && xcodegen generate
xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(✔|✗|passed|failed)"
```

Expected: 91 tests passed (83 existing + 8 new), 0 failed

- [ ] **Step 5: Commit**

```bash
git add GetReady/Services/LiveActivityManager.swift GetReadyTests/LiveActivityManagerTests.swift
git commit -m "feat: add LiveActivityManager with injectable LiveActivityClient protocol"
```

---

## Task 3: Widget Extension Views (Compact, Expanded, Lock Screen)

**Files:**
- Modify: `GetReadyWidget/GetReadyLiveActivity.swift`

**Can run in parallel with Task 2.** This task replaces the stub views with the designed layouts. Widget views are pure SwiftUI against `GetReadyAttributes.ContentState` — no app code dependencies.

- [ ] **Step 1: Replace the stub in `GetReadyWidget/GetReadyLiveActivity.swift`**

```swift
import ActivityKit
import SwiftUI
import WidgetKit

struct GetReadyLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: GetReadyAttributes.self) { context in
            // MARK: - Lock Screen
            LockScreenView(context: context)
        } dynamicIsland: { context in
            DynamicIsland {
                // MARK: - Expanded
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Now")
                            .font(.caption2)
                            .textCase(.uppercase)
                            .foregroundStyle(.secondary)
                        Text(context.state.currentCheckpointName)
                            .font(.headline)
                            .lineLimit(1)
                        Text("\(context.state.currentCheckpointDurationMinutes) min")
                            .font(.caption)
                            .foregroundStyle(.cyan)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(context.state.currentCheckpointStart, style: .timer)
                            .font(.title.weight(.bold))
                            .foregroundStyle(.cyan)
                            .monospacedDigit()
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        CheckpointProgressBar(
                            start: context.state.currentCheckpointStart,
                            durationMinutes: context.state.currentCheckpointDurationMinutes
                        )
                        HStack {
                            if let next = context.state.nextCheckpointName {
                                Text("Next: \(next)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("Arrive by \(context.attributes.arrivalTime.formatted(date: .omitted, time: .shortened))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } compactLeading: {
                // MARK: - Compact Leading
                HStack(spacing: 4) {
                    Circle()
                        .fill(.cyan)
                        .frame(width: 8, height: 8)
                    Text(context.state.currentCheckpointName)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                }
            } compactTrailing: {
                // MARK: - Compact Trailing
                Text(context.state.currentCheckpointStart, style: .timer)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.cyan)
                    .monospacedDigit()
            } minimal: {
                Image(systemName: "clock")
                    .foregroundStyle(.cyan)
            }
        }
    }
}

// MARK: - Lock Screen View

private struct LockScreenView: View {
    let context: ActivityViewContext<GetReadyAttributes>

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("GetReady · \(context.attributes.eventName)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Text("Arrive \(context.attributes.arrivalTime.formatted(date: .omitted, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.currentCheckpointName)
                        .font(.title3.weight(.semibold))
                    HStack(spacing: 4) {
                        Text(context.state.currentCheckpointStart.formatted(date: .omitted, time: .shortened))
                        Text("·")
                        Text("\(context.state.currentCheckpointDurationMinutes) min")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.cyan)
                }
                Spacer()
                Text(context.state.currentCheckpointStart, style: .timer)
                    .font(.title.weight(.bold))
                    .foregroundStyle(.cyan)
                    .monospacedDigit()
            }

            CheckpointProgressBar(
                start: context.state.currentCheckpointStart,
                durationMinutes: context.state.currentCheckpointDurationMinutes
            )
        }
        .padding()
    }
}

// MARK: - Progress Bar

private struct CheckpointProgressBar: View {
    let start: Date
    let durationMinutes: Int

    private var endDate: Date {
        start.addingTimeInterval(TimeInterval(durationMinutes * 60))
    }

    private var progress: Double {
        let total = endDate.timeIntervalSince(start)
        guard total > 0 else { return 1.0 }
        let elapsed = Date().timeIntervalSince(start)
        return min(max(elapsed / total, 0), 1)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.gray.opacity(0.3))
                    .frame(height: 4)
                Capsule()
                    .fill(Color.cyan)
                    .frame(width: geometry.size.width * progress, height: 4)
            }
        }
        .frame(height: 4)
    }
}
```

- [ ] **Step 2: Regenerate and build**

```bash
cd /Users/benkaul/Projects/GetReady && xcodegen generate
xcodebuild build \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | tail -5
```

Expected: BUILD SUCCEEDED

- [ ] **Step 3: Run existing tests to confirm nothing broke**

```bash
xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(✔|✗|passed|failed)"
```

Expected: all tests pass (count depends on whether Task 2 merged first)

- [ ] **Step 4: Commit**

```bash
git add GetReadyWidget/GetReadyLiveActivity.swift
git commit -m "feat: add Live Activity and Dynamic Island layouts"
```

---

## Task 4: Environment Injection + GetReadyApp Wiring

**Files:**
- Create: `GetReady/App/LiveActivityManagerEnvironment.swift`
- Modify: `GetReady/App/GetReadyApp.swift`

**Depends on:** Task 2 (LiveActivityManager must exist).

- [ ] **Step 1: Create `GetReady/App/LiveActivityManagerEnvironment.swift`**

```swift
import SwiftUI

extension EnvironmentValues {
    @Entry var liveActivityManager: LiveActivityManager = LiveActivityManager()
}
```

- [ ] **Step 2: Update `GetReady/App/GetReadyApp.swift`**

Add the new service alongside the existing ones. The full file becomes:

```swift
import SwiftUI
import SwiftData

@main
struct GetReadyApp: App {
    private let alarmService = AlarmService()
    private let aiService = AIService(apiKey: Secrets.deepSeekAPIKey)
    private let travelService = TravelService()
    private let liveActivityManager = LiveActivityManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.alarmService, alarmService)
                .environment(\.aiService, aiService)
                .environment(\.travelService, travelService)
                .environment(\.liveActivityManager, liveActivityManager)
        }
        .modelContainer(for: [Event.self, Checkpoint.self, Template.self])
    }
}
```

- [ ] **Step 3: Regenerate, build, and run tests**

```bash
cd /Users/benkaul/Projects/GetReady && xcodegen generate
xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(✔|✗|passed|failed)"
```

Expected: all tests pass

- [ ] **Step 4: Commit**

```bash
git add GetReady/App/LiveActivityManagerEnvironment.swift GetReady/App/GetReadyApp.swift
git commit -m "feat: add LiveActivityManager environment injection"
```

---

## Task 5: ActiveEventViewModel Integration + Tests

**Files:**
- Modify: `GetReady/ViewModels/ActiveEventViewModel.swift`
- Modify: `GetReadyTests/ActiveEventViewModelTests.swift`

**Depends on:** Task 2 (LiveActivityManager and MockLiveActivityClient must exist).

- [ ] **Step 1: Write failing tests for ViewModel live activity integration**

Add these tests to the bottom of `GetReadyTests/ActiveEventViewModelTests.swift`:

```swift
    // MARK: - Live Activity Integration

    @Test("startLiveActivity calls manager start with correct event data")
    func startLiveActivityCallsManager() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let base = Date()
        let event = makeEvent(checkpointCount: 3, base: base, in: context)

        let mock = MockLiveActivityClient()
        let manager = LiveActivityManager(client: mock)
        let vm = ActiveEventViewModel(event: event)

        try await vm.startLiveActivity(manager: manager)

        #expect(mock.startCalls.count == 1)
        #expect(mock.startCalls[0].eventName == "Test Event")
        #expect(mock.startCalls[0].state.currentCheckpointName == "Task 1")
        #expect(mock.startCalls[0].state.nextCheckpointName == "Task 2")
    }

    @Test("toggleAndUpdate updates live activity with next checkpoint")
    func toggleAndUpdateCallsManager() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let base = Date()
        let event = makeEvent(checkpointCount: 3, base: base, in: context)

        let mock = MockLiveActivityClient()
        let manager = LiveActivityManager(client: mock)
        let vm = ActiveEventViewModel(event: event)

        try await vm.startLiveActivity(manager: manager)

        let sorted = vm.sortedCheckpoints
        await vm.toggleAndUpdate(sorted[0], manager: manager)

        #expect(mock.updateCalls.count == 1)
        #expect(mock.updateCalls[0].currentCheckpointName == "Task 2")
        #expect(mock.updateCalls[0].nextCheckpointName == "Task 3")
    }

    @Test("toggleAndUpdate ends live activity when all checkpoints complete")
    func toggleAndUpdateEndsWhenComplete() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let base = Date()
        let event = makeEvent(checkpointCount: 2, base: base, in: context)

        let mock = MockLiveActivityClient()
        let manager = LiveActivityManager(client: mock)
        let vm = ActiveEventViewModel(event: event)

        try await vm.startLiveActivity(manager: manager)

        let sorted = vm.sortedCheckpoints
        await vm.toggleAndUpdate(sorted[0], manager: manager)
        await vm.toggleAndUpdate(sorted[1], manager: manager)

        #expect(mock.endCalls == 1)
    }

    @Test("toggleAndUpdate with last checkpoint has nil nextCheckpointName")
    func toggleAndUpdateLastCheckpointHasNilNext() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let base = Date()
        let event = makeEvent(checkpointCount: 3, base: base, in: context)

        let mock = MockLiveActivityClient()
        let manager = LiveActivityManager(client: mock)
        let vm = ActiveEventViewModel(event: event)

        try await vm.startLiveActivity(manager: manager)

        let sorted = vm.sortedCheckpoints
        await vm.toggleAndUpdate(sorted[0], manager: manager)
        // Now current is Task 2, next is Task 3
        await vm.toggleAndUpdate(sorted[1], manager: manager)
        // Now current is Task 3, next is nil — but this also completes all, so end is called
        // Verify the update before end had correct state
        #expect(mock.updateCalls.last?.nextCheckpointName == nil)
    }
```

The test file also needs the `MockLiveActivityClient` import. Add this at the top of the file, below the existing `@testable import GetReady`:

```swift
// MockLiveActivityClient is defined in LiveActivityManagerTests.swift — same test target
```

No actual import needed — both files are in the same `GetReadyTests` target.

- [ ] **Step 2: Run tests to verify they fail**

```bash
xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(✔|✗|passed|failed|error:)"
```

Expected: compilation errors — `startLiveActivity` and `toggleAndUpdate` not defined on `ActiveEventViewModel`.

- [ ] **Step 3: Implement the ViewModel changes**

Update `GetReady/ViewModels/ActiveEventViewModel.swift` to:

```swift
import Foundation

@Observable
@MainActor
final class ActiveEventViewModel {
    let event: Event

    init(event: Event) {
        self.event = event
    }

    var sortedCheckpoints: [Checkpoint] {
        event.checkpoints.sorted { $0.startTime < $1.startTime }
    }

    var nextCheckpoint: Checkpoint? {
        sortedCheckpoints.first { !$0.isCompleted }
    }

    var isComplete: Bool {
        sortedCheckpoints.allSatisfy(\.isCompleted)
    }

    func toggle(_ checkpoint: Checkpoint) {
        checkpoint.isCompleted.toggle()
    }

    // MARK: - Live Activity

    func startLiveActivity(manager: LiveActivityManager) async throws {
        guard let current = nextCheckpoint else { return }
        let sorted = sortedCheckpoints
        let currentIndex = sorted.firstIndex(where: { $0.id == current.id })
        let next = currentIndex.flatMap { idx in
            let nextIdx = sorted.index(after: idx)
            return nextIdx < sorted.endIndex ? sorted[nextIdx] : nil
        }

        let state = GetReadyAttributes.ContentState(
            currentCheckpointName: current.name,
            currentCheckpointStart: current.startTime,
            currentCheckpointDurationMinutes: current.durationMinutes,
            nextCheckpointName: next?.name
        )
        try await manager.start(eventName: event.name, arrivalTime: event.arrivalTime, initialState: state)
    }

    func toggleAndUpdate(_ checkpoint: Checkpoint, manager: LiveActivityManager) async {
        toggle(checkpoint)

        if isComplete {
            await manager.end()
            return
        }

        guard let current = nextCheckpoint else {
            await manager.end()
            return
        }

        let sorted = sortedCheckpoints
        let currentIndex = sorted.firstIndex(where: { $0.id == current.id })
        let next = currentIndex.flatMap { idx in
            let nextIdx = sorted.index(after: idx)
            return nextIdx < sorted.endIndex ? sorted[nextIdx] : nil
        }

        let state = GetReadyAttributes.ContentState(
            currentCheckpointName: current.name,
            currentCheckpointStart: current.startTime,
            currentCheckpointDurationMinutes: current.durationMinutes,
            nextCheckpointName: next?.name
        )
        await manager.update(state: state)
    }
}
```

- [ ] **Step 4: Regenerate and run tests**

```bash
cd /Users/benkaul/Projects/GetReady && xcodegen generate
xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(✔|✗|passed|failed)"
```

Expected: all tests pass (previous + 4 new)

- [ ] **Step 5: Commit**

```bash
git add GetReady/ViewModels/ActiveEventViewModel.swift GetReadyTests/ActiveEventViewModelTests.swift
git commit -m "feat: add live activity start/update/end to ActiveEventViewModel"
```

---

## Task 6: ActiveEventView "Start Early" Button + UI Wiring

**Files:**
- Modify: `GetReady/Views/ActiveEventView.swift`

**Depends on:** Task 4 (environment injection) and Task 5 (ViewModel methods).

- [ ] **Step 1: Update `ActiveEventView` with "Start Early" button and live activity lifecycle**

Replace the full file:

```swift
import SwiftUI
import UIKit

struct ActiveEventView: View {
    let event: Event
    @State private var vm: ActiveEventViewModel
    @Environment(\.liveActivityManager) private var liveActivityManager

    @State private var liveActivityStarted = false
    @State private var liveActivityError: String?

    init(event: Event) {
        self.event = event
        self._vm = State(initialValue: ActiveEventViewModel(event: event))
    }

    private var firstCheckpointHasArrived: Bool {
        guard let first = vm.sortedCheckpoints.first else { return false }
        return first.startTime <= Date()
    }

    var body: some View {
        List {
            if !liveActivityStarted && !vm.isComplete {
                startEarlySection
            }
            if vm.isComplete {
                completeSection
            } else {
                nextUpSection
            }
            checkpointsSection
        }
        .animation(.easeInOut(duration: 0.3), value: vm.isComplete)
        .animation(.easeInOut(duration: 0.3), value: liveActivityStarted)
        .navigationTitle(event.name)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await autoStartLiveActivityIfNeeded()
        }
        .alert("Live Activity", isPresented: .constant(liveActivityError != nil)) {
            Button("OK") { liveActivityError = nil }
        } message: {
            if let error = liveActivityError {
                Text(error)
            }
        }
    }

    // MARK: - Start Early

    private var startEarlySection: some View {
        Section {
            VStack(spacing: 8) {
                if let first = vm.sortedCheckpoints.first {
                    Text("Your schedule starts at \(first.startTime.formatted(date: .omitted, time: .shortened))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Button("Start Early") {
                    Task {
                        await startLiveActivity()
                    }
                }
                .font(.subheadline.weight(.medium))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        }
    }

    // MARK: - Next Up

    private var nextUpSection: some View {
        Section("Next up") {
            if let next = vm.nextCheckpoint {
                VStack(alignment: .leading, spacing: 6) {
                    Text(next.name)
                        .font(.title3.weight(.semibold))
                    HStack {
                        Label(next.startTime.formatted(date: .omitted, time: .shortened), systemImage: "clock")
                        Spacer()
                        Text(next.startTime, style: .relative)
                            .foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                }
                .padding(.vertical, 4)
            }
        }
    }

    // MARK: - Complete Banner

    private var completeSection: some View {
        Section {
            Label("All done — enjoy your event!", systemImage: "checkmark.seal.fill")
                .foregroundStyle(.green)
                .font(.subheadline.weight(.medium))
        }
        .transition(.opacity.combined(with: .scale))
    }

    // MARK: - Checkpoint List

    private var checkpointsSection: some View {
        Section("All tasks") {
            ForEach(vm.sortedCheckpoints) { checkpoint in
                CheckpointRow(checkpoint: checkpoint) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
                        Task {
                            await vm.toggleAndUpdate(checkpoint, manager: liveActivityManager)
                        }
                    }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
            }
        }
    }

    // MARK: - Live Activity Helpers

    private func autoStartLiveActivityIfNeeded() async {
        if firstCheckpointHasArrived && !vm.isComplete {
            await startLiveActivity()
        }
    }

    private func startLiveActivity() async {
        do {
            try await vm.startLiveActivity(manager: liveActivityManager)
            liveActivityStarted = true
            await scheduleArrivalTimeEnd()
        } catch {
            liveActivityError = error.localizedDescription
        }
    }

    /// Ends the Live Activity when arrival time passes, even if checkpoints aren't all done.
    private func scheduleArrivalTimeEnd() async {
        let delay = event.arrivalTime.timeIntervalSinceNow
        guard delay > 0 else {
            await liveActivityManager.end()
            return
        }
        try? await Task.sleep(for: .seconds(delay))
        if !Task.isCancelled {
            await liveActivityManager.end()
            liveActivityStarted = false
        }
    }
}

// MARK: - Checkpoint Row

private struct CheckpointRow: View {
    let checkpoint: Checkpoint
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 12) {
                Image(systemName: checkpoint.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(checkpoint.isCompleted ? .green : .secondary)
                    .symbolEffect(.bounce, value: checkpoint.isCompleted)

                VStack(alignment: .leading, spacing: 2) {
                    Text(checkpoint.name)
                        .strikethrough(checkpoint.isCompleted)
                        .foregroundStyle(checkpoint.isCompleted ? .secondary : .primary)
                    Text("\(checkpoint.startTime.formatted(date: .omitted, time: .shortened)) · \(checkpoint.durationMinutes) min")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }
            .padding(.vertical, 2)
        }
        .buttonStyle(.plain)
    }
}
```

- [ ] **Step 2: Regenerate and build**

```bash
cd /Users/benkaul/Projects/GetReady && xcodegen generate
xcodebuild build \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | tail -5
```

Expected: BUILD SUCCEEDED

- [ ] **Step 3: Run full test suite**

```bash
xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(✔|✗|passed|failed)"
```

Expected: all tests pass

- [ ] **Step 4: Commit**

```bash
git add GetReady/Views/ActiveEventView.swift
git commit -m "feat: add Start Early button and live activity lifecycle to ActiveEventView"
```

---

## Task 7: Documentation Updates

**Files:**
- Modify: `CLAUDE.md`
- Modify: `~/.claude/plans/getready-app-plan.md`

**Depends on:** All previous tasks complete.

- [ ] **Step 1: Update `CLAUDE.md`**

Changes to make:
1. Add `LiveActivityManager` to **Tech Stack** section: `- **ActivityKit** — Live Activity + Dynamic Island (current checkpoint display)`
2. Add to **Project Structure**:
   - `App/LiveActivityManagerEnvironment.swift — @Entry key for LiveActivityManager`
   - `Services/LiveActivityManager.swift — ActivityKit actor, injectable LiveActivityClient protocol`
   - `Shared/GetReadyAttributes.swift — ActivityAttributes struct (compiled into app + widget)`
   - `GetReadyWidget/GetReadyWidgetBundle.swift — Widget extension entry point`
   - `GetReadyWidget/GetReadyLiveActivity.swift — Live Activity + Dynamic Island views`
3. Add to **Key Conventions**: `**LiveActivityManager is an actor** — same pattern as AlarmService/TravelService. Injectable LiveActivityClient: Sendable protocol; real implementation is SystemLiveActivityClient. MockLiveActivityClient lives in LiveActivityManagerTests.swift and is shared with ActiveEventViewModelTests.swift (same test target).`
4. Add to **Key Conventions**: `**GetReadyAttributes** lives in Shared/ and is compiled into both the app target and GetReadyWidget target. No shared framework — xcodegen includes Shared/ in both targets' sources.`
5. Update **Implementation Status** table: Phase 5 → ✅ Complete
6. Update test count to the final number
7. Add a **Phase 5 Design Decisions** section:
   - Live Activity shows current checkpoint only (no full timeline progress)
   - Starts when first checkpoint time arrives or user taps "Start Early"
   - Ends on last checkpoint complete or arrival time passing (whichever first)
   - 7-hour cap on max lead time (ActivityKit 8-hour limit safety margin)
   - Shared file compiled into both targets (no framework)

- [ ] **Step 2: Update the master plan at `~/.claude/plans/getready-app-plan.md`**

1. Fix the Phase numbering: rename the duplicate "Phase 4" (Live Activity) to "Phase 5"
2. Mark Phase 5 as ✅ COMPLETE with a summary of what was built and final test count
3. Record key decisions under Phase 5

- [ ] **Step 3: Commit**

```bash
git add CLAUDE.md
git commit -m "docs: update CLAUDE.md for Phase 5 completion"
```

(Master plan is outside the repo — no git add needed.)

---

## Verification Checklist

After all tasks are complete, run this final check:

- [ ] `xcodegen generate` succeeds
- [ ] `xcodebuild build` succeeds for both `GetReady` and `GetReadyWidget` schemes
- [ ] Full test suite passes with 0 failures
- [ ] Live Activity starts when "Start Early" is tapped on a future event
- [ ] Live Activity auto-starts when first checkpoint time arrives
- [ ] Dynamic Island shows checkpoint name + countdown in compact view
- [ ] Dynamic Island expanded shows progress bar + next task + deadline
- [ ] Lock screen shows event name + checkpoint + progress bar + countdown
- [ ] Completing all checkpoints ends the Live Activity
- [ ] CLAUDE.md reflects Phase 5 complete with accurate test count
