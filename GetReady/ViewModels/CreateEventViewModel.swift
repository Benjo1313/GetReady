import SwiftData
import Foundation
import Observation

@Observable
@MainActor
final class CreateEventViewModel {
    enum Step { case templatePicker, details, questionnaire, taskReview }

    var currentStep: Step = .templatePicker
    var eventName: String = ""
    var arrivalTime: Date = Calendar.current.date(byAdding: .hour, value: 2, to: .now) ?? .now
    var destination: String = ""
    var tasks: [TaskDefinition] = []
    var selectedTemplate: BuiltInTemplates.Entry? = nil
    var travelWarning: String? = nil

    var nextStepAfterDetails: Step {
        selectedTemplate != nil ? .questionnaire : .taskReview
    }

    func selectTemplate(_ entry: BuiltInTemplates.Entry) {
        eventName = entry.name
        tasks = entry.tasks
        selectedTemplate = entry
        currentStep = .details
    }

    func createEvent(in context: ModelContext, alarmService: AlarmService) async throws {
        let taskInputs = tasks.map { TaskInput(name: $0.name, durationMinutes: $0.defaultDurationMinutes) }
        let scheduled = ScheduleEngine.schedule(tasks: taskInputs, deadline: arrivalTime)

        let trimmedDestination = destination.trimmingCharacters(in: .whitespacesAndNewlines)
        let event = Event(
            name: eventName,
            arrivalTime: arrivalTime,
            location: trimmedDestination.isEmpty ? nil : trimmedDestination
        )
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
