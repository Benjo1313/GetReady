import Foundation
import Testing
@testable import GetReady

@Suite("AlarmDiagnosticsStore")
struct AlarmDiagnosticsStoreTests {
    @Test("records entries newest first and persists them")
    func recordsEntriesNewestFirstAndPersists() async {
        let suiteName = "AlarmDiagnosticsStoreTests.persistence.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)

        let store = AlarmDiagnosticsStore(userDefaults: defaults, now: {
            Date(timeIntervalSince1970: 1_000)
        })

        store.record(
            .nativeScheduleAttempted(
                identifier: "event-0-expiration",
                fireDate: Date(timeIntervalSince1970: 2_000),
                authorizationState: .authorized
            )
        )

        let reloaded = AlarmDiagnosticsStore(userDefaults: defaults, now: {
            Date(timeIntervalSince1970: 1_500)
        })
        let entries = reloaded.entries()

        #expect(entries.count == 1)
        #expect(entries[0].message.contains("event-0-expiration"))
        #expect(entries[0].message.contains("authorized"))
    }

    @Test("retains only the configured entry limit")
    func retainsConfiguredEntryLimit() async {
        let suiteName = "AlarmDiagnosticsStoreTests.retention.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)

        let store = AlarmDiagnosticsStore(userDefaults: defaults, maximumEntryCount: 3, now: Date.init)
        store.record(.authorizationStatusObserved(.notDetermined))
        store.record(.authorizationRequested)
        store.record(.authorizationStatusObserved(.authorized))
        store.record(.nativeCancelAttempted(identifiers: ["event-0-expiration"]))

        let entries = store.entries()

        #expect(entries.count == 3)
        #expect(entries[0].message.contains("cancel"))
        #expect(entries[2].message.contains("authorization requested"))
    }

    @Test("clear removes persisted entries")
    func clearRemovesPersistedEntries() async {
        let suiteName = "AlarmDiagnosticsStoreTests.clear.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)

        let store = AlarmDiagnosticsStore(userDefaults: defaults, now: Date.init)
        store.record(.authorizationRequested)
        store.clear()

        let entries = store.entries()
        #expect(entries.isEmpty)
    }
}
