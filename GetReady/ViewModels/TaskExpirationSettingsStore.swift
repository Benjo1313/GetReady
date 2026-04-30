import Foundation
import Observation

enum WarningLeadTime: Int, CaseIterable, Sendable {
    case off = 0
    case oneMinute = 1
    case threeMinutes = 3
    case fiveMinutes = 5

    var minutes: Int? {
        self == .off ? nil : rawValue
    }

    var label: String {
        switch self {
        case .off: "Off"
        case .oneMinute: "1 min before"
        case .threeMinutes: "3 min before"
        case .fiveMinutes: "5 min before"
        }
    }
}

enum ExpirationAlertPriority: String, CaseIterable, Sendable {
    case normal
    case high

    var label: String {
        switch self {
        case .normal: "Normal"
        case .high: "High Priority"
        }
    }
}

struct TaskExpirationSettings: Equatable, Sendable {
    var expirationAlertsEnabled: Bool
    var warningLeadTime: WarningLeadTime
    var useNativeAlarmsWhenSupported: Bool
    var alertPriority: ExpirationAlertPriority
    var playSound: Bool
}

@Observable
final class TaskExpirationSettingsStore {
    private enum Keys {
        static let expirationAlertsEnabled = "taskExpiration.expirationAlertsEnabled"
        static let warningLeadTime = "taskExpiration.warningLeadTime"
        static let useNativeAlarmsWhenSupported = "taskExpiration.useNativeAlarmsWhenSupported"
        static let alertPriority = "taskExpiration.alertPriority"
        static let playSound = "taskExpiration.playSound"
    }

    private let defaults: UserDefaults

    var expirationAlertsEnabled: Bool {
        didSet { defaults.set(expirationAlertsEnabled, forKey: Keys.expirationAlertsEnabled) }
    }

    var warningLeadTime: WarningLeadTime {
        didSet { defaults.set(warningLeadTime.rawValue, forKey: Keys.warningLeadTime) }
    }

    var useNativeAlarmsWhenSupported: Bool {
        didSet { defaults.set(useNativeAlarmsWhenSupported, forKey: Keys.useNativeAlarmsWhenSupported) }
    }

    var alertPriority: ExpirationAlertPriority {
        didSet { defaults.set(alertPriority.rawValue, forKey: Keys.alertPriority) }
    }

    var playSound: Bool {
        didSet { defaults.set(playSound, forKey: Keys.playSound) }
    }

    var snapshot: TaskExpirationSettings {
        TaskExpirationSettings(
            expirationAlertsEnabled: expirationAlertsEnabled,
            warningLeadTime: warningLeadTime,
            useNativeAlarmsWhenSupported: useNativeAlarmsWhenSupported,
            alertPriority: alertPriority,
            playSound: playSound
        )
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        expirationAlertsEnabled = defaults.object(forKey: Keys.expirationAlertsEnabled) as? Bool ?? false
        warningLeadTime = WarningLeadTime(rawValue: defaults.object(forKey: Keys.warningLeadTime) as? Int ?? 0) ?? .off
        useNativeAlarmsWhenSupported = defaults.object(forKey: Keys.useNativeAlarmsWhenSupported) as? Bool ?? false
        alertPriority = ExpirationAlertPriority(rawValue: defaults.string(forKey: Keys.alertPriority) ?? "") ?? .normal
        playSound = defaults.object(forKey: Keys.playSound) as? Bool ?? true
    }
}
