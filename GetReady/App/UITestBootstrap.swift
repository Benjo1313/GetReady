import Foundation
import SwiftData

enum UITestBootstrap {
    @MainActor
    static func runIfNeeded(
        options: UITestLaunchOptions,
        modelContext: ModelContext,
        settingsStore: TaskExpirationSettingsStore,
        diagnosticsStore: AlarmDiagnosticsStore,
        defaults: UserDefaults = .standard,
        now: @escaping @Sendable () -> Date = Date.init
    ) throws {
        guard options.isEnabled else { return }

        if options.resetData {
            defaults.removeObject(forKey: "hasCompletedOnboarding")
            try resetModelData(in: modelContext)
            resetSettings(in: settingsStore)
            diagnosticsStore.clear()
        }

        if options.bypassOnboarding {
            defaults.set(true, forKey: "hasCompletedOnboarding")
        }

        if options.seedShortEvent {
            let event = Event(
                name: "UI Test Event",
                arrivalTime: now().addingTimeInterval(30 * 60)
            )

            let firstCheckpoint = Checkpoint(
                name: "UI Test Task 1",
                startTime: now().addingTimeInterval(10 * 60),
                durationMinutes: 5
            )
            let secondCheckpoint = Checkpoint(
                name: "UI Test Task 2",
                startTime: now().addingTimeInterval(20 * 60),
                durationMinutes: 5
            )

            event.checkpoints = [firstCheckpoint, secondCheckpoint]
            modelContext.insert(event)
            try modelContext.save()
        }
    }

    @MainActor
    private static func resetModelData(in modelContext: ModelContext) throws {
        for sharedEvent in try modelContext.fetch(FetchDescriptor<SharedEvent>()) {
            modelContext.delete(sharedEvent)
        }

        for event in try modelContext.fetch(FetchDescriptor<Event>()) {
            modelContext.delete(event)
        }

        for template in try modelContext.fetch(FetchDescriptor<Template>()) {
            modelContext.delete(template)
        }

        try modelContext.save()
    }

    private static func resetSettings(in settingsStore: TaskExpirationSettingsStore) {
        settingsStore.expirationAlertsEnabled = false
        settingsStore.warningLeadTime = .off
        settingsStore.useNativeAlarmsWhenSupported = false
        settingsStore.alertPriority = .normal
        settingsStore.playSound = true
    }
}
