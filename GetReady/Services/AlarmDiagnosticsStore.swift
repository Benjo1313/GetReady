import Foundation

struct AlarmDiagnosticEntry: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let timestamp: Date
    let message: String
}

enum AlarmDiagnosticEvent: Equatable, Sendable {
    case authorizationStatusObserved(NativeAlarmAuthorizationState)
    case authorizationRequested
    case authorizationRequestFailed(errorDescription: String)
    case nativeSchedulePlanned(identifier: String, fireDate: Date)
    case nativeScheduleAttempted(identifier: String, fireDate: Date, authorizationState: NativeAlarmAuthorizationState)
    case nativeScheduleSucceeded(identifier: String, fireDate: Date)
    case nativeScheduleFailed(identifier: String, fireDate: Date, errorDescription: String)
    case notificationFallbackScheduled(identifier: String, fireDate: Date)
    case nativeCancelAttempted(identifiers: [String])

    func message() -> String {
        switch self {
        case let .authorizationStatusObserved(state):
            "AlarmKit authorization state observed: \(state.label)"
        case .authorizationRequested:
            "AlarmKit authorization requested"
        case let .authorizationRequestFailed(errorDescription):
            "Authorization request failed: \(errorDescription)"
        case let .nativeSchedulePlanned(identifier, fireDate):
            "Planned native alarm for \(identifier) at \(fireDate.formatted(date: .omitted, time: .standard))"
        case let .nativeScheduleAttempted(identifier, fireDate, authorizationState):
            "Attempting native alarm for \(identifier) at \(fireDate.formatted(date: .omitted, time: .standard)) with state \(authorizationState.label)"
        case let .nativeScheduleSucceeded(identifier, fireDate):
            "Native alarm scheduled for \(identifier) at \(fireDate.formatted(date: .omitted, time: .standard))"
        case let .nativeScheduleFailed(identifier, fireDate, errorDescription):
            "Native alarm failed for \(identifier) at \(fireDate.formatted(date: .omitted, time: .standard)): \(errorDescription)"
        case let .notificationFallbackScheduled(identifier, fireDate):
            "Fallback notification scheduled for \(identifier) at \(fireDate.formatted(date: .omitted, time: .standard))"
        case let .nativeCancelAttempted(identifiers):
            "Native alarm cancel attempted for \(identifiers.joined(separator: ", "))"
        }
    }
}

final class AlarmDiagnosticsStore: @unchecked Sendable {
    private let userDefaults: UserDefaults
    private let maximumEntryCount: Int
    private let now: @Sendable () -> Date
    private let storageKey = "alarmDiagnostics.entries"
    private let lock = NSLock()

    init(
        userDefaults: UserDefaults = .standard,
        maximumEntryCount: Int = 50,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.userDefaults = userDefaults
        self.maximumEntryCount = maximumEntryCount
        self.now = now
    }

    func entries() -> [AlarmDiagnosticEntry] {
        lock.lock()
        defer { lock.unlock() }
        return loadEntries()
    }

    func record(_ event: AlarmDiagnosticEvent) {
        lock.lock()
        defer { lock.unlock() }
        var currentEntries = loadEntries()
        currentEntries.insert(
            AlarmDiagnosticEntry(id: UUID(), timestamp: now(), message: event.message()),
            at: 0
        )
        save(Array(currentEntries.prefix(maximumEntryCount)))
    }

    func clear() {
        lock.lock()
        defer { lock.unlock() }
        save([])
    }

    private func loadEntries() -> [AlarmDiagnosticEntry] {
        guard let data = userDefaults.data(forKey: storageKey),
              let entries = try? JSONDecoder().decode([AlarmDiagnosticEntry].self, from: data) else {
            return []
        }
        return entries
    }

    private func save(_ entries: [AlarmDiagnosticEntry]) {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        userDefaults.set(data, forKey: storageKey)
    }
}

private extension NativeAlarmAuthorizationState {
    var label: String {
        switch self {
        case .unavailable:
            "unavailable"
        case .notDetermined:
            "notDetermined"
        case .denied:
            "denied"
        case .authorized:
            "authorized"
        }
    }
}
