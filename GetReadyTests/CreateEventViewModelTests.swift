import Testing
import Foundation
import MapKit
import CoreLocation
import SwiftData
import UserNotifications
@testable import GetReady

private final class ThrowingNotificationScheduler: NotificationScheduler, @unchecked Sendable {
    func requestAuthorization() async throws -> Bool { true }
    func schedule(_ request: UNNotificationRequest) async throws {
        throw URLError(.unknown) // Simulates "not authorized" from UNUserNotificationCenter
    }
    func cancel(identifiers: [String]) async {}
}

@MainActor
@Suite("CreateEventViewModel")
struct CreateEventViewModelTests {

    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(for: Event.self, Checkpoint.self, Template.self, configurations: config)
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

    @Test("createEvent schedules warning and expiration alerts when enabled")
    func createEventSchedulesExpirationAlerts() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let mock = MockNotificationScheduler()
        let alarmService = AlarmService(scheduler: mock)
        let expirationScheduler = TaskExpirationScheduler(
            alarmService: alarmService,
            nativeAlarmService: UnavailableNativeAlarmService()
        )

        let vm = CreateEventViewModel()
        vm.eventName = "Test"
        vm.arrivalTime = Date().addingTimeInterval(7200)
        vm.tasks = [TaskDefinition(name: "A", defaultDurationMinutes: 10)]

        let settings = TaskExpirationSettings(
            expirationAlertsEnabled: true,
            warningLeadTime: .threeMinutes,
            useNativeAlarmsWhenSupported: true,
            alertPriority: .high,
            playSound: true
        )

        try await vm.createEvent(
            in: context,
            alarmService: alarmService,
            expirationScheduler: expirationScheduler,
            expirationSettings: settings
        )

        #expect(mock.scheduled.count == 3)
        #expect(mock.scheduled.contains { $0.identifier.hasSuffix("-start") })
        #expect(mock.scheduled.contains { $0.identifier.hasSuffix("-warning") })
        #expect(mock.scheduled.contains { $0.identifier.hasSuffix("-expiration") })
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

    @Test("shared prep configuration pre-fills event details and preserves shared name")
    func sharedPrepConfigurationPrefillsDetails() {
        let sharedEventID = UUID()
        let arrivalTime = Date().addingTimeInterval(5400)
        let vm = CreateEventViewModel(sharedPrep: SharedPrepConfiguration(
            sharedEventID: sharedEventID,
            eventName: "Invite Dinner prep",
            arrivalTime: arrivalTime,
            location: "North Star Cafe",
            latitude: 41.0,
            longitude: -87.0
        ))

        vm.selectTemplate(BuiltInTemplates.goingOut)

        #expect(vm.sharedEventID == sharedEventID)
        #expect(vm.eventName == "Invite Dinner prep")
        #expect(vm.arrivalTime == arrivalTime)
        #expect(vm.destination == "North Star Cafe")
        #expect(vm.destinationLatitude == 41.0)
        #expect(vm.destinationLongitude == -87.0)
        #expect(vm.tasks.count == BuiltInTemplates.goingOut.tasks.count)
    }

    @Test("shared prep event stores sharedEventID")
    func sharedPrepEventStoresSharedEventID() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let alarmService = AlarmService(scheduler: MockNotificationScheduler())
        let sharedEventID = UUID()

        let vm = CreateEventViewModel(sharedPrep: SharedPrepConfiguration(
            sharedEventID: sharedEventID,
            eventName: "Invite Dinner prep",
            arrivalTime: Date().addingTimeInterval(7200),
            location: "North Star Cafe",
            latitude: nil,
            longitude: nil
        ))
        vm.tasks = [TaskDefinition(name: "Get dressed", defaultDurationMinutes: 10)]

        try await vm.createEvent(in: context, alarmService: alarmService)

        let events = try context.fetch(FetchDescriptor<Event>())
        #expect(events.count == 1)
        #expect(events[0].sharedEventID == sharedEventID)
        #expect(events[0].location == "North Star Cafe")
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

    @Test("createEvent stores buffer and schedules checkpoints before buffered deadline")
    func createEventAppliesArrivalBuffer() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let alarmService = AlarmService(scheduler: MockNotificationScheduler())
        let arrivalTime = Date(timeIntervalSince1970: 1_900_000_000)

        let vm = CreateEventViewModel()
        vm.eventName = "Dinner"
        vm.arrivalTime = arrivalTime
        vm.bufferMinutes = 10
        vm.tasks = [
            TaskDefinition(name: "Get ready", defaultDurationMinutes: 20),
            TaskDefinition(name: "Travel", defaultDurationMinutes: 15),
        ]

        try await vm.createEvent(in: context, alarmService: alarmService)

        let events = try context.fetch(FetchDescriptor<Event>())
        let checkpoints = try context.fetch(
            FetchDescriptor<Checkpoint>(sortBy: [SortDescriptor(\Checkpoint.startTime)])
        )
        #expect(events.count == 1)
        #expect(events[0].arrivalTime == arrivalTime)
        #expect(events[0].bufferMinutes == 10)
        #expect(checkpoints.map(\.name) == ["Get ready", "Travel"])
        #expect(checkpoints[0].startTime == arrivalTime.addingTimeInterval(-45 * 60))
        #expect(checkpoints[1].startTime == arrivalTime.addingTimeInterval(-25 * 60))
    }

    @Test("selectCustomTemplate pre-fills event from saved template")
    func selectCustomTemplatePrefillsEvent() {
        let template = Template(
            name: "Work Morning",
            taskDefinitions: [
                TaskDefinition(name: "Shower", defaultDurationMinutes: 15),
                TaskDefinition(name: "Pack bag", defaultDurationMinutes: 5),
            ],
            bufferMinutes: 12,
            defaultLocation: "Office",
            defaultLatitude: 41.0,
            defaultLongitude: -87.0
        )
        let vm = CreateEventViewModel()

        vm.selectCustomTemplate(template)

        #expect(vm.eventName == "Work Morning")
        #expect(vm.selectedTemplate == nil)
        #expect(vm.tasks.map(\.name) == ["Shower", "Pack bag"])
        #expect(vm.bufferMinutes == 12)
        #expect(vm.destination == "Office")
        #expect(vm.destinationLatitude == 41.0)
        #expect(vm.destinationLongitude == -87.0)
        #expect(vm.currentStep == .details)
    }

    @Test("saveCurrentTasksAsTemplate persists a reusable personal template")
    func saveCurrentTasksAsTemplate() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let vm = CreateEventViewModel()
        vm.tasks = [
            TaskDefinition(name: "Shower", defaultDurationMinutes: 15),
            TaskDefinition(name: "Travel", defaultDurationMinutes: 20),
        ]
        vm.bufferMinutes = 8
        vm.destination = "North Star Cafe"
        vm.destinationLatitude = 42.0
        vm.destinationLongitude = -88.0

        try vm.saveCurrentTasksAsTemplate(named: " Date Night ", in: context)

        let templates = try context.fetch(FetchDescriptor<Template>())
        #expect(templates.count == 1)
        #expect(templates[0].name == "Date Night")
        #expect(templates[0].taskDefinitions.map(\.name) == ["Shower", "Travel"])
        #expect(templates[0].bufferMinutes == 8)
        #expect(templates[0].defaultLocation == "North Star Cafe")
        #expect(templates[0].defaultLatitude == 42.0)
        #expect(templates[0].defaultLongitude == -88.0)
    }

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
        let coordinate = CLLocationCoordinate2D(latitude: 40.6413, longitude: -73.7781)

        let result = await vm.applyTravelETA(tasks: tasks, answers: [], travelService: service, coordinate: coordinate)

        #expect(result[0].defaultDurationMinutes == 20) // unchanged — fell back to AI estimate
        #expect(vm.travelWarning != nil)
    }

    @Test("applyTravelETA clears travelWarning on subsequent successful call")
    func applyETAClearsWarningOnSuccess() async {
        let vm = CreateEventViewModel()
        let tasks = [TaskDefinition(name: "Travel", defaultDurationMinutes: 20)]
        let coordinate = CLLocationCoordinate2D(latitude: 40.6413, longitude: -73.7781)

        // First call fails — sets travelWarning
        let failService = TravelService(client: MockTravelClient(stubbedMinutes: 0, stubbedError: TravelServiceError.noRouteFound))
        _ = await vm.applyTravelETA(tasks: tasks, answers: [], travelService: failService, coordinate: coordinate)
        #expect(vm.travelWarning != nil)

        // Second call succeeds — travelWarning should be cleared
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
            selectedOptionLabel: "Driving",
            questionKind: .transport
        )]
        let client = MockTravelClient(stubbedMinutes: 30)
        let service = TravelService(client: client)
        let coordinate = CLLocationCoordinate2D(latitude: 40.6413, longitude: -73.7781)

        _ = await vm.applyTravelETA(tasks: tasks, answers: answers, travelService: service, coordinate: coordinate)

        #expect(client.capturedModes == [.automobile])
        #expect(client.capturedCoordinates.count == 1)
        #expect(client.capturedCoordinates[0].latitude == coordinate.latitude)
        #expect(client.capturedCoordinates[0].longitude == coordinate.longitude)
    }

    @Test("applyTravelETA passes transit mode for Public transit answer")
    func applyETAPassesTransitMode() async {
        let vm = CreateEventViewModel()
        let tasks = [TaskDefinition(name: "Travel", defaultDurationMinutes: 20)]
        let answers = [QuestionAnswer(
            questionID: UUID(),
            questionText: "How are you commuting?",
            selectedOptionLabel: "Public transit",
            questionKind: .transport
        )]
        let client = MockTravelClient(stubbedMinutes: 30)
        let service = TravelService(
            client: client,
            transitClient: UnavailableTransitRoutingClient(),
            locationClient: MockCurrentLocationClient(coordinate: nil)
        )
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
            selectedOptionLabel: "Walking",
            questionKind: .transport
        )]
        let client = MockTravelClient(stubbedMinutes: 30)
        let service = TravelService(client: client)
        let coordinate = CLLocationCoordinate2D(latitude: 40.6413, longitude: -73.7781)

        _ = await vm.applyTravelETA(tasks: tasks, answers: answers, travelService: service, coordinate: coordinate)

        #expect(client.capturedModes == [.walking])
    }

    // MARK: - transportMode

    @Test("transportMode returns automobile for Driving answer")
    func transportModeDriving() {
        let answers = [QuestionAnswer(
            questionID: UUID(),
            questionText: "How are you getting there?",
            selectedOptionLabel: "Driving",
            questionKind: .transport
        )]
        #expect(CreateEventViewModel.transportMode(from: answers) == .automobile)
    }

    @Test("transportMode returns automobile for Rideshare answer")
    func transportModeRideshare() {
        let answers = [QuestionAnswer(
            questionID: UUID(),
            questionText: "How are you getting there?",
            selectedOptionLabel: "Rideshare",
            questionKind: .transport
        )]
        #expect(CreateEventViewModel.transportMode(from: answers) == .automobile)
    }

    @Test("transportMode returns automobile for dropped-off answer")
    func transportModeDroppedOff() {
        let answers = [QuestionAnswer(
            questionID: UUID(),
            questionText: "How are you getting to the airport?",
            selectedOptionLabel: "Driving / being dropped off",
            questionKind: .transport
        )]
        #expect(CreateEventViewModel.transportMode(from: answers) == .automobile)
    }

    @Test("transportMode returns walking for Walking answer")
    func transportModeWalking() {
        let answers = [QuestionAnswer(
            questionID: UUID(),
            questionText: "How are you getting there?",
            selectedOptionLabel: "Walking",
            questionKind: .transport
        )]
        #expect(CreateEventViewModel.transportMode(from: answers) == .walking)
    }

    @Test("transportMode returns walking for cycling answer")
    func transportModeCycling() {
        let answers = [QuestionAnswer(
            questionID: UUID(),
            questionText: "How are you commuting?",
            selectedOptionLabel: "Walking or cycling",
            questionKind: .transport
        )]
        #expect(CreateEventViewModel.transportMode(from: answers) == .walking)
    }

    @Test("transportMode returns transit for Public transit answer")
    func transportModeTransit() {
        let answers = [QuestionAnswer(
            questionID: UUID(),
            questionText: "How are you commuting?",
            selectedOptionLabel: "Public transit",
            questionKind: .transport
        )]
        #expect(CreateEventViewModel.transportMode(from: answers) == .transit)
    }

    @Test("transportMode defaults to automobile when no travel question answered")
    func transportModeDefault() {
        let answers = [QuestionAnswer(
            questionID: UUID(),
            questionText: "Will you shower?",
            selectedOptionLabel: "Yes",
            questionKind: .grooming
        )]
        #expect(CreateEventViewModel.transportMode(from: answers) == .automobile)
    }

    @Test("transportMode matches by questionKind, not question text")
    func transportModeMatchesByKind() {
        // A transport question with completely different wording still works
        let answers = [QuestionAnswer(
            questionID: UUID(),
            questionText: "Pick your ride, homie",
            selectedOptionLabel: "Public transit",
            questionKind: .transport
        )]
        #expect(CreateEventViewModel.transportMode(from: answers) == .transit)
    }

    @Test("transportMode ignores non-transport questions even if text contains travel keywords")
    func transportModeIgnoresNonTransportKind() {
        let answers = [QuestionAnswer(
            questionID: UUID(),
            questionText: "How are you getting there?",
            selectedOptionLabel: "Walking",
            questionKind: .grooming  // wrong kind — should be ignored
        )]
        #expect(CreateEventViewModel.transportMode(from: answers) == .automobile)
    }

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

    @Test("createEvent saves event even when alarm scheduling fails")
    func createEventSucceedsWhenAlarmsFail() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let alarmService = AlarmService(scheduler: ThrowingNotificationScheduler())

        let vm = CreateEventViewModel()
        vm.eventName = "Night Out"
        vm.arrivalTime = Date().addingTimeInterval(7200)
        vm.tasks = [TaskDefinition(name: "Get dressed", defaultDurationMinutes: 10)]

        // Should not throw even though alarm scheduling fails
        try await vm.createEvent(in: context, alarmService: alarmService)

        let events = try context.fetch(FetchDescriptor<Event>())
        #expect(events.count == 1)
        #expect(events[0].name == "Night Out")
    }

    @Test("defaultArrivalTime rounds up to clean 5-minute mark with zero seconds")
    func defaultArrivalTimeRoundsToFiveMinutes() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 19, minute: 53, second: 42))!

        let result = CreateEventViewModel.defaultArrivalTime(from: now, calendar: calendar)
        let comps = calendar.dateComponents([.hour, .minute, .second], from: result)

        #expect(comps.hour == 21)
        #expect(comps.minute == 55)
        #expect(comps.second == 0)
    }

    @Test("nudgeArrivalTime adjusts by 5-minute increments and prevents moving into the past")
    func nudgeArrivalTimeAdjustsAndClamps() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 10, minute: 0, second: 0))!

        let vm = CreateEventViewModel()
        vm.arrivalTime = calendar.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 10, minute: 10, second: 0))!

        vm.nudgeArrivalTime(byMinutes: 5, now: now, calendar: calendar)
        #expect(calendar.component(.minute, from: vm.arrivalTime) == 15)

        vm.nudgeArrivalTime(byMinutes: -30, now: now, calendar: calendar)
        #expect(vm.arrivalTime >= now.addingTimeInterval(60))
    }

    @Test("applyTravelETA passes schedulingDeadline (arrivalTime minus buffer) to TravelService")
    func applyTravelETAPassesSchedulingDeadline() async {
        let arrival = Date(timeIntervalSince1970: 1_900_000_000)
        let vm = CreateEventViewModel()
        vm.arrivalTime = arrival
        vm.bufferMinutes = 10
        let tasks = [TaskDefinition(name: "Travel", defaultDurationMinutes: 20)]

        let client = MockTravelClient(stubbedMinutes: 33)
        let service = TravelService(
            client: client,
            transitClient: UnavailableTransitRoutingClient(),
            locationClient: MockCurrentLocationClient(coordinate: nil)
        )
        let coordinate = CLLocationCoordinate2D(latitude: 41.8827, longitude: -87.6233)

        let updated = await vm.applyTravelETA(tasks: tasks, answers: [], travelService: service, coordinate: coordinate)

        #expect(updated[0].defaultDurationMinutes == 33)
        #expect(client.capturedArrivalDates == [arrival.addingTimeInterval(-10 * 60)])
    }

    @Test("selectTransitItinerary updates Travel duration to catch scheduled departure and persists travelSummary")
    func selectTransitItineraryUpdatesTravelAndPersistsSummary() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let alarmService = AlarmService(scheduler: MockNotificationScheduler())

        let arrival = Date(timeIntervalSince1970: 1_900_000_000)
        let vm = CreateEventViewModel()
        vm.eventName = "Work"
        vm.arrivalTime = arrival
        vm.bufferMinutes = 10
        vm.destination = "Willis Tower, Chicago, IL"
        vm.destinationLatitude = 41.8789
        vm.destinationLongitude = -87.6359
        vm.tasks = [
            TaskDefinition(name: "Get dressed", defaultDurationMinutes: 10),
            TaskDefinition(name: "Travel", defaultDurationMinutes: 20),
        ]

        let deadline = vm.schedulingDeadline
        let itinerary = TransitItinerary(
            id: "cta-9",
            startTime: deadline.addingTimeInterval(-32 * 60),
            endTime: deadline.addingTimeInterval(-6 * 60),
            durationMinutes: 26,
            legs: [
                TransitLeg(
                    id: "leg-1",
                    mode: .bus,
                    agencyName: "Chicago Transit Authority",
                    routeShortName: "9",
                    routeLongName: "Ashland",
                    routeColorHex: "414145",
                    routeTextColorHex: "ffffff",
                    headsign: "95th",
                    fromName: "Ashland & North Ave",
                    toName: "Ashland & Adams",
                    startTime: deadline.addingTimeInterval(-30 * 60),
                    endTime: deadline.addingTimeInterval(-8 * 60),
                    isRealTime: false
                )
            ]
        )

        vm.selectTransitItinerary(itinerary)

        #expect(vm.tasks[1].defaultDurationMinutes == 32)

        try await vm.createEvent(in: context, alarmService: alarmService)

        let events = try context.fetch(FetchDescriptor<Event>())
        #expect(events.count == 1)
        #expect(events[0].travelModeRaw == "transit")
        #expect(events[0].travelSummary?.contains("CTA Bus #9 · Ashland") == true)
    }
}
