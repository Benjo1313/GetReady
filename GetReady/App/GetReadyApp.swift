import SwiftUI
import SwiftData

@main
struct GetReadyApp: App {
    @UIApplicationDelegateAdaptor(GroupPlanApplicationDelegate.self) private var applicationDelegate

    private let alarmService = AlarmService()
    private let travelService = TravelService()
    private let liveActivityManager = LiveActivityManager()
    private let taskExpirationSettingsStore = TaskExpirationSettingsStore()
    private let alarmDiagnosticsStore = AlarmDiagnosticsStore()
    private let taskExpirationScheduler: TaskExpirationScheduler
    private let groupPlanAuthService: GroupPlanAuthService
    private let sharedEventCreationService: any SharedEventCreating
    private let groupInviteAcceptanceService: any GroupInviteAccepting
    private let sharedEventSyncService: any SharedEventSyncing
    private let participantStatusSyncService: any ParticipantStatusSyncing
    private let sharedEventRealtimeClient: any SupabaseRealtimeClient
    private let groupPlanPushRegistrationService: any GroupPlanPushRegistering

    init() {
        let nativeAlarmService = SystemNativeAlarmService(diagnosticsStore: alarmDiagnosticsStore)
        taskExpirationScheduler = TaskExpirationScheduler(
            alarmService: alarmService,
            nativeAlarmService: nativeAlarmService,
            diagnosticsStore: alarmDiagnosticsStore
        )

        let launchOptions = UITestLaunchOptions()
        if launchOptions.mockSharedEventCreation {
            let authClient = UITestPreseededAuthClient(
                session: SupabaseSession(userID: "ui-test-host", isAnonymous: false)
            )
            groupPlanAuthService = GroupPlanAuthService(authClient: authClient)
            sharedEventCreationService = UITestSharedEventCreator()
            groupInviteAcceptanceService = UnavailableGroupInviteAcceptanceService()
            sharedEventSyncService = UnavailableSharedEventSyncService()
            participantStatusSyncService = UnavailableParticipantStatusSyncService()
            sharedEventRealtimeClient = UnavailableSupabaseRealtimeClient()
            groupPlanPushRegistrationService = UnavailableGroupPlanPushRegistrationService()
        } else if launchOptions.mockInviteAcceptance {
            let authClient = UnavailableGroupPlanAuthClient()
            groupPlanAuthService = GroupPlanAuthService(authClient: authClient)
            sharedEventCreationService = UnavailableSharedEventCreator()
            groupInviteAcceptanceService = UITestGroupInviteAcceptanceService()
            sharedEventSyncService = UITestInviteAcceptedSharedEventSyncService()
            participantStatusSyncService = UnavailableParticipantStatusSyncService()
            sharedEventRealtimeClient = UnavailableSupabaseRealtimeClient()
            groupPlanPushRegistrationService = UnavailableGroupPlanPushRegistrationService()
        } else if let configuration = try? SupabaseConfiguration(
            urlString: Secrets.supabaseURL,
            publishableKey: Secrets.supabasePublishableKey
        ) {
            let client = SupabaseClientFactory.makeClient(configuration: configuration)
            let authClient = LiveSupabaseAuthClient(client: client)
            let databaseClient = LiveSupabaseDatabaseClient(client: client)
            let realtimeClient = LiveSupabaseRealtimeClient(client: client)
            let pushClient = LiveSupabasePushNotificationClient(client: client)
            groupPlanAuthService = GroupPlanAuthService(authClient: authClient)
            sharedEventCreationService = SharedEventCreationService(
                authClient: authClient,
                databaseClient: databaseClient
            )
            groupInviteAcceptanceService = GroupInviteAcceptanceService(
                authService: groupPlanAuthService,
                databaseClient: databaseClient
            )
            sharedEventSyncService = SharedEventSyncService(databaseClient: databaseClient)
            participantStatusSyncService = ParticipantStatusSyncService(
                authService: groupPlanAuthService,
                databaseClient: databaseClient
            )
            sharedEventRealtimeClient = realtimeClient
            groupPlanPushRegistrationService = GroupPlanPushRegistrationService(
                authService: groupPlanAuthService,
                pushClient: pushClient
            )
        } else {
            let authClient = UnavailableGroupPlanAuthClient()
            groupPlanAuthService = GroupPlanAuthService(authClient: authClient)
            sharedEventCreationService = UnavailableSharedEventCreator()
            groupInviteAcceptanceService = UnavailableGroupInviteAcceptanceService()
            sharedEventSyncService = UnavailableSharedEventSyncService()
            participantStatusSyncService = UnavailableParticipantStatusSyncService()
            sharedEventRealtimeClient = UnavailableSupabaseRealtimeClient()
            groupPlanPushRegistrationService = UnavailableGroupPlanPushRegistrationService()
        }
    }

    var body: some Scene {
        WindowGroup {
            AppRootView()
                .tint(GetReadyTheme.berry)
                .environment(\.alarmService, alarmService)
                .environment(\.travelService, travelService)
                .environment(\.liveActivityManager, liveActivityManager)
                .environment(\.taskExpirationSettingsStore, taskExpirationSettingsStore)
                .environment(\.taskExpirationScheduler, taskExpirationScheduler)
                .environment(\.alarmDiagnosticsStore, alarmDiagnosticsStore)
                .environment(\.groupPlanAuthService, groupPlanAuthService)
                .environment(\.sharedEventCreationService, sharedEventCreationService)
                .environment(\.groupInviteAcceptanceService, groupInviteAcceptanceService)
                .environment(\.sharedEventSyncService, sharedEventSyncService)
                .environment(\.participantStatusSyncService, participantStatusSyncService)
                .environment(\.sharedEventRealtimeClient, sharedEventRealtimeClient)
                .environment(\.groupPlanPushRegistrationService, groupPlanPushRegistrationService)
        }
        .modelContainer(for: [
            Event.self,
            Checkpoint.self,
            Template.self,
            SharedEvent.self,
            SharedCheckpoint.self,
            Participant.self,
        ])
    }
}
