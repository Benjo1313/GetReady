import SwiftData
import SwiftUI

struct AppRootView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.taskExpirationSettingsStore) private var taskExpirationSettingsStore
    @Environment(\.alarmDiagnosticsStore) private var alarmDiagnosticsStore

    @State private var hasBootstrapped = false
    @State private var bootstrapError: String?

    private let launchOptions = UITestLaunchOptions()

    var body: some View {
        Group {
            if let bootstrapError {
                ContentUnavailableView(
                    "Launch Failed",
                    systemImage: "exclamationmark.triangle",
                    description: Text(bootstrapError)
                )
            } else if hasBootstrapped {
                ContentView()
            } else {
                ProgressView("Preparing GetReady...")
                    .accessibilityIdentifier("app.bootstrapProgressView")
            }
        }
        .task {
            guard !hasBootstrapped && bootstrapError == nil else { return }

            do {
                try UITestBootstrap.runIfNeeded(
                    options: launchOptions,
                    modelContext: modelContext,
                    settingsStore: taskExpirationSettingsStore,
                    diagnosticsStore: alarmDiagnosticsStore
                )
                hasBootstrapped = true
            } catch {
                bootstrapError = error.localizedDescription
            }
        }
    }
}
