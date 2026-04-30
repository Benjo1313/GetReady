import Testing
import Foundation
import UserNotifications
@testable import GetReady

// MARK: - Mock

final class MockNotificationScheduler: NotificationScheduler, @unchecked Sendable {
    var authGranted = true
    private(set) var scheduled: [UNNotificationRequest] = []
    private(set) var cancelled: [String] = []

    func requestAuthorization() async throws -> Bool { authGranted }

    func schedule(_ request: UNNotificationRequest) async throws {
        scheduled.append(request)
    }

    func cancel(identifiers: [String]) async {
        cancelled.append(contentsOf: identifiers)
    }
}

// MARK: - Tests

@Suite("AlarmService")
struct AlarmServiceTests {

    private func futureCheckpoints(count: Int) -> [ScheduledCheckpoint] {
        (0..<count).map { i in
            ScheduledCheckpoint(
                name: "Task \(i)",
                startTime: Date().addingTimeInterval(TimeInterval((i + 1) * 3600)),
                durationMinutes: 10
            )
        }
    }

    @Test("schedules one notification per checkpoint")
    func schedulesOneNotificationPerCheckpoint() async throws {
        let mock = MockNotificationScheduler()
        let service = AlarmService(scheduler: mock)
        let checkpoints = futureCheckpoints(count: 3)

        try await service.scheduleAlarms(for: checkpoints, eventId: UUID())

        #expect(mock.scheduled.count == 3)
    }

    @Test("notification identifier is prefixed with event id")
    func notificationIdentifierPrefixed() async throws {
        let mock = MockNotificationScheduler()
        let service = AlarmService(scheduler: mock)
        let eventId = UUID()
        let checkpoints = futureCheckpoints(count: 1)

        try await service.scheduleAlarms(for: checkpoints, eventId: eventId)

        #expect(mock.scheduled[0].identifier == "\(eventId.uuidString)-0-start")
    }

    @Test("notification trigger time matches checkpoint start time")
    func notificationTriggerTime() async throws {
        let mock = MockNotificationScheduler()
        let service = AlarmService(scheduler: mock)
        let futureTime = Date().addingTimeInterval(7200)
        let checkpoints = [ScheduledCheckpoint(name: "Get dressed", startTime: futureTime, durationMinutes: 10)]

        try await service.scheduleAlarms(for: checkpoints, eventId: UUID())

        let trigger = mock.scheduled[0].trigger as? UNCalendarNotificationTrigger
        #expect(trigger != nil)
        let triggerDate = trigger.flatMap {
            Calendar.current.date(from: $0.dateComponents)
        }
        // Allow 1s tolerance for calendar component rounding
        #expect(abs(triggerDate!.timeIntervalSince(futureTime)) < 1)
    }

    @Test("cancels all notifications for a given event")
    func cancelsEventNotifications() async throws {
        let mock = MockNotificationScheduler()
        let service = AlarmService(scheduler: mock)
        let eventId = UUID()
        let checkpoints = futureCheckpoints(count: 2)

        try await service.scheduleAlarms(for: checkpoints, eventId: eventId)
        await service.cancelAlarms(for: eventId)

        #expect(mock.cancelled.count == 2)
        #expect(mock.cancelled.allSatisfy { $0.hasPrefix(eventId.uuidString) })
    }

    @Test("schedules no notifications for empty checkpoint list")
    func emptyCheckpoints() async throws {
        let mock = MockNotificationScheduler()
        let service = AlarmService(scheduler: mock)

        try await service.scheduleAlarms(for: [], eventId: UUID())

        #expect(mock.scheduled.isEmpty)
    }

    @Test("cancelAllAlarms cancels correct identifiers without in-memory state")
    func cancelAllAlarmsWithCount() async throws {
        let mock = MockNotificationScheduler()
        let service = AlarmService(scheduler: mock)
        let eventId = UUID()

        // No scheduleAlarms called first — simulates app relaunch with empty in-memory dict
        await service.cancelAllAlarms(forEventId: eventId, checkpointCount: 3)

        #expect(mock.cancelled.count == 3)
        #expect(mock.cancelled[0] == "\(eventId.uuidString)-0-start")
        #expect(mock.cancelled[1] == "\(eventId.uuidString)-1-start")
        #expect(mock.cancelled[2] == "\(eventId.uuidString)-2-start")
    }

    @Test("cancelAlarm cancels only the checkpoint at the given index")
    func cancelAlarmAtIndex() async throws {
        let mock = MockNotificationScheduler()
        let service = AlarmService(scheduler: mock)
        let eventId = UUID()

        await service.cancelAlarm(forEventId: eventId, checkpointIndex: 2)

        #expect(mock.cancelled == ["\(eventId.uuidString)-2-start"])
    }

    @Test("scheduleNotification uses time sensitive interruption for high priority")
    func scheduleNotificationUsesPriorityAndSound() async throws {
        let mock = MockNotificationScheduler()
        let service = AlarmService(scheduler: mock)
        let date = Date().addingTimeInterval(600)

        try await service.scheduleNotification(
            identifier: "event-warning",
            title: "GetReady",
            body: "Task ending soon",
            at: date,
            priority: .high,
            soundEnabled: false
        )

        let content = mock.scheduled[0].content
        #expect(content.interruptionLevel == .timeSensitive)
        #expect(content.sound == nil)
    }
}
