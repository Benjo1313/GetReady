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
