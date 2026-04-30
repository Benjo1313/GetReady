import Testing
import Foundation
@testable import GetReady

@MainActor
@Suite("TaskExpirationSettingsStore")
struct TaskExpirationSettingsStoreTests {

    @Test("defaults match product decisions")
    func defaultsMatchProduct() {
        let suite = #function
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)

        let store = TaskExpirationSettingsStore(defaults: defaults)

        #expect(store.expirationAlertsEnabled == false)
        #expect(store.warningLeadTime == .off)
        #expect(store.useNativeAlarmsWhenSupported == false)
        #expect(store.alertPriority == .normal)
        #expect(store.playSound == true)
    }

    @Test("changes persist across store instances")
    func changesPersistAcrossInstances() {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)

        let first = TaskExpirationSettingsStore(defaults: defaults)
        first.expirationAlertsEnabled = true
        first.warningLeadTime = .threeMinutes
        first.useNativeAlarmsWhenSupported = true
        first.alertPriority = .high
        first.playSound = false

        let second = TaskExpirationSettingsStore(defaults: defaults)

        #expect(second.expirationAlertsEnabled == true)
        #expect(second.warningLeadTime == .threeMinutes)
        #expect(second.useNativeAlarmsWhenSupported == true)
        #expect(second.alertPriority == .high)
        #expect(second.playSound == false)
    }
}
