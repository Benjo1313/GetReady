import SwiftData
import Foundation
import MapKit
import CoreLocation
import Observation

@Observable
@MainActor
final class CreateEventViewModel {
    enum Step: Hashable { case templatePicker, details, questionnaire, taskReview }

    static let travelTaskNames: Set<String> = ["Travel", "Travel to airport"]

    var currentStep: Step = .templatePicker
    var eventName: String = ""
    var arrivalTime: Date = CreateEventViewModel.defaultArrivalTime()
    var destination: String = ""
    var destinationLatitude: Double? = nil
    var destinationLongitude: Double? = nil
    var tasks: [TaskDefinition] = []
    var selectedTemplate: BuiltInTemplates.Entry? = nil
    var travelWarning: String? = nil
    var sharedEventID: UUID? = nil
    var bufferMinutes: Int = 10

    // Time-aware travel & transit state
    var travelPreview: TravelPreview? = nil
    var isLoadingTravelPreview: Bool = false
    var travelEstimate: TravelEstimate? = nil
    var selectedTransitItinerary: TransitItinerary? = nil
    var selectedTransportMode: MKDirectionsTransportType? = nil

    init(
        sharedPrep: SharedPrepConfiguration? = nil,
        customTemplate: Template? = nil,
        builtInTemplate: BuiltInTemplates.Entry? = nil
    ) {
        if let customTemplate {
            apply(customTemplate)
        }

        if let builtInTemplate {
            selectTemplate(builtInTemplate)
        }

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

    var schedulingDeadline: Date {
        arrivalTime.addingTimeInterval(Double(-max(0, bufferMinutes) * 60))
    }

    var totalTaskMinutes: Int {
        tasks.map(\.defaultDurationMinutes).reduce(0, +)
    }

    var estimatedStartTime: Date {
        schedulingDeadline.addingTimeInterval(Double(-totalTaskMinutes * 60))
    }

    /// Rounds `now + 2 hours` up to a clean 5-minute boundary with zero seconds.
    static func defaultArrivalTime(from now: Date = .now, calendar: Calendar = .current) -> Date {
        let base = calendar.date(byAdding: .hour, value: 2, to: now) ?? now
        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: base)
        guard let minute = comps.minute,
              let floored = calendar.date(from: comps) else {
            return base
        }
        let remainder = minute % 5
        let minutesToAdd = remainder == 0 ? 0 : (5 - remainder)
        return calendar.date(byAdding: .minute, value: minutesToAdd, to: floored) ?? base
    }

    /// Adjusts `arrivalTime` by `delta` minutes (snapping seconds to 0) without moving into the past.
    func nudgeArrivalTime(byMinutes delta: Int, now: Date = .now, calendar: Calendar = .current) {
        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: arrivalTime)
        let base = calendar.date(from: comps) ?? arrivalTime
        guard let shifted = calendar.date(byAdding: .minute, value: delta, to: base) else { return }
        let minimum = now.addingTimeInterval(60)
        arrivalTime = max(minimum, shifted)
    }

    func selectTemplate(_ entry: BuiltInTemplates.Entry) {
        if eventName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            eventName = entry.name
        }
        tasks = entry.tasks
        selectedTemplate = entry
        currentStep = .details
    }

    func selectCustomTemplate(_ template: Template) {
        apply(template)
        currentStep = .details
    }

    func saveCurrentTasksAsTemplate(named name: String, in context: ModelContext) throws {
        try PersonalTemplateBuilder.insertTemplate(
            name: name,
            tasks: tasks,
            bufferMinutes: bufferMinutes,
            defaultLocation: destination,
            defaultLatitude: destinationLatitude,
            defaultLongitude: destinationLongitude,
            in: context
        )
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
        let scheduled = ScheduleEngine.schedule(tasks: taskInputs, deadline: schedulingDeadline)

        let trimmedDestination = destination.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasLocation = !trimmedDestination.isEmpty
        let event = Event(
            name: eventName,
            arrivalTime: arrivalTime,
            location: hasLocation ? trimmedDestination : nil,
            latitude: hasLocation ? destinationLatitude : nil,
            longitude: hasLocation ? destinationLongitude : nil,
            sharedEventID: sharedEventID,
            bufferMinutes: bufferMinutes,
            travelSummary: hasLocation ? resolvedTravelSummary : nil,
            travelModeRaw: hasLocation ? resolvedTravelModeRaw : nil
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

    // MARK: - Travel Preview & ETA

    func loadTravelPreview(
        travelService: TravelService,
        coordinate: CLLocationCoordinate2D?
    ) async {
        guard let coordinate else {
            travelPreview = nil
            isLoadingTravelPreview = false
            return
        }

        isLoadingTravelPreview = true
        defer { isLoadingTravelPreview = false }

        let preview = await travelService.preview(to: coordinate, arrivalDate: schedulingDeadline)
        guard !Task.isCancelled else { return }
        travelPreview = preview

        if let selected = selectedTransitItinerary,
           let itineraries = preview.transitEstimate?.transitItineraries,
           !itineraries.contains(where: { $0.id == selected.id }) {
            selectedTransitItinerary = nil
        }
    }

    func selectTransitItinerary(_ itinerary: TransitItinerary) {
        selectedTransitItinerary = itinerary
        selectedTransportMode = .transit
        let requiredMinutes = itinerary.requiredDurationMinutes(forDeadline: schedulingDeadline)

        if let idx = tasks.firstIndex(where: { Self.travelTaskNames.contains($0.name) }) {
            tasks[idx].defaultDurationMinutes = requiredMinutes
        }
    }

    func applyPreviewTravelForDirectReview(
        travelService: TravelService,
        coordinate: CLLocationCoordinate2D?
    ) async {
        guard let coordinate else { return }
        guard let travelIndex = tasks.firstIndex(where: { Self.travelTaskNames.contains($0.name) }) else {
            return
        }

        if let chosenTransit = selectedTransitItinerary {
            tasks[travelIndex].defaultDurationMinutes = chosenTransit.requiredDurationMinutes(forDeadline: schedulingDeadline)
            travelEstimate = travelPreview?.transitEstimate
            travelWarning = nil
            return
        }

        if let previewDriving = travelPreview?.drivingEstimate {
            tasks[travelIndex].defaultDurationMinutes = previewDriving.durationMinutes
            travelEstimate = previewDriving
            selectedTransportMode = .automobile
            travelWarning = nil
            return
        }

        let updated = await applyTravelETA(
            tasks: tasks,
            answers: [],
            travelService: travelService,
            coordinate: coordinate
        )
        tasks = updated
    }

    func applyTravelETA(
        tasks: [TaskDefinition],
        answers: [QuestionAnswer],
        travelService: TravelService,
        coordinate: CLLocationCoordinate2D?
    ) async -> [TaskDefinition] {
        guard let coordinate else {
            travelEstimate = nil
            return tasks
        }

        guard let travelIndex = tasks.firstIndex(where: { Self.travelTaskNames.contains($0.name) }) else {
            return tasks
        }

        let mode = Self.transportMode(from: answers)
        selectedTransportMode = mode

        if mode == .transit,
           let preselected = selectedTransitItinerary,
           let previewTransit = travelPreview?.transitEstimate,
           previewTransit.transitItineraries.contains(where: { $0.id == preselected.id }) {
            var updated = tasks
            updated[travelIndex].defaultDurationMinutes = preselected.requiredDurationMinutes(forDeadline: schedulingDeadline)
            travelEstimate = previewTransit
            travelWarning = nil
            return updated
        }

        do {
            let estimate = try await travelService.estimate(
                to: coordinate,
                mode: mode,
                arrivalDate: schedulingDeadline
            )
            travelEstimate = estimate
            if mode == .transit {
                selectedTransitItinerary = estimate.transitItineraries.first
            } else {
                selectedTransitItinerary = nil
            }
            var updated = tasks
            updated[travelIndex].defaultDurationMinutes = estimate.durationMinutes
            travelWarning = nil
            return updated
        } catch {
            travelEstimate = nil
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

    private var resolvedTravelSummary: String? {
        if let itinerary = selectedTransitItinerary {
            return itinerary.summary
        }
        guard let estimate = travelEstimate else { return nil }
        switch estimate.mode {
        case .automobile:
            return "~\(estimate.durationMinutes) min drive · \(estimate.sourceLabel)"
        case .transit:
            if let departure = estimate.expectedDepartureDate {
                return "Transit · Leave \(departure.formatted(date: .omitted, time: .shortened)) (~\(estimate.durationMinutes) min)"
            }
            return "~\(estimate.durationMinutes) min transit"
        case .walking:
            return "~\(estimate.durationMinutes) min walk"
        default:
            return "~\(estimate.durationMinutes) min travel"
        }
    }

    private var resolvedTravelModeRaw: String? {
        let mode = selectedTransportMode ?? travelEstimate?.mode
        switch mode {
        case .transit: return "transit"
        case .walking: return "walking"
        case .automobile: return "automobile"
        default: return nil
        }
    }

    private func apply(_ template: Template) {
        eventName = template.name
        tasks = template.taskDefinitions.map {
            TaskDefinition(name: $0.name, defaultDurationMinutes: $0.defaultDurationMinutes)
        }
        bufferMinutes = max(0, template.bufferMinutes)
        destination = template.defaultLocation ?? ""
        destinationLatitude = template.defaultLatitude
        destinationLongitude = template.defaultLongitude
        selectedTemplate = nil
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
