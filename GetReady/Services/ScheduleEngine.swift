import Foundation

struct TaskInput {
    let name: String
    let durationMinutes: Int
}

struct ScheduledCheckpoint {
    let name: String
    let startTime: Date
    let durationMinutes: Int
}

enum ScheduleEngine {
    /// Reverse-schedules `tasks` (provided in execution order) ending at `deadline`.
    /// Returns checkpoints sorted chronologically (earliest start first).
    static func schedule(tasks: [TaskInput], deadline: Date) -> [ScheduledCheckpoint] {
        guard !tasks.isEmpty else { return [] }

        var checkpoints: [ScheduledCheckpoint] = []
        var cursor = deadline

        for task in tasks.reversed() {
            cursor = cursor.addingTimeInterval(-TimeInterval(task.durationMinutes * 60))
            checkpoints.append(ScheduledCheckpoint(name: task.name, startTime: cursor, durationMinutes: task.durationMinutes))
        }

        return checkpoints.reversed()
    }
}
