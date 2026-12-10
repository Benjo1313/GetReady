import Foundation
import CryptoKit
import OSLog
#if canImport(AlarmKit)
@preconcurrency import AlarmKit
import ActivityKit
import SwiftUI
#endif

enum NativeAlarmAuthorizationState: Equatable, Sendable {
    case unavailable
    case notDetermined
    case denied
    case authorized
}

struct NativeAlarmStatus: Equatable, Sendable {
    let authorizationState: NativeAlarmAuthorizationState

    init(authorizationState: NativeAlarmAuthorizationState) {
        self.authorizationState = authorizationState
    }

    init(isAvailable: Bool, isAuthorized: Bool) {
        if !isAvailable {
            authorizationState = .unavailable
        } else if isAuthorized {
            authorizationState = .authorized
        } else {
            authorizationState = .denied
        }
    }

    var isAvailable: Bool {
        authorizationState != .unavailable
    }

    var isAuthorized: Bool {
        authorizationState == .authorized
    }
}

protocol NativeAlarmScheduling: Sendable {
    func status() async -> NativeAlarmStatus
    func requestAuthorization() async -> NativeAlarmStatus
    func schedule(_ plan: TaskAlertPlan) async throws
    func cancel(identifiers: [String]) async
}

struct UnavailableNativeAlarmService: NativeAlarmScheduling {
    func status() async -> NativeAlarmStatus {
        NativeAlarmStatus(authorizationState: .unavailable)
    }

    func requestAuthorization() async -> NativeAlarmStatus {
        NativeAlarmStatus(authorizationState: .unavailable)
    }

    func schedule(_ plan: TaskAlertPlan) async throws {}

    func cancel(identifiers: [String]) async {}
}

struct NativeAlarmRequest: Sendable, Equatable {
    let id: UUID
    let fireDate: Date
    let title: String

    init(id: UUID, fireDate: Date, title: String = "GetReady") {
        self.id = id
        self.fireDate = fireDate
        self.title = title
    }
}

protocol NativeAlarmClient: Sendable {
    func status() async -> NativeAlarmStatus
    func requestAuthorization() async throws -> NativeAlarmStatus
    func schedule(_ request: NativeAlarmRequest) async throws
    func cancel(ids: [UUID]) async
}

private struct UnavailableNativeAlarmClient: NativeAlarmClient {
    func status() async -> NativeAlarmStatus {
        NativeAlarmStatus(authorizationState: .unavailable)
    }

    func requestAuthorization() async throws -> NativeAlarmStatus {
        NativeAlarmStatus(authorizationState: .unavailable)
    }

    func schedule(_ request: NativeAlarmRequest) async throws {
        _ = request
        throw NativeAlarmError.unavailable
    }

    func cancel(ids: [UUID]) async {
        _ = ids
    }
}

enum NativeAlarmError: Error {
    case unavailable
    case unauthorized
}

private enum NativeAlarmClientFactory {
    static func make() -> any NativeAlarmClient {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            return AlarmKitNativeAlarmClient()
        }
        #endif
        return UnavailableNativeAlarmClient()
    }
}

actor SystemNativeAlarmService: NativeAlarmScheduling {
    private let client: any NativeAlarmClient
    private let diagnosticsStore: AlarmDiagnosticsStore
    private let logger = Logger(subsystem: "com.benkaul.GetReady", category: "NativeAlarmService")

    init(
        client: any NativeAlarmClient = NativeAlarmClientFactory.make(),
        diagnosticsStore: AlarmDiagnosticsStore = AlarmDiagnosticsStore()
    ) {
        self.client = client
        self.diagnosticsStore = diagnosticsStore
    }

    func status() async -> NativeAlarmStatus {
        await client.status()
    }

    func requestAuthorization() async -> NativeAlarmStatus {
        diagnosticsStore.record(.authorizationRequested)
        let status: NativeAlarmStatus
        do {
            status = try await client.requestAuthorization()
        } catch {
            diagnosticsStore.record(.authorizationRequestFailed(errorDescription: String(describing: error)))
            let fallbackStatus = await client.status()
            diagnosticsStore.record(.authorizationStatusObserved(fallbackStatus.authorizationState))
            logger.error("Native alarm authorization request failed: \(String(describing: error), privacy: .public)")
            return fallbackStatus
        }
        diagnosticsStore.record(.authorizationStatusObserved(status.authorizationState))
        logger.log("Native alarm authorization state updated to \(String(describing: status.authorizationState), privacy: .public)")
        return status
    }

    func schedule(_ plan: TaskAlertPlan) async throws {
        let status = await client.status()
        diagnosticsStore.record(
            .nativeScheduleAttempted(
                identifier: plan.identifier,
                fireDate: plan.fireDate,
                authorizationState: status.authorizationState
            )
        )
        let trimmedName = plan.checkpointName.trimmingCharacters(in: .whitespacesAndNewlines)
        let alarmTitle = trimmedName.isEmpty ? "GetReady" : "\(trimmedName) — Time's up"
        let request = NativeAlarmRequest(
            id: Self.alarmID(for: plan.identifier),
            fireDate: plan.fireDate,
            title: alarmTitle
        )
        logger.log("Scheduling native alarm for \(plan.identifier, privacy: .public) at \(plan.fireDate.formatted(date: .omitted, time: .complete), privacy: .public)")
        do {
            try await client.schedule(request)
            diagnosticsStore.record(.nativeScheduleSucceeded(identifier: plan.identifier, fireDate: plan.fireDate))
        } catch {
            diagnosticsStore.record(
                .nativeScheduleFailed(
                    identifier: plan.identifier,
                    fireDate: plan.fireDate,
                    errorDescription: String(describing: error)
                )
            )
            throw error
        }
    }

    func cancel(identifiers: [String]) async {
        diagnosticsStore.record(.nativeCancelAttempted(identifiers: identifiers))
        await client.cancel(ids: identifiers.map(Self.alarmID(for:)))
    }

    nonisolated static func alarmID(for identifier: String) -> UUID {
        let digest = SHA256.hash(data: Data(identifier.utf8))
        var bytes = Array(digest.prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80

        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }
}

#if canImport(AlarmKit)
@available(iOS 26.0, *)
private struct AlarmKitMetadata: AlarmMetadata {
    let identifier: String
}

@available(iOS 26.0, *)
private actor AlarmKitNativeAlarmClient: NativeAlarmClient {
    private let manager = AlarmManager.shared

    func status() async -> NativeAlarmStatus {
        NativeAlarmStatus(authorizationState: map(manager.authorizationState))
    }

    func requestAuthorization() async throws -> NativeAlarmStatus {
        let state = try await manager.requestAuthorization()
        return NativeAlarmStatus(authorizationState: map(state))
    }

    func schedule(_ request: NativeAlarmRequest) async throws {
        let state = manager.authorizationState
        if state == .notDetermined {
            _ = try await manager.requestAuthorization()
        }

        guard manager.authorizationState == .authorized else {
            throw NativeAlarmError.unauthorized
        }

        let title = LocalizedStringResource(stringLiteral: request.title)
        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = AlarmPresentation.Alert(title: title)
        } else {
            let stopButton = AlarmButton(
                text: "Stop",
                textColor: .white,
                systemImageName: "stop.fill"
            )
            alert = AlarmPresentation.Alert(title: title, stopButton: stopButton)
        }

        let presentation = AlarmPresentation(alert: alert)
        let attributes = AlarmAttributes<AlarmKitMetadata>(
            presentation: presentation,
            metadata: AlarmKitMetadata(identifier: request.id.uuidString),
            tintColor: .red
        )
        let config = AlarmManager.AlarmConfiguration.alarm(
            schedule: .fixed(request.fireDate),
            attributes: attributes,
            sound: .default
        )

        _ = try await manager.schedule(id: request.id, configuration: config)
    }

    func cancel(ids: [UUID]) async {
        for id in ids {
            try? manager.cancel(id: id)
        }
    }

    private func map(_ state: AlarmManager.AuthorizationState) -> NativeAlarmAuthorizationState {
        switch state {
        case .notDetermined:
            .notDetermined
        case .denied:
            .denied
        case .authorized:
            .authorized
        @unknown default:
            .denied
        }
    }
}
#endif
