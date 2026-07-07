import Foundation
import Testing
@testable import GetReady

@Suite("GroupPlanPushRegistrationService")
struct GroupPlanPushRegistrationServiceTests {
    @Test("signed-in session uploads the APNs token with bundle and environment")
    func signedInSessionUploadsAPNsToken() async throws {
        let authService = GroupPlanAuthService(
            authClient: MockPushRegistrationAuthClient(
                session: SupabaseSession(userID: "invitee-user", isAnonymous: true)
            )
        )
        let pushClient = MockPushRegistrationClient()
        let service = GroupPlanPushRegistrationService(
            authService: authService,
            pushClient: pushClient,
            bundleID: "com.benkaul.GetReady",
            environment: .sandbox
        )

        try await service.registerDeviceToken(Data([0x0A, 0xBC, 0x10]))

        #expect(await pushClient.token == "0abc10")
        #expect(await pushClient.environment == .sandbox)
        #expect(await pushClient.bundleID == "com.benkaul.GetReady")
    }

    @Test("signed-out session skips APNs upload")
    func signedOutSessionSkipsAPNsUpload() async throws {
        let authService = GroupPlanAuthService(
            authClient: MockPushRegistrationAuthClient(session: nil)
        )
        let pushClient = MockPushRegistrationClient()
        let service = GroupPlanPushRegistrationService(
            authService: authService,
            pushClient: pushClient,
            bundleID: "com.benkaul.GetReady",
            environment: .sandbox
        )

        try await service.registerDeviceToken(Data([0x0A, 0xBC, 0x10]))

        #expect(await pushClient.token == nil)
    }
}

private actor MockPushRegistrationAuthClient: SupabaseAuthClient {
    private let session: SupabaseSession?

    init(session: SupabaseSession?) {
        self.session = session
    }

    func currentSession() -> SupabaseSession? {
        session
    }

    func signInWithApple(idToken: String, nonce: String) throws -> SupabaseSession {
        throw URLError(.unsupportedURL)
    }

    func signInWithGoogle() throws -> SupabaseSession {
        throw URLError(.unsupportedURL)
    }

    func signInAnonymously(displayName: String) throws -> SupabaseSession {
        throw URLError(.unsupportedURL)
    }

    func signOut() throws {}
}

private actor MockPushRegistrationClient: PushNotificationClient {
    private(set) var token: String?
    private(set) var environment: APNsEnvironment?
    private(set) var bundleID: String?

    func upsertDeviceToken(
        _ token: String,
        environment: APNsEnvironment,
        bundleID: String
    ) {
        self.token = token
        self.environment = environment
        self.bundleID = bundleID
    }
}
