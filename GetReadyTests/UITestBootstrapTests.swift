import Foundation
import SwiftData
import Testing
@testable import GetReady

@Suite("UITestBootstrap")
struct UITestBootstrapTests {
    @MainActor
    @Test("reset clears persisted state and seeds a deterministic event")
    func resetAndSeed() throws {
        let suiteName = "UITestBootstrapTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)

        let container = try ModelContainer(
            for: Event.self, Checkpoint.self, Template.self, SharedEvent.self, SharedCheckpoint.self, Participant.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)
        let settingsStore = TaskExpirationSettingsStore(defaults: defaults)
        let diagnosticsStore = AlarmDiagnosticsStore(userDefaults: defaults)

        diagnosticsStore.record(.authorizationRequested)
        settingsStore.expirationAlertsEnabled = true
        settingsStore.warningLeadTime = .fiveMinutes
        settingsStore.useNativeAlarmsWhenSupported = true
        settingsStore.alertPriority = .high

        let existingEvent = Event(name: "Existing Event", arrivalTime: Date())
        existingEvent.checkpoints = [
            Checkpoint(name: "Old Task", startTime: Date(), durationMinutes: 10),
        ]
        context.insert(existingEvent)
        try context.save()

        try UITestBootstrap.runIfNeeded(
            options: UITestLaunchOptions(arguments: [
                "GetReady",
                "UITests.BypassOnboarding=1",
                "UITests.ResetData=1",
                "UITests.SeedShortEvent=1",
            ]),
            modelContext: context,
            settingsStore: settingsStore,
            diagnosticsStore: diagnosticsStore,
            defaults: defaults,
            now: { Date(timeIntervalSince1970: 1_775_419_200) }
        )

        let events = try context.fetch(FetchDescriptor<Event>())
        #expect(events.count == 1)
        #expect(events[0].name == "UI Test Event")
        #expect(events[0].checkpoints.count == 2)
        #expect(
            events[0].checkpoints
                .sorted { $0.startTime < $1.startTime }
                .map(\.name) == ["UI Test Task 1", "UI Test Task 2"]
        )
        #expect(defaults.bool(forKey: "hasCompletedOnboarding") == true)
        #expect(settingsStore.expirationAlertsEnabled == false)
        #expect(settingsStore.warningLeadTime == .off)
        #expect(settingsStore.useNativeAlarmsWhenSupported == false)
        #expect(settingsStore.alertPriority == .normal)
        #expect(settingsStore.playSound == true)
        #expect(diagnosticsStore.entries().isEmpty == true)
    }
}
