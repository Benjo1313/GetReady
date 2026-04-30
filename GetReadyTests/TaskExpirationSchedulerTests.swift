import Testing
import Foundation
@testable import GetReady

@Suite("TaskExpirationScheduler")
struct TaskExpirationSchedulerTests {

    @Test("planner emits warning and expiration for future checkpoint")
    func plannerEmitsWarningAndExpiration() {
        let start = Date(timeIntervalSince1970: 1_000)
        let checkpoint = ScheduledCheckpoint(name: "Dress", startTime: start, durationMinutes: 10)
        let settings = TaskExpirationSettings(
            expirationAlertsEnabled: true,
            warningLeadTime: .threeMinutes,
            useNativeAlarmsWhenSupported: false,
            alertPriority: .high,
            playSound: true
        )

        let alerts = TaskExpirationScheduler.plannedAlerts(
            for: [checkpoint],
            eventId: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            settings: settings,
            nativeAlarmIsAvailable: false,
            nativeAlarmIsAuthorized: false,
            now: Date(timeIntervalSince1970: 500)
        )

        #expect(alerts.count == 2)
        #expect(alerts[0].role == .warning)
        #expect(alerts[0].fireDate == start.addingTimeInterval(7 * 60))
        #expect(alerts[1].role == .expiration)
        #expect(alerts[1].fireDate == start.addingTimeInterval(10 * 60))
    }

    @Test("planner skips warning already in the past")
    func plannerSkipsPastWarning() {
        let start = Date(timeIntervalSince1970: 1_000)
        let checkpoint = ScheduledCheckpoint(name: "Pack", startTime: start, durationMinutes: 10)
        let settings = TaskExpirationSettings(
            expirationAlertsEnabled: true,
            warningLeadTime: .fiveMinutes,
            useNativeAlarmsWhenSupported: false,
            alertPriority: .normal,
            playSound: true
        )

        let alerts = TaskExpirationScheduler.plannedAlerts(
            for: [checkpoint],
            eventId: UUID(),
            settings: settings,
            nativeAlarmIsAvailable: false,
            nativeAlarmIsAuthorized: false,
            now: start.addingTimeInterval(6 * 60)
        )

        #expect(alerts.count == 1)
        #expect(alerts[0].role == .expiration)
    }

    @Test("planner uses native alarm only for exact expiration")
    func plannerUsesNativeAlarmOnlyForExpiration() {
        let start = Date(timeIntervalSince1970: 1_000)
        let checkpoint = ScheduledCheckpoint(name: "Leave", startTime: start, durationMinutes: 5)
        let settings = TaskExpirationSettings(
            expirationAlertsEnabled: true,
            warningLeadTime: .oneMinute,
            useNativeAlarmsWhenSupported: true,
            alertPriority: .high,
            playSound: true
        )

        let alerts = TaskExpirationScheduler.plannedAlerts(
            for: [checkpoint],
            eventId: UUID(),
            settings: settings,
            nativeAlarmIsAvailable: true,
            nativeAlarmIsAuthorized: true,
            now: .distantPast
        )

        #expect(alerts.count == 2)
        #expect(alerts[0].delivery == .notification)
        #expect(alerts[1].delivery == .nativeAlarm)
    }

    @Test("planner still attempts native alarm when permission not yet granted")
    func plannerAttemptsNativeAlarmWhenPermissionUndetermined() {
        let start = Date(timeIntervalSince1970: 1_000)
        let checkpoint = ScheduledCheckpoint(name: "Leave", startTime: start, durationMinutes: 5)
        let settings = TaskExpirationSettings(
            expirationAlertsEnabled: true,
            warningLeadTime: .off,
            useNativeAlarmsWhenSupported: true,
            alertPriority: .high,
            playSound: true
        )

        let alerts = TaskExpirationScheduler.plannedAlerts(
            for: [checkpoint],
            eventId: UUID(),
            settings: settings,
            nativeAlarmIsAvailable: true,
            nativeAlarmIsAuthorized: false,
            now: .distantPast
        )

        #expect(alerts.count == 1)
        #expect(alerts[0].delivery == .nativeAlarm)
    }

    @Test("reschedule replaces warning and expiration alerts")
    func rescheduleReplacesAlerts() async {
        let notificationScheduler = MockNotificationScheduler()
        let alarmService = AlarmService(scheduler: notificationScheduler)
        let scheduler = TaskExpirationScheduler(
            alarmService: alarmService,
            nativeAlarmService: UnavailableNativeAlarmService(),
            now: { Date(timeIntervalSince1970: 500) }
        )

        let checkpoints = [
            ScheduledCheckpoint(
                name: "Task 1",
                startTime: Date(timeIntervalSince1970: 1_000),
                durationMinutes: 10
            )
        ]
        let eventId = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!

        await scheduler.scheduleAlerts(
            for: checkpoints,
            eventId: eventId,
            settings: TaskExpirationSettings(
                expirationAlertsEnabled: true,
                warningLeadTime: .oneMinute,
                useNativeAlarmsWhenSupported: false,
                alertPriority: .normal,
                playSound: true
            )
        )

        await scheduler.rescheduleAlerts(
            for: checkpoints,
            eventId: eventId,
            settings: TaskExpirationSettings(
                expirationAlertsEnabled: true,
                warningLeadTime: .fiveMinutes,
                useNativeAlarmsWhenSupported: false,
                alertPriority: .high,
                playSound: false
            )
        )

        #expect(notificationScheduler.cancelled.contains("\(eventId.uuidString)-0-warning"))
        #expect(notificationScheduler.cancelled.contains("\(eventId.uuidString)-0-expiration"))
    }

    @Test("scheduler records planned native alarm and fallback notification when native scheduling fails")
    func schedulerRecordsNativePlanningAndFallback() async {
        let notificationScheduler = MockNotificationScheduler()
        let alarmService = AlarmService(scheduler: notificationScheduler)
        let diagnosticsStore = AlarmDiagnosticsStore(
            userDefaults: makeDefaults(named: "schedulerRecordsNativePlanningAndFallback"),
            now: { Date(timeIntervalSince1970: 500) }
        )
        let scheduler = TaskExpirationScheduler(
            alarmService: alarmService,
            nativeAlarmService: ThrowingNativeAlarmService(),
            diagnosticsStore: diagnosticsStore,
            now: { Date(timeIntervalSince1970: 500) }
        )

        let checkpoints = [
            ScheduledCheckpoint(name: "Leave", startTime: Date(timeIntervalSince1970: 1_000), durationMinutes: 5)
        ]

        await scheduler.scheduleAlerts(
            for: checkpoints,
            eventId: UUID(uuidString: "00000000-0000-0000-0000-000000000099")!,
            settings: TaskExpirationSettings(
                expirationAlertsEnabled: true,
                warningLeadTime: .off,
                useNativeAlarmsWhenSupported: true,
                alertPriority: .high,
                playSound: true
            )
        )

        let entries = diagnosticsStore.entries()
        #expect(entries.contains { $0.message.contains("Planned native alarm") })
        #expect(entries.contains { $0.message.contains("Fallback notification scheduled") })
    }

    private func makeDefaults(named name: String) -> UserDefaults {
        let suiteName = "TaskExpirationSchedulerTests.\(name).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }
}

private struct ThrowingNativeAlarmService: NativeAlarmScheduling {
    func status() async -> NativeAlarmStatus {
        NativeAlarmStatus(authorizationState: .authorized)
    }

    func requestAuthorization() async -> NativeAlarmStatus {
        NativeAlarmStatus(authorizationState: .authorized)
    }

    func schedule(_ plan: TaskAlertPlan) async throws {
        _ = plan
        throw NativeAlarmError.unauthorized
    }

    func cancel(identifiers: [String]) async {
        _ = identifiers
    }
}
