import SwiftUI
import SwiftData

@main
struct GetReadyApp: App {
    private let alarmService = AlarmService()
    private let aiService = AIService(apiKey: Secrets.deepSeekAPIKey)
    private let travelService = TravelService()
    private let liveActivityManager = LiveActivityManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.alarmService, alarmService)
                .environment(\.aiService, aiService)
                .environment(\.travelService, travelService)
                .environment(\.liveActivityManager, liveActivityManager)
        }
        .modelContainer(for: [Event.self, Checkpoint.self, Template.self])
    }
}
