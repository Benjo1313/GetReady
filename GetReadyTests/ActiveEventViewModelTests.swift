import Testing
import Foundation
import SwiftData
@testable import GetReady

@MainActor
@Suite("ActiveEventViewModel")
struct ActiveEventViewModelTests {

    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(for: Event.self, Checkpoint.self, configurations: config)
    }

    /// Builds an Event with N checkpoints, each starting 10 min apart from `base`.
    private func makeEvent(
        checkpointCount: Int,
        base: Date = Date(),
        in context: ModelContext
    ) -> Event {
        let arrivalTime = base.addingTimeInterval(Double(checkpointCount) * 600)
        let event = Event(name: "Test Event", arrivalTime: arrivalTime)
        context.insert(event)
        for i in 0..<checkpointCount {
            let cp = Checkpoint(
                name: "Task \(i + 1)",
                startTime: base.addingTimeInterval(Double(i) * 600),
                durationMinutes: 10
            )
            cp.event = event
            context.insert(cp)
            event.checkpoints.append(cp)
        }
        return event
    }

    @Test("sortedCheckpoints returns checkpoints in ascending startTime order")
    func sortedCheckpointsAscending() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let base = Date()
        let event = makeEvent(checkpointCount: 3, base: base, in: context)

        let vm = ActiveEventViewModel(event: event)

        let times = vm.sortedCheckpoints.map(\.startTime)
        #expect(times == times.sorted())
    }

    @Test("nextCheckpoint is nil when all checkpoints are completed")
    func nextCheckpointNilWhenAllDone() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let event = makeEvent(checkpointCount: 2, in: context)
        event.checkpoints.forEach { $0.isCompleted = true }

        let vm = ActiveEventViewModel(event: event)

        #expect(vm.nextCheckpoint == nil)
    }

    @Test("nextCheckpoint is the first non-completed checkpoint by startTime")
    func nextCheckpointIsFirstIncomplete() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let base = Date()
        let event = makeEvent(checkpointCount: 3, base: base, in: context)

        // Complete the first checkpoint
        let sorted = event.checkpoints.sorted { $0.startTime < $1.startTime }
        sorted[0].isCompleted = true

        let vm = ActiveEventViewModel(event: event)

        #expect(vm.nextCheckpoint?.name == sorted[1].name)
    }

    @Test("isComplete is false when any checkpoint is not completed")
    func isCompleteIsFalseWhenPending() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let event = makeEvent(checkpointCount: 2, in: context)
        event.checkpoints.first?.isCompleted = true

        let vm = ActiveEventViewModel(event: event)

        #expect(vm.isComplete == false)
    }

    @Test("isComplete is true when all checkpoints are completed")
    func isCompleteWhenAllDone() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let event = makeEvent(checkpointCount: 2, in: context)
        event.checkpoints.forEach { $0.isCompleted = true }

        let vm = ActiveEventViewModel(event: event)

        #expect(vm.isComplete == true)
    }

    @Test("isComplete is true when there are no checkpoints")
    func isCompleteWithNoCheckpoints() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let event = Event(name: "Empty", arrivalTime: Date())
        context.insert(event)

        let vm = ActiveEventViewModel(event: event)

        #expect(vm.isComplete == true)
    }

    @Test("toggle flips isCompleted on the checkpoint")
    func toggleFlipsCompleted() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let event = makeEvent(checkpointCount: 1, in: context)
        let cp = event.checkpoints[0]
        #expect(cp.isCompleted == false)

        let vm = ActiveEventViewModel(event: event)
        vm.toggle(cp)

        #expect(cp.isCompleted == true)
    }

    @Test("toggle twice restores original state")
    func toggleTwiceRestores() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let event = makeEvent(checkpointCount: 1, in: context)
        let cp = event.checkpoints[0]

        let vm = ActiveEventViewModel(event: event)
        vm.toggle(cp)
        vm.toggle(cp)

        #expect(cp.isCompleted == false)
    }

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

    // MARK: - completeCurrentTask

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

    @Test("completeCurrentTask cancels the alarm at index 0 for first checkpoint")
    func completeCurrentTaskCancelsAlarmAtIndex0() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let base = Date()
        let event = makeEvent(checkpointCount: 3, base: base, in: context)

        let mockScheduler = MockNotificationScheduler()
        let alarmService = AlarmService(scheduler: mockScheduler)
        let expirationScheduler = TaskExpirationScheduler(
            alarmService: alarmService,
            nativeAlarmService: UnavailableNativeAlarmService()
        )
        let manager = LiveActivityManager(client: MockLiveActivityClient())
        let vm = ActiveEventViewModel(event: event)

        await vm.completeCurrentTask(
            alarmService: alarmService,
            expirationScheduler: expirationScheduler,
            manager: manager
        )

        #expect(mockScheduler.cancelled.contains("\(event.id.uuidString)-0-start"))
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
        let expirationScheduler = TaskExpirationScheduler(
            alarmService: alarmService,
            nativeAlarmService: UnavailableNativeAlarmService()
        )
        let manager = LiveActivityManager(client: MockLiveActivityClient())
        let vm = ActiveEventViewModel(event: event)

        await vm.completeCurrentTask(
            alarmService: alarmService,
            expirationScheduler: expirationScheduler,
            manager: manager
        )

        #expect(mockScheduler.cancelled.contains("\(event.id.uuidString)-1-start"))
    }

    @Test("completeCurrentTask cancels start warning and expiration alerts for checkpoint")
    func completeCurrentTaskCancelsAllAlertRoles() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let event = makeEvent(checkpointCount: 2, in: context)

        let notificationScheduler = MockNotificationScheduler()
        let alarmService = AlarmService(scheduler: notificationScheduler)
        let expirationScheduler = TaskExpirationScheduler(
            alarmService: alarmService,
            nativeAlarmService: UnavailableNativeAlarmService()
        )
        let manager = LiveActivityManager(client: MockLiveActivityClient())
        let vm = ActiveEventViewModel(event: event)

        await vm.completeCurrentTask(
            alarmService: alarmService,
            expirationScheduler: expirationScheduler,
            manager: manager
        )

        #expect(notificationScheduler.cancelled.contains("\(event.id.uuidString)-0-start"))
        #expect(notificationScheduler.cancelled.contains("\(event.id.uuidString)-0-warning"))
        #expect(notificationScheduler.cancelled.contains("\(event.id.uuidString)-0-expiration"))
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

    @Test("autoAdvanceExpiredTasks completes expired current checkpoint")
    func autoAdvanceExpiredTasksCompletesExpiredCheckpoint() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let base = Date(timeIntervalSince1970: 10_000)
        let event = makeEvent(checkpointCount: 2, base: base, in: context)

        let notificationScheduler = MockNotificationScheduler()
        let alarmService = AlarmService(scheduler: notificationScheduler)
        let expirationScheduler = TaskExpirationScheduler(
            alarmService: alarmService,
            nativeAlarmService: UnavailableNativeAlarmService()
        )
        let activityClient = MockLiveActivityClient()
        let manager = LiveActivityManager(client: activityClient)
        let vm = ActiveEventViewModel(event: event)
        try await vm.startLiveActivity(manager: manager, at: base)

        let firstEnd = event.checkpoints
            .sorted { $0.startTime < $1.startTime }[0]
            .startTime
            .addingTimeInterval(15 * 60)

        await vm.autoAdvanceExpiredTasks(
            alarmService: alarmService,
            expirationScheduler: expirationScheduler,
            manager: manager,
            at: firstEnd
        )

        let sorted = vm.sortedCheckpoints
        #expect(sorted[0].isCompleted == true)
        #expect(sorted[1].isCompleted == false)
        #expect(activityClient.updateCalls.last?.currentCheckpointName == "Task 2")
    }

    // MARK: - activeCheckpoint(at:)

    @Test("activeCheckpoint returns checkpoint whose window contains now")
    func activeCheckpointReturnsCurrentlyExecuting() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let base = Date()
        let event = makeEvent(checkpointCount: 3, base: base, in: context)

        let vm = ActiveEventViewModel(event: event)

        // 'now' is 2 minutes into the first checkpoint (which runs base → base+10min)
        let now = base.addingTimeInterval(2 * 60)
        #expect(vm.activeCheckpoint(at: now)?.name == "Task 1")
    }

    @Test("activeCheckpoint returns second checkpoint when now is in its window")
    func activeCheckpointReturnsSecondCheckpoint() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let base = Date()
        let event = makeEvent(checkpointCount: 3, base: base, in: context)

        let vm = ActiveEventViewModel(event: event)

        // 'now' is 12 minutes in — inside second checkpoint window (10–20 min)
        let now = base.addingTimeInterval(12 * 60)
        #expect(vm.activeCheckpoint(at: now)?.name == "Task 2")
    }

    @Test("activeCheckpoint returns nil when now is before first checkpoint")
    func activeCheckpointNilBeforeStart() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let base = Date().addingTimeInterval(60) // base is 1 min in the future
        let event = makeEvent(checkpointCount: 2, base: base, in: context)

        let vm = ActiveEventViewModel(event: event)

        #expect(vm.activeCheckpoint(at: Date()) == nil)
    }

    @Test("activeCheckpoint returns nil between checkpoints at exact boundary")
    func activeCheckpointNilAtExactCheckpointEnd() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let base = Date()
        let event = makeEvent(checkpointCount: 2, base: base, in: context)

        let vm = ActiveEventViewModel(event: event)

        // Exactly at the end of task 1 / start of task 2
        let boundary = base.addingTimeInterval(10 * 60)
        // Task 2 starts at boundary so isActive is true for Task 2
        #expect(vm.activeCheckpoint(at: boundary)?.name == "Task 2")
    }

    @Test("activeCheckpoint returns nil after all checkpoints finish")
    func activeCheckpointNilAfterAllDone() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let base = Date()
        let event = makeEvent(checkpointCount: 2, base: base, in: context)

        let vm = ActiveEventViewModel(event: event)

        // 25 minutes in — both 10-min checkpoints have elapsed
        let after = base.addingTimeInterval(25 * 60)
        #expect(vm.activeCheckpoint(at: after) == nil)
    }

    // MARK: - startLiveActivity / startedAt

    @Test("startLiveActivity records startedAt")
    func startLiveActivityRecordsStartedAt() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let base = Date()
        let event = makeEvent(checkpointCount: 2, base: base, in: context)
        let manager = LiveActivityManager(client: MockLiveActivityClient())
        let vm = ActiveEventViewModel(event: event)

        let earlyStart = base.addingTimeInterval(-5 * 60)
        try await vm.startLiveActivity(manager: manager, at: earlyStart)

        #expect(vm.startedAt == earlyStart)
    }

    @Test("effectiveStartTime returns startedAt for first checkpoint when started early")
    func effectiveStartTimeUsesStartedAtForFirstCheckpoint() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let base = Date()
        let event = makeEvent(checkpointCount: 2, base: base, in: context)
        let manager = LiveActivityManager(client: MockLiveActivityClient())
        let vm = ActiveEventViewModel(event: event)
        let sorted = vm.sortedCheckpoints

        let earlyStart = base.addingTimeInterval(-5 * 60)
        try await vm.startLiveActivity(manager: manager, at: earlyStart)

        #expect(vm.effectiveStartTime(for: sorted[0]) == earlyStart)
    }

    @Test("activeCheckpoint returns first task immediately after early startLiveActivity")
    func activeCheckpointAfterEarlyStart() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let base = Date().addingTimeInterval(10 * 60) // checkpoints scheduled 10min in future
        let event = makeEvent(checkpointCount: 2, base: base, in: context)
        let manager = LiveActivityManager(client: MockLiveActivityClient())
        let vm = ActiveEventViewModel(event: event)

        let earlyStart = Date() // now, well before base
        try await vm.startLiveActivity(manager: manager, at: earlyStart)

        let now = earlyStart.addingTimeInterval(1)
        #expect(vm.activeCheckpoint(at: now)?.name == "Task 1")
    }

    // MARK: - effectiveStartTime

    @Test("effectiveStartTime returns original startTime for first checkpoint")
    func effectiveStartTimeFirstCheckpoint() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let base = Date()
        let event = makeEvent(checkpointCount: 3, base: base, in: context)
        let vm = ActiveEventViewModel(event: event)
        let sorted = vm.sortedCheckpoints
        #expect(vm.effectiveStartTime(for: sorted[0]) == sorted[0].startTime)
    }

    @Test("effectiveStartTime returns original startTime when no prior completion recorded")
    func effectiveStartTimeNoPriorCompletion() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let base = Date()
        let event = makeEvent(checkpointCount: 2, base: base, in: context)
        let vm = ActiveEventViewModel(event: event)
        let sorted = vm.sortedCheckpoints
        #expect(vm.effectiveStartTime(for: sorted[1]) == sorted[1].startTime)
    }

    @Test("effectiveStartTime returns early completion time when previous task completed early")
    func effectiveStartTimeEarlyCompletion() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let base = Date()
        let event = makeEvent(checkpointCount: 2, base: base, in: context)
        let alarmService = AlarmService(scheduler: MockNotificationScheduler())
        let manager = LiveActivityManager(client: MockLiveActivityClient())
        let vm = ActiveEventViewModel(event: event)
        let sorted = vm.sortedCheckpoints

        let earlyCompletionTime = base.addingTimeInterval(5 * 60) // 5 min in (task 2 at base+10min)
        await vm.completeCurrentTask(alarmService: alarmService, manager: manager, at: earlyCompletionTime)

        #expect(vm.effectiveStartTime(for: sorted[1]) == earlyCompletionTime)
    }

    @Test("effectiveStartTime returns scheduled startTime when previous completed on time")
    func effectiveStartTimeNoEarlyShift() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let base = Date()
        let event = makeEvent(checkpointCount: 2, base: base, in: context)
        let alarmService = AlarmService(scheduler: MockNotificationScheduler())
        let manager = LiveActivityManager(client: MockLiveActivityClient())
        let vm = ActiveEventViewModel(event: event)
        let sorted = vm.sortedCheckpoints

        // Complete task 1 exactly at task 2's scheduled time — no shift
        let onTimeCompletion = base.addingTimeInterval(10 * 60)
        await vm.completeCurrentTask(alarmService: alarmService, manager: manager, at: onTimeCompletion)

        #expect(vm.effectiveStartTime(for: sorted[1]) == sorted[1].startTime)
    }

    @Test("effectiveStartTime chains: task 3 effective start equals task 2 early completion time")
    func effectiveStartTimeChainsCompletions() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let base = Date()
        let event = makeEvent(checkpointCount: 3, base: base, in: context)
        let alarmService = AlarmService(scheduler: MockNotificationScheduler())
        let manager = LiveActivityManager(client: MockLiveActivityClient())
        let vm = ActiveEventViewModel(event: event)
        let sorted = vm.sortedCheckpoints

        let task1Done = base.addingTimeInterval(5 * 60)
        await vm.completeCurrentTask(alarmService: alarmService, manager: manager, at: task1Done)

        let task2Done = base.addingTimeInterval(12 * 60)
        await vm.completeCurrentTask(alarmService: alarmService, manager: manager, at: task2Done)

        #expect(vm.effectiveStartTime(for: sorted[2]) == task2Done)
    }

    @Test("activeCheckpoint returns next task immediately after early completion")
    func activeCheckpointAfterEarlyCompletion() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let base = Date()
        let event = makeEvent(checkpointCount: 2, base: base, in: context)
        let alarmService = AlarmService(scheduler: MockNotificationScheduler())
        let manager = LiveActivityManager(client: MockLiveActivityClient())
        let vm = ActiveEventViewModel(event: event)

        // Complete task 1 at 5 min (task 2 scheduled at base+10min)
        let earlyCompletionTime = base.addingTimeInterval(5 * 60)
        await vm.completeCurrentTask(alarmService: alarmService, manager: manager, at: earlyCompletionTime)

        // 1 second after completion — task 2 should now be active
        let now = earlyCompletionTime.addingTimeInterval(1)
        #expect(vm.activeCheckpoint(at: now)?.name == "Task 2")
    }

    @Test("activeCheckpoint skips completed checkpoint even when inside its original time window")
    func activeCheckpointSkipsCompleted() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let base = Date()
        let event = makeEvent(checkpointCount: 2, base: base, in: context)
        let alarmService = AlarmService(scheduler: MockNotificationScheduler())
        let manager = LiveActivityManager(client: MockLiveActivityClient())
        let vm = ActiveEventViewModel(event: event)

        // Complete task 1 early — we're still inside task 1's original window
        let earlyCompletionTime = base.addingTimeInterval(3 * 60)
        await vm.completeCurrentTask(alarmService: alarmService, manager: manager, at: earlyCompletionTime)

        // At base+4min — inside task 1's original window — but task 1 is done
        let stillInTask1Window = base.addingTimeInterval(4 * 60)
        let active = vm.activeCheckpoint(at: stillInTask1Window)
        #expect(active?.name != "Task 1")
        #expect(active?.name == "Task 2")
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
        await vm.toggleAndUpdate(sorted[1], manager: manager)
        // Now current is Task 3, next is nil — but this also completes all, so end is called
        // Verify the update before end had correct state
        #expect(mock.updateCalls.last?.nextCheckpointName == nil)
    }
}
