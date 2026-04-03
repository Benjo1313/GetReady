# Active Event UI Improvements Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Three improvements: swipe-to-delete events (cancelling all alarms and live activity), persist the "started" state across navigation, and add a "complete early" button for the current task.

**Architecture:** `Event` gains a `hasStarted: Bool` SwiftData field to survive navigation away and back. `AlarmService` gains two targeted cancel methods (by count for delete, by index for single-task cancel). `ActiveEventViewModel` gets a `completeCurrentTask` method. `HomeView` gets a swipe action that cleans up everything before deleting. `ActiveEventView` reads `event.hasStarted` on appear instead of always showing the "Start Early" prompt.

**Tech Stack:** Swift 6, SwiftUI, SwiftData, Swift Testing, ActivityKit, UserNotifications

---

### Task 1: Add targeted alarm cancellation methods to AlarmService

**Files:**
- Modify: `GetReady/Services/AlarmService.swift`
- Test: `GetReadyTests/AlarmServiceTests.swift`

The existing `cancelAlarms(for:)` relies on an in-memory dictionary that is empty after app relaunch. We need two new methods: one that reconstructs identifiers from a checkpoint count (for delete), and one that cancels a single checkpoint by index (for complete early).

- [ ] **Step 1: Write the failing tests**

Add to `GetReadyTests/AlarmServiceTests.swift` inside the `AlarmServiceTests` struct:

```swift
@Test("cancelAllAlarms cancels correct identifiers without in-memory state")
func cancelAllAlarmsWithCount() async throws {
    let mock = MockNotificationScheduler()
    let service = AlarmService(scheduler: mock)
    let eventId = UUID()

    // No scheduleAlarms called first — simulates app relaunch with empty in-memory dict
    await service.cancelAllAlarms(forEventId: eventId, checkpointCount: 3)

    #expect(mock.cancelled.count == 3)
    #expect(mock.cancelled[0] == "\(eventId.uuidString)-0")
    #expect(mock.cancelled[1] == "\(eventId.uuidString)-1")
    #expect(mock.cancelled[2] == "\(eventId.uuidString)-2")
}

@Test("cancelAlarm cancels only the checkpoint at the given index")
func cancelAlarmAtIndex() async throws {
    let mock = MockNotificationScheduler()
    let service = AlarmService(scheduler: mock)
    let eventId = UUID()

    await service.cancelAlarm(forEventId: eventId, checkpointIndex: 2)

    #expect(mock.cancelled == ["\(eventId.uuidString)-2"])
}
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
cd /Users/benkaul/Projects/GetReady && xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(✔|✗|passed|failed|error:)"
```
Expected: compile error — `cancelAllAlarms(forEventId:checkpointCount:)` and `cancelAlarm(forEventId:checkpointIndex:)` are undefined.

- [ ] **Step 3: Add the two methods to AlarmService**

In `GetReady/Services/AlarmService.swift`, add after the existing `cancelAlarms(for:)` method:

```swift
/// Cancels all alarms for an event by reconstructing identifiers from the checkpoint count.
/// Safe to call even when the in-memory dictionary is empty (e.g. after app relaunch).
func cancelAllAlarms(forEventId eventId: UUID, checkpointCount: Int) async {
    let identifiers = (0..<checkpointCount).map { "\(eventId.uuidString)-\($0)" }
    await scheduler.cancel(identifiers: identifiers)
    scheduledIdentifiers.removeValue(forKey: eventId)
}

/// Cancels the alarm for a single checkpoint by its sorted index.
func cancelAlarm(forEventId eventId: UUID, checkpointIndex: Int) async {
    let identifier = "\(eventId.uuidString)-\(checkpointIndex)"
    await scheduler.cancel(identifiers: [identifier])
}
```

- [ ] **Step 4: Run tests to verify they pass**

```bash
cd /Users/benkaul/Projects/GetReady && xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(✔|✗|passed|failed)"
```
Expected: all 111 tests pass.

- [ ] **Step 5: Commit**

```bash
cd /Users/benkaul/Projects/GetReady && git add GetReady/Services/AlarmService.swift GetReadyTests/AlarmServiceTests.swift
git commit -m "feat: add cancelAllAlarms(forEventId:checkpointCount:) and cancelAlarm(forEventId:checkpointIndex:) to AlarmService"
```

---

### Task 2: Add `hasStarted` to the Event model

**Files:**
- Modify: `GetReady/Models/Event.swift`

- [ ] **Step 1: Add the property and update the initializer**

Replace the full contents of `GetReady/Models/Event.swift`:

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
    var hasStarted: Bool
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
        self.hasStarted = false
        self.checkpoints = []
    }
}
```

- [ ] **Step 2: Build to verify no compile errors**

```bash
cd /Users/benkaul/Projects/GetReady && xcodebuild build \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(error:|Build succeeded|Build failed)"
```
Expected: `Build succeeded`.

- [ ] **Step 3: Commit**

```bash
cd /Users/benkaul/Projects/GetReady && git add GetReady/Models/Event.swift
git commit -m "feat: add hasStarted flag to Event model for live activity persistence"
```

---

### Task 3: Persist started state in ActiveEventView

**Files:**
- Modify: `GetReady/Views/ActiveEventView.swift`

The `liveActivityStarted` flag is ephemeral view state — it resets to `false` every time the user navigates back and returns. By reading `event.hasStarted` on appear, the view can restore the correct state without re-showing "Start Early".

- [ ] **Step 1: Update `.task` and `startLiveActivity()` in `ActiveEventView.swift`**

Replace the existing `.task` modifier (currently at line 38):

```swift
.task {
    if event.hasStarted && !vm.isComplete {
        liveActivityStarted = true
        await scheduleArrivalTimeEnd()
    } else {
        await autoStartLiveActivityIfNeeded()
    }
}
```

Replace the existing `startLiveActivity()` private method (currently at line 132):

```swift
private func startLiveActivity() async {
    do {
        try await vm.startLiveActivity(manager: liveActivityManager)
        event.hasStarted = true
        liveActivityStarted = true
        await scheduleArrivalTimeEnd()
    } catch {
        liveActivityError = error.localizedDescription
    }
}
```

- [ ] **Step 2: Run tests to verify nothing broke**

```bash
cd /Users/benkaul/Projects/GetReady && xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(✔|✗|passed|failed)"
```
Expected: all tests pass.

- [ ] **Step 3: Commit**

```bash
cd /Users/benkaul/Projects/GetReady && git add GetReady/Views/ActiveEventView.swift
git commit -m "feat: persist live activity started state via Event.hasStarted across navigation"
```

---

### Task 4: Add `completeCurrentTask` to `ActiveEventViewModel`

**Files:**
- Modify: `GetReady/ViewModels/ActiveEventViewModel.swift`
- Test: `GetReadyTests/ActiveEventViewModelTests.swift`

`completeCurrentTask` finds the current (first incomplete) checkpoint, cancels its alarm by index, then delegates to `toggleAndUpdate` which handles Live Activity update/end.

`MockNotificationScheduler` is defined in `AlarmServiceTests.swift` and is accessible here since both files are in the same `GetReadyTests` target.

- [ ] **Step 1: Write the failing tests**

Add to `GetReadyTests/ActiveEventViewModelTests.swift` inside the `ActiveEventViewModelTests` struct:

```swift
@Test("completeCurrentTask marks the first incomplete checkpoint as completed")
func completeCurrentTaskMarksCompleted() async throws {
    let container = try makeContainer()
    let context = ModelContext(container)
    let base = Date()
    let event = makeEvent(checkpointCount: 3, base: base, in: context)

    let alarmService = AlarmService(scheduler: MockNotificationScheduler())
    let manager = LiveActivityManager(client: MockLiveActivityClient())
    let vm = ActiveEventViewModel(event: event)

    await vm.completeCurrentTask(alarmService: alarmService, manager: manager)

    let sorted = vm.sortedCheckpoints
    #expect(sorted[0].isCompleted == true)
    #expect(sorted[1].isCompleted == false)
}

@Test("completeCurrentTask cancels the alarm at the correct sorted index")
func completeCurrentTaskCancelsAlarmAtIndex0() async throws {
    let container = try makeContainer()
    let context = ModelContext(container)
    let base = Date()
    let event = makeEvent(checkpointCount: 3, base: base, in: context)

    let mockScheduler = MockNotificationScheduler()
    let alarmService = AlarmService(scheduler: mockScheduler)
    let manager = LiveActivityManager(client: MockLiveActivityClient())
    let vm = ActiveEventViewModel(event: event)

    await vm.completeCurrentTask(alarmService: alarmService, manager: manager)

    #expect(mockScheduler.cancelled == ["\(event.id.uuidString)-0"])
}

@Test("completeCurrentTask cancels alarm at index 1 when first checkpoint is already done")
func completeCurrentTaskCancelsAlarmAtIndex1() async throws {
    let container = try makeContainer()
    let context = ModelContext(container)
    let base = Date()
    let event = makeEvent(checkpointCount: 3, base: base, in: context)
    event.checkpoints.sorted { $0.startTime < $1.startTime }.first?.isCompleted = true

    let mockScheduler = MockNotificationScheduler()
    let alarmService = AlarmService(scheduler: mockScheduler)
    let manager = LiveActivityManager(client: MockLiveActivityClient())
    let vm = ActiveEventViewModel(event: event)

    await vm.completeCurrentTask(alarmService: alarmService, manager: manager)

    #expect(mockScheduler.cancelled == ["\(event.id.uuidString)-1"])
}

@Test("completeCurrentTask updates live activity when more tasks remain")
func completeCurrentTaskUpdatesActivity() async throws {
    let container = try makeContainer()
    let context = ModelContext(container)
    let base = Date()
    let event = makeEvent(checkpointCount: 3, base: base, in: context)

    let mockActivity = MockLiveActivityClient()
    let alarmService = AlarmService(scheduler: MockNotificationScheduler())
    let manager = LiveActivityManager(client: mockActivity)
    let vm = ActiveEventViewModel(event: event)
    try await vm.startLiveActivity(manager: manager)

    await vm.completeCurrentTask(alarmService: alarmService, manager: manager)

    #expect(mockActivity.updateCalls.count == 1)
    #expect(mockActivity.updateCalls[0].currentCheckpointName == "Task 2")
}

@Test("completeCurrentTask ends live activity when last task is completed")
func completeCurrentTaskEndsActivityWhenDone() async throws {
    let container = try makeContainer()
    let context = ModelContext(container)
    let base = Date()
    let event = makeEvent(checkpointCount: 1, base: base, in: context)

    let mockActivity = MockLiveActivityClient()
    let alarmService = AlarmService(scheduler: MockNotificationScheduler())
    let manager = LiveActivityManager(client: mockActivity)
    let vm = ActiveEventViewModel(event: event)
    try await vm.startLiveActivity(manager: manager)

    await vm.completeCurrentTask(alarmService: alarmService, manager: manager)

    #expect(mockActivity.endCalls == 1)
}

@Test("completeCurrentTask does nothing when all checkpoints are already complete")
func completeCurrentTaskNoOpWhenAlreadyDone() async throws {
    let container = try makeContainer()
    let context = ModelContext(container)
    let base = Date()
    let event = makeEvent(checkpointCount: 2, base: base, in: context)
    event.checkpoints.forEach { $0.isCompleted = true }

    let mockScheduler = MockNotificationScheduler()
    let alarmService = AlarmService(scheduler: mockScheduler)
    let manager = LiveActivityManager(client: MockLiveActivityClient())
    let vm = ActiveEventViewModel(event: event)

    await vm.completeCurrentTask(alarmService: alarmService, manager: manager)

    #expect(mockScheduler.cancelled.isEmpty)
}
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
cd /Users/benkaul/Projects/GetReady && xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(✔|✗|passed|failed|error:)"
```
Expected: compile error — `completeCurrentTask(alarmService:manager:)` is undefined.

- [ ] **Step 3: Add `completeCurrentTask` to `ActiveEventViewModel`**

In `GetReady/ViewModels/ActiveEventViewModel.swift`, add after `toggleAndUpdate`:

```swift
@MainActor func completeCurrentTask(alarmService: AlarmService, manager: LiveActivityManager) async {
    guard let current = nextCheckpoint else { return }
    let index = sortedCheckpoints.firstIndex(where: { $0.id == current.id }) ?? 0
    await alarmService.cancelAlarm(forEventId: event.id, checkpointIndex: index)
    await toggleAndUpdate(current, manager: manager)
}
```

- [ ] **Step 4: Run tests to verify they pass**

```bash
cd /Users/benkaul/Projects/GetReady && xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(✔|✗|passed|failed)"
```
Expected: all tests pass.

- [ ] **Step 5: Commit**

```bash
cd /Users/benkaul/Projects/GetReady && git add GetReady/ViewModels/ActiveEventViewModel.swift GetReadyTests/ActiveEventViewModelTests.swift
git commit -m "feat: add completeCurrentTask to ActiveEventViewModel with per-checkpoint alarm cancellation"
```

---

### Task 5: Add "Done early" button to ActiveEventView

**Files:**
- Modify: `GetReady/Views/ActiveEventView.swift`

The button lives inside `nextUpSection` (only visible when there is an active task) and calls `completeCurrentTask`. `AlarmService` is not yet injected into this view — add it alongside the existing environment properties.

- [ ] **Step 1: Inject `alarmService` and update `nextUpSection`**

Add this line directly after the existing `@Environment(\.liveActivityManager)` line (line 7):

```swift
@Environment(\.alarmService) private var alarmService
```

Replace the existing `nextUpSection` computed property:

```swift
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

            Button("Done — move to next") {
                Task {
                    await vm.completeCurrentTask(alarmService: alarmService, manager: liveActivityManager)
                }
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            }
            .foregroundStyle(.blue)
        }
    }
}
```

- [ ] **Step 2: Run tests to verify nothing broke**

```bash
cd /Users/benkaul/Projects/GetReady && xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(✔|✗|passed|failed)"
```
Expected: all tests pass.

- [ ] **Step 3: Commit**

```bash
cd /Users/benkaul/Projects/GetReady && git add GetReady/Views/ActiveEventView.swift
git commit -m "feat: add done-early button to ActiveEventView next-up section"
```

---

### Task 6: Add swipe-to-delete to HomeView

**Files:**
- Modify: `GetReady/Views/HomeView.swift`

Delete cleans up in three steps before removing from SwiftData: cancel alarms (by reconstructing identifiers from checkpoint count), end the Live Activity only if this event's schedule was started (to avoid killing a different event's activity), then delete.

- [ ] **Step 1: Rewrite `HomeView` with swipe delete**

Replace the full contents of `GetReady/Views/HomeView.swift`:

```swift
import SwiftUI
import SwiftData

struct HomeView: View {
    @Query(sort: \Event.arrivalTime) private var events: [Event]
    @State private var showingCreateEvent = false
    @Environment(\.modelContext) private var context
    @Environment(\.alarmService) private var alarmService
    @Environment(\.liveActivityManager) private var liveActivityManager

    var body: some View {
        NavigationStack {
            List(events) { event in
                NavigationLink(destination: ActiveEventView(event: event)) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(event.name)
                            .font(.headline)
                        Text(event.arrivalTime, style: .relative)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        Task { await deleteEvent(event) }
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }
            .animation(.easeInOut(duration: 0.3), value: events.count)
            .navigationTitle("GetReady")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingCreateEvent = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .overlay {
                if events.isEmpty {
                    ContentUnavailableView(
                        "No Events",
                        systemImage: "clock",
                        description: Text("Tap + to create your first event.")
                    )
                    .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.3), value: events.isEmpty)
            .sheet(isPresented: $showingCreateEvent) {
                CreateEventView()
            }
        }
    }

    private func deleteEvent(_ event: Event) async {
        await alarmService.cancelAllAlarms(forEventId: event.id, checkpointCount: event.checkpoints.count)
        if event.hasStarted {
            await liveActivityManager.end()
        }
        context.delete(event)
    }
}
```

- [ ] **Step 2: Run tests to verify nothing broke**

```bash
cd /Users/benkaul/Projects/GetReady && xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(✔|✗|passed|failed)"
```
Expected: all tests pass.

- [ ] **Step 3: Commit**

```bash
cd /Users/benkaul/Projects/GetReady && git add GetReady/Views/HomeView.swift
git commit -m "feat: add swipe-to-delete with alarm and live activity cleanup to HomeView"
```
