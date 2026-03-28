import SwiftData
import Foundation

@Model
final class Template {
    var id: UUID
    var name: String
    var taskDefinitions: [TaskDefinition]

    init(name: String, taskDefinitions: [TaskDefinition] = []) {
        self.id = UUID()
        self.name = name
        self.taskDefinitions = taskDefinitions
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
