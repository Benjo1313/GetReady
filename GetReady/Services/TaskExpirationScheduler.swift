import Foundation
import OSLog

enum TaskAlertRole: String, Equatable, Sendable {
    case warning
    case expiration
}

enum TaskAlertDelivery: Equatable, Sendable {
    case notification
    case nativeAlarm
}

struct TaskAlertPlan: Equatable, Sendable {
    let identifier: String
    let checkpointIndex: Int
    let checkpointName: String
    let role: TaskAlertRole
    let fireDate: Date
    let delivery: TaskAlertDelivery
    let priority: ExpirationAlertPriority
    let soundEnabled: Bool
}

actor TaskExpirationScheduler {
    private let alarmService: AlarmService
    private let nativeAlarmService: any NativeAlarmScheduling
    private let diagnosticsStore: AlarmDiagnosticsStore
    private let now: @Sendable () -> Date
    private let logger = Logger(subsystem: "com.benkaul.GetReady", category: "TaskExpirationScheduler")

    init(
        alarmService: AlarmService = AlarmService(),
        nativeAlarmService: any NativeAlarmScheduling = UnavailableNativeAlarmService(),
        diagnosticsStore: AlarmDiagnosticsStore = AlarmDiagnosticsStore(),
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.alarmService = alarmService
        self.nativeAlarmService = nativeAlarmService
        self.diagnosticsStore = diagnosticsStore
        self.now = now
    }

    static func plannedAlerts(
        for checkpoints: [ScheduledCheckpoint],
        eventId: UUID,
        settings: TaskExpirationSettings,
        nativeAlarmIsAvailable: Bool,
        nativeAlarmIsAuthorized: Bool,
        now: Date
    ) -> [TaskAlertPlan] {
        guard settings.expirationAlertsEnabled else { return [] }

        return checkpoints.enumerated().flatMap { index, checkpoint in
            let endTime = checkpoint.startTime.addingTimeInterval(TimeInterval(checkpoint.durationMinutes * 60))
            var plans: [TaskAlertPlan] = []

            if let warningMinutes = settings.warningLeadTime.minutes {
                let warningDate = endTime.addingTimeInterval(TimeInterval(-warningMinutes * 60))
                if warningDate > now {
                    plans.append(
                        TaskAlertPlan(
                            identifier: "\(eventId.uuidString)-\(index)-warning",
                            checkpointIndex: index,
                            checkpointName: checkpoint.name,
                            role: .warning,
                            fireDate: warningDate,
                            delivery: .notification,
                            priority: settings.alertPriority,
                            soundEnabled: settings.playSound
                        )
                    )
                }
            }

            plans.append(
                TaskAlertPlan(
                    identifier: "\(eventId.uuidString)-\(index)-expiration",
                    checkpointIndex: index,
                    checkpointName: checkpoint.name,
                    role: .expiration,
                    fireDate: endTime,
                    delivery: shouldUseNativeAlarm(settings: settings, isAvailable: nativeAlarmIsAvailable, isAuthorized: nativeAlarmIsAuthorized)
                        ? .nativeAlarm
                        : .notification,
                    priority: settings.alertPriority,
                    soundEnabled: settings.playSound
                )
            )

            return plans
        }
    }

    private static func shouldUseNativeAlarm(
        settings: TaskExpirationSettings,
        isAvailable: Bool,
        isAuthorized _: Bool
    ) -> Bool {
        return settings.useNativeAlarmsWhenSupported && settings.playSound && isAvailable
    }

    func scheduleAlerts(
        for checkpoints: [ScheduledCheckpoint],
        eventId: UUID,
        settings: TaskExpirationSettings
    ) async {
        let status = await nativeAlarmService.status()
        diagnosticsStore.record(.authorizationStatusObserved(status.authorizationState))
        let plans = Self.plannedAlerts(
            for: checkpoints,
            eventId: eventId,
            settings: settings,
            nativeAlarmIsAvailable: status.isAvailable,
            nativeAlarmIsAuthorized: status.isAuthorized,
            now: now()
        )

        for plan in plans {
            if plan.delivery == .nativeAlarm {
                diagnosticsStore.record(.nativeSchedulePlanned(identifier: plan.identifier, fireDate: plan.fireDate))
            }

            switch plan.delivery {
            case .notification:
                try? await alarmService.scheduleNotification(
                    identifier: plan.identifier,
                    title: "GetReady",
                    body: notificationBody(for: plan),
                    at: plan.fireDate,
                    priority: plan.priority,
                    soundEnabled: plan.soundEnabled
                )
            case .nativeAlarm:
                do {
                    try await nativeAlarmService.schedule(plan)
                } catch {
                    logger.error("Native alarm scheduling failed for \(plan.identifier, privacy: .public): \(String(describing: error), privacy: .public)")
                    diagnosticsStore.record(.notificationFallbackScheduled(identifier: plan.identifier, fireDate: plan.fireDate))
                    try? await alarmService.scheduleNotification(
                        identifier: plan.identifier,
                        title: "GetReady",
                        body: notificationBody(for: plan),
                        at: plan.fireDate,
                        priority: plan.priority,
                        soundEnabled: plan.soundEnabled
                    )
                }
            }
        }
    }

    func cancelAlerts(forEventId eventId: UUID, checkpointIndex: Int) async {
        let identifiers = [
            "\(eventId.uuidString)-\(checkpointIndex)-warning",
            "\(eventId.uuidString)-\(checkpointIndex)-expiration",
        ]
        await alarmService.cancelNotifications(with: identifiers)
        await nativeAlarmService.cancel(identifiers: identifiers)
    }

    func cancelAllAlerts(forEventId eventId: UUID, checkpointCount: Int) async {
        let identifiers = (0..<checkpointCount).flatMap { index in
            [
                "\(eventId.uuidString)-\(index)-warning",
                "\(eventId.uuidString)-\(index)-expiration",
            ]
        }
        await alarmService.cancelNotifications(with: identifiers)
        await nativeAlarmService.cancel(identifiers: identifiers)
    }

    func rescheduleAlerts(
        for checkpoints: [ScheduledCheckpoint],
        eventId: UUID,
        settings: TaskExpirationSettings
    ) async {
        await cancelAllAlerts(forEventId: eventId, checkpointCount: checkpoints.count)
        await scheduleAlerts(for: checkpoints, eventId: eventId, settings: settings)
    }

    func nativeAlarmStatus() async -> NativeAlarmStatus {
        await nativeAlarmService.status()
    }

    func requestNativeAlarmAuthorization() async -> NativeAlarmStatus {
        await nativeAlarmService.requestAuthorization()
    }

    private func notificationBody(for plan: TaskAlertPlan) -> String {
        switch plan.role {
        case .warning:
            "\(plan.checkpointName) is about to end"
        case .expiration:
            "\(plan.checkpointName) has ended"
        }
    }
}
