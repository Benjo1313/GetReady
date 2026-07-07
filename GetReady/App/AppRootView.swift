import SwiftData
import SwiftUI

struct AppRootView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.taskExpirationSettingsStore) private var taskExpirationSettingsStore
    @Environment(\.alarmDiagnosticsStore) private var alarmDiagnosticsStore

    @State private var hasBootstrapped = false
    @State private var bootstrapError: String?
    @State private var activeDeepLink: AppDeepLink?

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
        .onOpenURL { url in
            guard AppFeatureFlags.groupPlansEnabled else { return }
            activeDeepLink = AppDeepLink(url: url)
        }
        .sheet(item: $activeDeepLink) { deepLink in
            switch deepLink {
            case .groupInvite(let token):
                InviteAcceptView(inviteToken: token)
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
                if AppFeatureFlags.groupPlansEnabled, let inviteURL = launchOptions.inviteURL {
                    activeDeepLink = AppDeepLink(url: inviteURL)
                }
                hasBootstrapped = true
            } catch {
                bootstrapError = error.localizedDescription
            }
        }
    }
}
