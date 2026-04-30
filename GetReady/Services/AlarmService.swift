import Foundation
import UserNotifications

protocol NotificationScheduler: Sendable {
    func requestAuthorization() async throws -> Bool
    func schedule(_ request: UNNotificationRequest) async throws
    func cancel(identifiers: [String]) async
}

final class LiveNotificationScheduler: NotificationScheduler {
    func requestAuthorization() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }

    func schedule(_ request: UNNotificationRequest) async throws {
        try await UNUserNotificationCenter.current().add(request)
    }

    func cancel(identifiers: [String]) async {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
    }
}

actor AlarmService {
    private let scheduler: any NotificationScheduler
    private var scheduledIdentifiers: [UUID: [String]] = [:]

    init(scheduler: any NotificationScheduler = LiveNotificationScheduler()) {
        self.scheduler = scheduler
    }

    /// Schedules a local notification for each checkpoint.
    func scheduleAlarms(for checkpoints: [ScheduledCheckpoint], eventId: UUID) async throws {
        var identifiers: [String] = []

        for (index, checkpoint) in checkpoints.enumerated() {
            let identifier = "\(eventId.uuidString)-\(index)-start"
            identifiers.append(identifier)
            try await scheduleNotification(
                identifier: identifier,
                title: "GetReady",
                body: checkpoint.name,
                at: checkpoint.startTime,
                priority: .normal,
                soundEnabled: true
            )
        }

        scheduledIdentifiers[eventId] = identifiers
    }

    func scheduleNotification(
        identifier: String,
        title: String,
        body: String,
        at date: Date,
        priority: ExpirationAlertPriority,
        soundEnabled: Bool
    ) async throws {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = soundEnabled ? .default : nil
        if priority == .high {
            content.interruptionLevel = .timeSensitive
        }

        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: date
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        try await scheduler.schedule(request)
    }

    /// Cancels all pending notifications for the given event.
    func cancelAlarms(for eventId: UUID) async {
        let identifiers = scheduledIdentifiers[eventId, default: []]
        await scheduler.cancel(identifiers: identifiers)
        scheduledIdentifiers.removeValue(forKey: eventId)
    }

    /// Cancels all alarms for an event by reconstructing identifiers from the checkpoint count.
    /// Safe to call even when the in-memory dictionary is empty (e.g. after app relaunch).
    func cancelAllAlarms(forEventId eventId: UUID, checkpointCount: Int) async {
        let identifiers = (0..<checkpointCount).map { "\(eventId.uuidString)-\($0)-start" }
        await scheduler.cancel(identifiers: identifiers)
        scheduledIdentifiers.removeValue(forKey: eventId)
    }

    /// Cancels the alarm for a single checkpoint by its sorted index.
    func cancelAlarm(forEventId eventId: UUID, checkpointIndex: Int) async {
        let identifier = "\(eventId.uuidString)-\(checkpointIndex)-start"
        await scheduler.cancel(identifiers: [identifier])
    }

    func cancelNotifications(with identifiers: [String]) async {
        await scheduler.cancel(identifiers: identifiers)
    }
}
