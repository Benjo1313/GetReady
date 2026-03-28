import SwiftUI
import SwiftData

@main
struct GetReadyApp: App {
    private let alarmService = AlarmService()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.alarmService, alarmService)
        }
        .modelContainer(for: [Event.self, Checkpoint.self, Template.self])
    }
}
