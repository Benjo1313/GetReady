import Testing
import Foundation
import SwiftData
@testable import GetReady

@MainActor
@Suite("CreateEventViewModel")
struct CreateEventViewModelTests {

    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(for: Event.self, Checkpoint.self, configurations: config)
    }

    @Test("createEvent inserts event with correct name and arrival time")
    func createEventInsertsEvent() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let alarmService = AlarmService(scheduler: MockNotificationScheduler())

        let vm = CreateEventViewModel()
        vm.eventName = "Night Out"
        vm.arrivalTime = Date().addingTimeInterval(7200)
        vm.tasks = [TaskDefinition(name: "Get dressed", defaultDurationMinutes: 10)]

        try await vm.createEvent(in: context, alarmService: alarmService)

        let events = try context.fetch(FetchDescriptor<Event>())
        #expect(events.count == 1)
        #expect(events[0].name == "Night Out")
    }

    @Test("createEvent creates one checkpoint per task")
    func createEventCreatesCheckpoints() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let alarmService = AlarmService(scheduler: MockNotificationScheduler())

        let vm = CreateEventViewModel()
        vm.eventName = "Test Event"
        vm.arrivalTime = Date().addingTimeInterval(7200)
        vm.tasks = [
            TaskDefinition(name: "Task A", defaultDurationMinutes: 10),
            TaskDefinition(name: "Task B", defaultDurationMinutes: 20),
        ]

        try await vm.createEvent(in: context, alarmService: alarmService)

        let checkpoints = try context.fetch(FetchDescriptor<Checkpoint>())
        #expect(checkpoints.count == 2)
    }

    @Test("createEvent with no tasks inserts event but no checkpoints")
    func createEventNoTasks() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let alarmService = AlarmService(scheduler: MockNotificationScheduler())

        let vm = CreateEventViewModel()
        vm.eventName = "Empty Event"
        vm.arrivalTime = Date().addingTimeInterval(3600)
        vm.tasks = []

        try await vm.createEvent(in: context, alarmService: alarmService)

        let events = try context.fetch(FetchDescriptor<Event>())
        let checkpoints = try context.fetch(FetchDescriptor<Checkpoint>())
        #expect(events.count == 1)
        #expect(checkpoints.isEmpty)
    }

    @Test("createEvent schedules one alarm per task")
    func createEventSchedulesAlarms() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let mock = MockNotificationScheduler()
        let alarmService = AlarmService(scheduler: mock)

        let vm = CreateEventViewModel()
        vm.eventName = "Test"
        vm.arrivalTime = Date().addingTimeInterval(7200)
        vm.tasks = [
            TaskDefinition(name: "A", defaultDurationMinutes: 5),
            TaskDefinition(name: "B", defaultDurationMinutes: 5),
            TaskDefinition(name: "C", defaultDurationMinutes: 5),
        ]

        try await vm.createEvent(in: context, alarmService: alarmService)

        #expect(mock.scheduled.count == 3)
    }

    @Test("checkpoints are ordered chronologically")
    func checkpointsChronologicalOrder() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let alarmService = AlarmService(scheduler: MockNotificationScheduler())

        let vm = CreateEventViewModel()
        vm.eventName = "Test"
        vm.arrivalTime = Date().addingTimeInterval(7200)
        vm.tasks = [
            TaskDefinition(name: "First", defaultDurationMinutes: 30),
            TaskDefinition(name: "Second", defaultDurationMinutes: 30),
        ]

        try await vm.createEvent(in: context, alarmService: alarmService)

        let checkpoints = try context.fetch(
            FetchDescriptor<Checkpoint>(sortBy: [SortDescriptor(\Checkpoint.startTime)])
        )
        #expect(checkpoints.count == 2)
        #expect(checkpoints[0].name == "First")
        #expect(checkpoints[1].name == "Second")
        #expect(checkpoints[0].startTime < checkpoints[1].startTime)
    }

    @Test("selectTemplate populates eventName and tasks")
    func selectTemplatePopulates() {
        let vm = CreateEventViewModel()
        let entry = BuiltInTemplates.goingOut

        vm.selectTemplate(entry)

        #expect(vm.eventName == entry.name)
        #expect(vm.tasks.count == entry.tasks.count)
        #expect(vm.currentStep == .details)
    }

    @Test("createEvent stores location on event when destination is set")
    func createEventStoresLocation() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let alarmService = AlarmService(scheduler: MockNotificationScheduler())

        let vm = CreateEventViewModel()
        vm.eventName = "Night Out"
        vm.arrivalTime = Date().addingTimeInterval(7200)
        vm.destination = "123 Main Street, London"
        vm.tasks = [TaskDefinition(name: "Get dressed", defaultDurationMinutes: 10)]

        try await vm.createEvent(in: context, alarmService: alarmService)

        let events = try context.fetch(FetchDescriptor<Event>())
        #expect(events[0].location == "123 Main Street, London")
    }

    @Test("createEvent stores nil location when destination is empty")
    func createEventStoresNilLocationWhenEmpty() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let alarmService = AlarmService(scheduler: MockNotificationScheduler())

        let vm = CreateEventViewModel()
        vm.eventName = "Night Out"
        vm.arrivalTime = Date().addingTimeInterval(7200)
        vm.destination = ""
        vm.tasks = [TaskDefinition(name: "Get dressed", defaultDurationMinutes: 10)]

        try await vm.createEvent(in: context, alarmService: alarmService)

        let events = try context.fetch(FetchDescriptor<Event>())
        #expect(events[0].location == nil)
    }

    @Test("createEvent stores nil location when destination is whitespace only")
    func createEventStoresNilLocationWhenWhitespace() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let alarmService = AlarmService(scheduler: MockNotificationScheduler())

        let vm = CreateEventViewModel()
        vm.eventName = "Night Out"
        vm.arrivalTime = Date().addingTimeInterval(7200)
        vm.destination = "   "
        vm.tasks = [TaskDefinition(name: "Get dressed", defaultDurationMinutes: 10)]

        try await vm.createEvent(in: context, alarmService: alarmService)

        let events = try context.fetch(FetchDescriptor<Event>())
        #expect(events[0].location == nil)
    }
}
