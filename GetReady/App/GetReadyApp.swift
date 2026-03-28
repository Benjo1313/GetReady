import SwiftUI
import SwiftData

@main
struct GetReadyApp: App {
    private let alarmService = AlarmService()
    private let aiService = AIService(apiKey: Secrets.deepSeekAPIKey)
    private let travelService = TravelService()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.alarmService, alarmService)
                .environment(\.aiService, aiService)
                .environment(\.travelService, travelService)
        }
        .modelContainer(for: [Event.self, Checkpoint.self, Template.self])
    }
}
