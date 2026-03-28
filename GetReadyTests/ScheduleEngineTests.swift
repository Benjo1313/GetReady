import Testing
import Foundation
@testable import GetReady

@Suite("ScheduleEngine")
struct ScheduleEngineTests {

    // Builds a Date at a specific hour/minute on today's date to avoid calendar edge cases.
    private func time(hour: Int, minute: Int) -> Date {
        var components = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        components.hour = hour
        components.minute = minute
        components.second = 0
        return Calendar.current.date(from: components)!
    }

    @Test("returns empty array when no tasks provided")
    func noTasks() {
        let result = ScheduleEngine.schedule(tasks: [], deadline: time(hour: 8, minute: 0))
        #expect(result.isEmpty)
    }

    @Test("schedules a single task ending exactly at deadline")
    func singleTask() {
        let deadline = time(hour: 8, minute: 0)
        let tasks = [TaskInput(name: "Get dressed", durationMinutes: 10)]

        let result = ScheduleEngine.schedule(tasks: tasks, deadline: deadline)

        #expect(result.count == 1)
        #expect(result[0].name == "Get dressed")
        #expect(result[0].durationMinutes == 10)
        #expect(result[0].startTime == time(hour: 7, minute: 50))
    }

    @Test("schedules multiple tasks in reverse order from deadline")
    func multipleTasks() {
        let deadline = time(hour: 8, minute: 0)
        // Tasks provided in execution order (first to last)
        let tasks = [
            TaskInput(name: "Eat breakfast", durationMinutes: 20),
            TaskInput(name: "Shower", durationMinutes: 15),
            TaskInput(name: "Get dressed", durationMinutes: 10),
        ]

        let result = ScheduleEngine.schedule(tasks: tasks, deadline: deadline)

        // Returned in chronological order (earliest start first)
        #expect(result.count == 3)
        #expect(result[0].name == "Eat breakfast")
        #expect(result[0].startTime == time(hour: 7, minute: 15))
        #expect(result[1].name == "Shower")
        #expect(result[1].startTime == time(hour: 7, minute: 35))
        #expect(result[2].name == "Get dressed")
        #expect(result[2].startTime == time(hour: 7, minute: 50))
    }

    @Test("adjacent checkpoints do not overlap")
    func noOverlap() {
        let deadline = time(hour: 9, minute: 0)
        let tasks = [
            TaskInput(name: "Task A", durationMinutes: 30),
            TaskInput(name: "Task B", durationMinutes: 30),
        ]

        let result = ScheduleEngine.schedule(tasks: tasks, deadline: deadline)

        #expect(result.count == 2)
        let taskAEnd = result[0].startTime.addingTimeInterval(TimeInterval(result[0].durationMinutes * 60))
        #expect(taskAEnd == result[1].startTime)
    }

    @Test("last task ends exactly at the deadline")
    func lastTaskEndsAtDeadline() {
        let deadline = time(hour: 8, minute: 0)
        let tasks = [TaskInput(name: "Final task", durationMinutes: 5)]

        let result = ScheduleEngine.schedule(tasks: tasks, deadline: deadline)

        let lastEnd = result.last!.startTime.addingTimeInterval(TimeInterval(result.last!.durationMinutes * 60))
        #expect(lastEnd == deadline)
    }

    @Test("preserves task name and duration in output")
    func preservesMetadata() {
        let tasks = [TaskInput(name: "Yoga", durationMinutes: 45)]
        let result = ScheduleEngine.schedule(tasks: tasks, deadline: time(hour: 7, minute: 0))

        #expect(result[0].name == "Yoga")
        #expect(result[0].durationMinutes == 45)
    }
}
