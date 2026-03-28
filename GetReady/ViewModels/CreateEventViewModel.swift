import SwiftData
import Foundation
import Observation

@Observable
@MainActor
final class CreateEventViewModel {
    enum Step { case templatePicker, details, taskReview }

    var currentStep: Step = .templatePicker
    var eventName: String = ""
    var arrivalTime: Date = Calendar.current.date(byAdding: .hour, value: 2, to: .now) ?? .now
    var tasks: [TaskDefinition] = []

    func selectTemplate(_ entry: BuiltInTemplates.Entry) {
        eventName = entry.name
        tasks = entry.tasks
        currentStep = .details
    }

    func createEvent(in context: ModelContext, alarmService: AlarmService) async throws {
        let taskInputs = tasks.map { TaskInput(name: $0.name, durationMinutes: $0.defaultDurationMinutes) }
        let scheduled = ScheduleEngine.schedule(tasks: taskInputs, deadline: arrivalTime)

        let event = Event(name: eventName, arrivalTime: arrivalTime)
        context.insert(event)

        for cp in scheduled {
            let checkpoint = Checkpoint(name: cp.name, startTime: cp.startTime, durationMinutes: cp.durationMinutes)
            checkpoint.event = event
            context.insert(checkpoint)
            event.checkpoints.append(checkpoint)
        }

        try await alarmService.scheduleAlarms(for: scheduled, eventId: event.id)
    }
}
