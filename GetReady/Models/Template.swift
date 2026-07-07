import SwiftData
import Foundation

@Model
final class Template {
    var id: UUID
    var name: String
    var taskDefinitions: [TaskDefinition]
    var bufferMinutes: Int = 0
    var defaultLocation: String?
    var defaultLatitude: Double?
    var defaultLongitude: Double?
    var createdAt: Date = Date()

    init(
        name: String,
        taskDefinitions: [TaskDefinition] = [],
        bufferMinutes: Int = 0,
        defaultLocation: String? = nil,
        defaultLatitude: Double? = nil,
        defaultLongitude: Double? = nil,
        createdAt: Date = Date()
    ) {
        self.id = UUID()
        self.name = name
        self.taskDefinitions = taskDefinitions
        self.bufferMinutes = max(0, bufferMinutes)
        self.defaultLocation = defaultLocation
        self.defaultLatitude = defaultLatitude
        self.defaultLongitude = defaultLongitude
        self.createdAt = createdAt
    }
}

struct TaskDefinition: Codable, Identifiable {
    var id: UUID
    var name: String
    var defaultDurationMinutes: Int

    init(name: String, defaultDurationMinutes: Int) {
        self.id = UUID()
        self.name = name
        self.defaultDurationMinutes = defaultDurationMinutes
    }
}
