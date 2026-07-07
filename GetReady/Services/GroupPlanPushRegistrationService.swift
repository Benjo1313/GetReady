import Foundation

protocol GroupPlanPushRegistering: Sendable {
    func registerDeviceToken(_ deviceToken: Data) async throws
}

struct GroupPlanPushRegistrationService: GroupPlanPushRegistering {
    private let authService: GroupPlanAuthService
    private let pushClient: any PushNotificationClient
    private let bundleID: String
    private let environment: APNsEnvironment

    init(
        authService: GroupPlanAuthService,
        pushClient: any PushNotificationClient,
        bundleID: String = Bundle.main.bundleIdentifier ?? "com.benkaul.GetReady",
        environment: APNsEnvironment = {
#if DEBUG
            .sandbox
#else
            .production
#endif
        }()
    ) {
        self.authService = authService
        self.pushClient = pushClient
        self.bundleID = bundleID
        self.environment = environment
    }

    func registerDeviceToken(_ deviceToken: Data) async throws {
        let state = await authService.restoreSession()
        guard case .signedIn = state else { return }

        try await pushClient.upsertDeviceToken(
            deviceToken.map { String(format: "%02x", $0) }.joined(),
            environment: environment,
            bundleID: bundleID
        )
    }
}
