import SwiftData
import Foundation
import MapKit
import CoreLocation
import Observation

@Observable
@MainActor
final class CreateEventViewModel {
    enum Step: Hashable { case templatePicker, details, questionnaire, taskReview }

    var currentStep: Step = .templatePicker
    var eventName: String = ""
    var arrivalTime: Date = Calendar.current.date(byAdding: .hour, value: 2, to: .now) ?? .now
    var destination: String = ""
    var destinationLatitude: Double? = nil
    var destinationLongitude: Double? = nil
    var tasks: [TaskDefinition] = []
    var selectedTemplate: BuiltInTemplates.Entry? = nil
    var travelWarning: String? = nil
    var sharedEventID: UUID? = nil

    init(sharedPrep: SharedPrepConfiguration? = nil) {
        guard let sharedPrep else { return }

        eventName = sharedPrep.eventName
        arrivalTime = sharedPrep.arrivalTime
        destination = sharedPrep.location ?? ""
        destinationLatitude = sharedPrep.latitude
        destinationLongitude = sharedPrep.longitude
        sharedEventID = sharedPrep.sharedEventID
    }

    var nextStepAfterDetails: Step {
        selectedTemplate != nil ? .questionnaire : .taskReview
    }

    func selectTemplate(_ entry: BuiltInTemplates.Entry) {
        if eventName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            eventName = entry.name
        }
        tasks = entry.tasks
        selectedTemplate = entry
        currentStep = .details
    }

    func createEvent(in context: ModelContext, alarmService: AlarmService) async throws {
        let disabledSettings = TaskExpirationSettings(
            expirationAlertsEnabled: false,
            warningLeadTime: .off,
            useNativeAlarmsWhenSupported: false,
            alertPriority: .normal,
            playSound: true
        )
        try await createEvent(
            in: context,
            alarmService: alarmService,
            expirationScheduler: TaskExpirationScheduler(
                alarmService: alarmService,
                nativeAlarmService: UnavailableNativeAlarmService()
            ),
            expirationSettings: disabledSettings
        )
    }

    func createEvent(
        in context: ModelContext,
        alarmService: AlarmService,
        expirationScheduler: TaskExpirationScheduler,
        expirationSettings: TaskExpirationSettings
    ) async throws {
        let taskInputs = tasks.map { TaskInput(name: $0.name, durationMinutes: $0.defaultDurationMinutes) }
        let scheduled = ScheduleEngine.schedule(tasks: taskInputs, deadline: arrivalTime)

        let trimmedDestination = destination.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasLocation = !trimmedDestination.isEmpty
        let event = Event(
            name: eventName,
            arrivalTime: arrivalTime,
            location: hasLocation ? trimmedDestination : nil,
            latitude: hasLocation ? destinationLatitude : nil,
            longitude: hasLocation ? destinationLongitude : nil,
            sharedEventID: sharedEventID
        )
        context.insert(event)

        for cp in scheduled {
            let checkpoint = Checkpoint(name: cp.name, startTime: cp.startTime, durationMinutes: cp.durationMinutes)
            checkpoint.event = event
            context.insert(checkpoint)
            event.checkpoints.append(checkpoint)
        }

        try context.save()
        try? await alarmService.scheduleAlarms(for: scheduled, eventId: event.id)
        await expirationScheduler.scheduleAlerts(for: scheduled, eventId: event.id, settings: expirationSettings)
    }

    // MARK: - Travel ETA

    func applyTravelETA(
        tasks: [TaskDefinition],
        answers: [QuestionAnswer],
        travelService: TravelService,
        coordinate: CLLocationCoordinate2D?
    ) async -> [TaskDefinition] {
        guard let coordinate else { return tasks }

        let travelTaskNames: Set<String> = ["Travel", "Travel to airport"]
        guard let travelIndex = tasks.firstIndex(where: { travelTaskNames.contains($0.name) }) else {
            return tasks
        }

        let mode = Self.transportMode(from: answers)
        do {
            let minutes = try await travelService.eta(to: coordinate, mode: mode)
            var updated = tasks
            updated[travelIndex].defaultDurationMinutes = minutes
            travelWarning = nil
            return updated
        } catch {
            travelWarning = "Couldn't get live travel time — using estimated duration instead."
            return tasks
        }
    }

    static func transportMode(from answers: [QuestionAnswer]) -> MKDirectionsTransportType {
        guard let answer = answers.first(where: { $0.questionKind == .transport }) else {
            return .automobile
        }

        let label = answer.selectedOptionLabel.lowercased()
        // MapKit has no .cycling transport type; .walking is the closest available fallback.
        // This produces pedestrian-path routing and may underestimate cycling time on longer routes.
        if label.contains("walking") || label.contains("cycling") { return .walking }
        if label.contains("transit") { return .transit }
        return .automobile
    }
}

struct SharedPrepConfiguration: Equatable {
    let sharedEventID: UUID
    let eventName: String
    let arrivalTime: Date
    let location: String?
    let latitude: Double?
    let longitude: Double?
}
