import Foundation
import SwiftData

enum TemplateEditorError: Error, Equatable, LocalizedError {
    case blankName
    case missingTasks
    case blankTaskName

    var errorDescription: String? {
        switch self {
        case .blankName:
            "Template name is required."
        case .missingTasks:
            "Add at least one task."
        case .blankTaskName:
            "Task names cannot be blank."
        }
    }
}

enum PersonalTemplateBuilder {
    static func normalizedName(_ name: String) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw TemplateEditorError.blankName }
        return trimmed
    }

    static func normalizedTasks(_ tasks: [TaskDefinition]) throws -> [TaskDefinition] {
        let normalized = try tasks.map { task in
            let name = task.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { throw TemplateEditorError.blankTaskName }
            return TaskDefinition(
                name: name,
                defaultDurationMinutes: max(1, task.defaultDurationMinutes)
            )
        }
        guard !normalized.isEmpty else { throw TemplateEditorError.missingTasks }
        return normalized
    }

    static func insertTemplate(
        name: String,
        tasks: [TaskDefinition],
        bufferMinutes: Int,
        defaultLocation: String?,
        defaultLatitude: Double?,
        defaultLongitude: Double?,
        in context: ModelContext
    ) throws {
        let location = normalizedLocation(defaultLocation)
        let template = Template(
            name: try normalizedName(name),
            taskDefinitions: try normalizedTasks(tasks),
            bufferMinutes: max(0, bufferMinutes),
            defaultLocation: location,
            defaultLatitude: location == nil ? nil : defaultLatitude,
            defaultLongitude: location == nil ? nil : defaultLongitude
        )
        context.insert(template)
        try context.save()
    }

    private static func normalizedLocation(_ location: String?) -> String? {
        let trimmed = location?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}

@Observable
@MainActor
final class TemplateEditorViewModel {
    var name = ""
    var bufferMinutes = 10
    var tasks: [TaskDefinition] = [
        TaskDefinition(name: "New task", defaultDurationMinutes: 10),
    ]

    func save(in context: ModelContext) throws {
        try PersonalTemplateBuilder.insertTemplate(
            name: name,
            tasks: tasks,
            bufferMinutes: bufferMinutes,
            defaultLocation: nil,
            defaultLatitude: nil,
            defaultLongitude: nil,
            in: context
        )
    }
}

@Observable
@MainActor
final class SaveEventTemplateViewModel {
    var name: String
    private let event: Event

    init(event: Event) {
        self.event = event
        self.name = "\(event.name) Routine"
    }

    var previewTasks: [TaskDefinition] {
        event.checkpoints
            .sorted { $0.startTime < $1.startTime }
            .map {
                TaskDefinition(
                    name: $0.name,
                    defaultDurationMinutes: $0.durationMinutes
                )
            }
    }

    func save(in context: ModelContext) throws {
        try PersonalTemplateBuilder.insertTemplate(
            name: name,
            tasks: previewTasks,
            bufferMinutes: event.bufferMinutes,
            defaultLocation: event.location,
            defaultLatitude: event.latitude,
            defaultLongitude: event.longitude,
            in: context
        )
    }
}
