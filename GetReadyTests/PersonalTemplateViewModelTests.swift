import Foundation
import SwiftData
import Testing
@testable import GetReady

@MainActor
@Suite("Personal template view models")
struct PersonalTemplateViewModelTests {
    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(for: Event.self, Checkpoint.self, Template.self, configurations: config)
    }

    @Test("template editor saves trimmed custom template with buffer")
    func templateEditorSavesCustomTemplate() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let vm = TemplateEditorViewModel()
        vm.name = "  Gym Morning  "
        vm.bufferMinutes = 15
        vm.tasks = [
            TaskDefinition(name: " Pack bag ", defaultDurationMinutes: 5),
            TaskDefinition(name: "Drive", defaultDurationMinutes: 20),
        ]

        try vm.save(in: context)

        let templates = try context.fetch(FetchDescriptor<Template>())
        #expect(templates.count == 1)
        #expect(templates[0].name == "Gym Morning")
        #expect(templates[0].bufferMinutes == 15)
        #expect(templates[0].taskDefinitions.map(\.name) == ["Pack bag", "Drive"])
        #expect(templates[0].taskDefinitions.map(\.defaultDurationMinutes) == [5, 20])
    }

    @Test("template editor rejects blank name and empty tasks")
    func templateEditorValidatesRequiredInput() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let vm = TemplateEditorViewModel()

        #expect(throws: TemplateEditorError.blankName) {
            try vm.save(in: context)
        }

        vm.name = "Work"
        vm.tasks = []
        #expect(throws: TemplateEditorError.missingTasks) {
            try vm.save(in: context)
        }
    }

    @Test("event template saver captures chronological checkpoints")
    func eventTemplateSaverCapturesEventCheckpoints() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let arrivalTime = Date(timeIntervalSince1970: 1_900_000_000)
        let event = Event(
            name: "Date Night",
            arrivalTime: arrivalTime,
            location: "North Star Cafe",
            latitude: 41.0,
            longitude: -87.0,
            bufferMinutes: 10
        )
        let first = Checkpoint(
            name: "Shower",
            startTime: arrivalTime.addingTimeInterval(-1_800),
            durationMinutes: 20
        )
        let second = Checkpoint(
            name: "Travel",
            startTime: arrivalTime.addingTimeInterval(-600),
            durationMinutes: 10
        )
        first.event = event
        second.event = event
        event.checkpoints = [second, first]
        context.insert(event)
        context.insert(first)
        context.insert(second)

        let vm = SaveEventTemplateViewModel(event: event)
        vm.name = " Date Night Routine "
        try vm.save(in: context)

        let templates = try context.fetch(FetchDescriptor<Template>())
        #expect(templates.count == 1)
        #expect(templates[0].name == "Date Night Routine")
        #expect(templates[0].bufferMinutes == 10)
        #expect(templates[0].defaultLocation == "North Star Cafe")
        #expect(templates[0].taskDefinitions.map(\.name) == ["Shower", "Travel"])
    }
}
