import SwiftUI
import SwiftData

@main
struct GetReadyApp: App {
    private let alarmService = AlarmService()
    private let aiService = AIService(apiKey: Secrets.deepSeekAPIKey)
    private let travelService = TravelService()
    private let liveActivityManager = LiveActivityManager()
    private let taskExpirationSettingsStore = TaskExpirationSettingsStore()
    private let alarmDiagnosticsStore = AlarmDiagnosticsStore()
    private let taskExpirationScheduler: TaskExpirationScheduler

    init() {
        let nativeAlarmService = SystemNativeAlarmService(diagnosticsStore: alarmDiagnosticsStore)
        taskExpirationScheduler = TaskExpirationScheduler(
            alarmService: alarmService,
            nativeAlarmService: nativeAlarmService,
            diagnosticsStore: alarmDiagnosticsStore
        )
    }

    var body: some Scene {
        WindowGroup {
            AppRootView()
                .environment(\.alarmService, alarmService)
                .environment(\.aiService, aiService)
                .environment(\.travelService, travelService)
                .environment(\.liveActivityManager, liveActivityManager)
                .environment(\.taskExpirationSettingsStore, taskExpirationSettingsStore)
                .environment(\.taskExpirationScheduler, taskExpirationScheduler)
                .environment(\.alarmDiagnosticsStore, alarmDiagnosticsStore)
        }
        .modelContainer(for: [Event.self, Checkpoint.self, Template.self])
    }
}
