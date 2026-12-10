import Testing
import Foundation
@testable import GetReady

@Suite("NativeAlarmService")
struct NativeAlarmServiceTests {
    @Test("unavailable service reports native alarms unavailable")
    func unavailableServiceReportsUnsupported() async {
        let service = UnavailableNativeAlarmService()
        let status = await service.status()

        #expect(status.isAvailable == false)
        #expect(status.isAuthorized == false)
    }

    @Test("scheduler exposes native alarm status from backend")
    func schedulerExposesNativeAlarmStatus() async {
        let scheduler = TaskExpirationScheduler(
            alarmService: AlarmService(scheduler: MockNotificationScheduler()),
            nativeAlarmService: MockNativeAlarmService(
                stubbedStatus: NativeAlarmStatus(isAvailable: true, isAuthorized: true)
            )
        )

        let status = await scheduler.nativeAlarmStatus()

        #expect(status.isAvailable == true)
        #expect(status.isAuthorized == true)
    }

    @Test("system native alarm service schedules using deterministic alarm identifiers")
    func systemServiceSchedulesWithDeterministicIdentifiers() async throws {
        let backend = MockNativeAlarmClient(
            status: NativeAlarmStatus(isAvailable: true, isAuthorized: true)
        )
        let service = SystemNativeAlarmService(client: backend)
        let fireDate = Date(timeIntervalSince1970: 1_700_000_000)
        let plan = TaskAlertPlan(
            identifier: "event-1-0-expiration",
            checkpointIndex: 0,
            checkpointName: "Leave House",
            role: .expiration,
            fireDate: fireDate,
            delivery: .nativeAlarm,
            priority: .high,
            soundEnabled: true
        )

        try await service.schedule(plan)

        let requests = await backend.scheduledRequests()
        #expect(requests.count == 1)
        #expect(requests.first?.id == SystemNativeAlarmService.alarmID(for: plan.identifier))
        #expect(requests.first?.fireDate == fireDate)
        #expect(requests.first?.title == "Leave House — Time's up")
    }

    @Test("system native alarm service cancels alarm identifiers converted from task identifiers")
    func systemServiceCancelsConvertedIdentifiers() async {
        let backend = MockNativeAlarmClient(
            status: NativeAlarmStatus(isAvailable: true, isAuthorized: true)
        )
        let service = SystemNativeAlarmService(client: backend)
        let identifiers = ["event-1-0-warning", "event-1-0-expiration"]

        await service.cancel(identifiers: identifiers)

        let cancelled = await backend.cancelledIDs()
        #expect(
            cancelled == identifiers.map { SystemNativeAlarmService.alarmID(for: $0) }
        )
    }

    @Test("system native alarm service exposes explicit authorization requests")
    func systemServiceRequestsAuthorization() async {
        let backend = MockNativeAlarmClient(
            status: NativeAlarmStatus(authorizationState: .notDetermined),
            requestedStatus: NativeAlarmStatus(authorizationState: .authorized)
        )
        let service = SystemNativeAlarmService(client: backend)

        let status = await service.requestAuthorization()

        #expect(status.authorizationState == .authorized)
    }

    @Test("native alarm service records authorization request and successful schedule")
    func nativeAlarmServiceRecordsAuthorizationAndSchedule() async throws {
        let diagnosticsStore = AlarmDiagnosticsStore(
            userDefaults: makeDefaults(named: "nativeAlarmServiceRecordsAuthorizationAndSchedule"),
            now: { Date(timeIntervalSince1970: 500) }
        )
        let backend = MockNativeAlarmClient(
            status: NativeAlarmStatus(authorizationState: .authorized)
        )
        let service = SystemNativeAlarmService(client: backend, diagnosticsStore: diagnosticsStore)

        _ = await service.requestAuthorization()
        try await service.schedule(
            TaskAlertPlan(
                identifier: "event-0-expiration",
                checkpointIndex: 0,
                checkpointName: "Leave",
                role: .expiration,
                fireDate: Date(timeIntervalSince1970: 1_200),
                delivery: .nativeAlarm,
                priority: .high,
                soundEnabled: true
            )
        )

        let entries = diagnosticsStore.entries()
        #expect(entries.contains { $0.message.contains("authorization requested") })
        #expect(entries.contains { $0.message.contains("Native alarm scheduled") })
    }

    @Test("native alarm service records authorization request failures")
    func nativeAlarmServiceRecordsAuthorizationRequestFailures() async {
        let diagnosticsStore = AlarmDiagnosticsStore(
            userDefaults: makeDefaults(named: "nativeAlarmServiceRecordsAuthorizationRequestFailures"),
            now: { Date(timeIntervalSince1970: 700) }
        )
        let backend = MockNativeAlarmClient(
            status: NativeAlarmStatus(authorizationState: .notDetermined),
            requestAuthorizationError: NativeAlarmError.unauthorized
        )
        let service = SystemNativeAlarmService(client: backend, diagnosticsStore: diagnosticsStore)

        let status = await service.requestAuthorization()

        #expect(status.authorizationState == .notDetermined)

        let entries = diagnosticsStore.entries()
        #expect(entries.contains { $0.message.contains("authorization requested") })
        #expect(entries.contains { $0.message.contains("Authorization request failed") })
    }

    private func makeDefaults(named name: String) -> UserDefaults {
        let suiteName = "NativeAlarmServiceTests.\(name).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }
}

private struct MockNativeAlarmService: NativeAlarmScheduling {
    let stubbedStatus: NativeAlarmStatus

    func status() async -> NativeAlarmStatus { stubbedStatus }
    func requestAuthorization() async -> NativeAlarmStatus { stubbedStatus }
    func schedule(_ plan: TaskAlertPlan) async throws {}
    func cancel(identifiers: [String]) async {}
}

private actor MockNativeAlarmClient: NativeAlarmClient {
    let statusValue: NativeAlarmStatus
    let requestedStatusValue: NativeAlarmStatus
    let requestAuthorizationError: Error?
    private var scheduled: [NativeAlarmRequest] = []
    private var cancelled: [UUID] = []

    init(
        status: NativeAlarmStatus,
        requestedStatus: NativeAlarmStatus? = nil,
        requestAuthorizationError: Error? = nil
    ) {
        self.statusValue = status
        self.requestedStatusValue = requestedStatus ?? status
        self.requestAuthorizationError = requestAuthorizationError
    }

    func status() async -> NativeAlarmStatus {
        statusValue
    }

    func requestAuthorization() async throws -> NativeAlarmStatus {
        if let requestAuthorizationError {
            throw requestAuthorizationError
        }
        return requestedStatusValue
    }

    func schedule(_ request: NativeAlarmRequest) async throws {
        scheduled.append(request)
    }

    func cancel(ids: [UUID]) async {
        cancelled.append(contentsOf: ids)
    }

    func scheduledRequests() -> [NativeAlarmRequest] {
        scheduled
    }

    func cancelledIDs() -> [UUID] {
        cancelled
    }
}
