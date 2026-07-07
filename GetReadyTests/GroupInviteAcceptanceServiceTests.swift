import Foundation
import Testing
@testable import GetReady

@Suite("Group invite acceptance service")
struct GroupInviteAcceptanceServiceTests {
    @Test("preview trims invite token and uses narrow database RPC")
    func previewTrimsInviteToken() async throws {
        let authClient = MockInviteAuthClient()
        let authService = GroupPlanAuthService(authClient: authClient)
        let database = MockInviteDatabaseClient()
        let service = GroupInviteAcceptanceService(
            authService: authService,
            databaseClient: database
        )

        let preview = try await service.previewGroupInvite(inviteToken: " raw-token ")

        #expect(preview.eventName == "Dinner downtown")
        #expect(await database.previewTokens == ["raw-token"])
    }

    @Test("blank invite token is rejected before the database is called")
    func rejectsBlankInviteToken() async {
        let authClient = MockInviteAuthClient()
        let authService = GroupPlanAuthService(authClient: authClient)
        let database = MockInviteDatabaseClient()
        let service = GroupInviteAcceptanceService(
            authService: authService,
            databaseClient: database
        )

        await #expect(throws: GroupInviteAcceptanceError.blankInviteToken) {
            _ = try await service.previewGroupInvite(inviteToken: " ")
        }
        await #expect(throws: GroupInviteAcceptanceError.blankInviteToken) {
            _ = try await service.acceptGroupInvite(
                inviteToken: "\n",
                displayName: "Alex",
                sharingTier: .status
            )
        }

        #expect(await database.previewTokens.isEmpty)
        #expect(await database.acceptTokens.isEmpty)
    }

    @Test("accept signs out users in anonymously and forwards normalized values")
    func acceptSignsOutUsersInAnonymously() async throws {
        let authClient = MockInviteAuthClient(
            anonymousSession: SupabaseSession(userID: "guest-user", isAnonymous: true)
        )
        let authService = GroupPlanAuthService(authClient: authClient)
        let database = MockInviteDatabaseClient()
        let service = GroupInviteAcceptanceService(
            authService: authService,
            databaseClient: database
        )

        let accepted = try await service.acceptGroupInvite(
            inviteToken: " raw-token ",
            displayName: " Alex ",
            sharingTier: .eta
        )

        #expect(accepted.sharingTier == .eta)
        #expect(await authClient.anonymousDisplayNames == ["Alex"])
        #expect(await database.acceptTokens == ["raw-token"])
        #expect(await database.acceptDisplayNames == ["Alex"])
        #expect(await database.acceptSharingTiers == [.eta])
    }

    @Test("accept reuses an existing session for duplicate accepts")
    func acceptReusesExistingSessionForDuplicateAccepts() async throws {
        let authClient = MockInviteAuthClient(
            currentSession: SupabaseSession(userID: "guest-user", isAnonymous: true),
            anonymousSession: SupabaseSession(userID: "guest-user", isAnonymous: true)
        )
        let authService = GroupPlanAuthService(authClient: authClient)
        let database = MockInviteDatabaseClient()
        let service = GroupInviteAcceptanceService(
            authService: authService,
            databaseClient: database
        )

        _ = try await service.acceptGroupInvite(
            inviteToken: "raw-token",
            displayName: "Alex",
            sharingTier: .status
        )
        _ = try await service.acceptGroupInvite(
            inviteToken: "raw-token",
            displayName: "Alex",
            sharingTier: .status
        )

        #expect(await authClient.anonymousDisplayNames.isEmpty)
        #expect(await database.acceptTokens == ["raw-token", "raw-token"])
    }

    @Test("accept rejects blank display name and unsupported full sharing")
    func acceptRejectsInvalidInput() async {
        let authClient = MockInviteAuthClient()
        let authService = GroupPlanAuthService(authClient: authClient)
        let database = MockInviteDatabaseClient()
        let service = GroupInviteAcceptanceService(
            authService: authService,
            databaseClient: database
        )

        await #expect(throws: GroupInviteAcceptanceError.blankDisplayName) {
            _ = try await service.acceptGroupInvite(
                inviteToken: "raw-token",
                displayName: " ",
                sharingTier: .status
            )
        }
        await #expect(throws: GroupInviteAcceptanceError.unsupportedSharingTier) {
            _ = try await service.acceptGroupInvite(
                inviteToken: "raw-token",
                displayName: "Alex",
                sharingTier: .full
            )
        }

        #expect(await authClient.anonymousDisplayNames.isEmpty)
        #expect(await database.acceptTokens.isEmpty)
    }
}

private actor MockInviteAuthClient: SupabaseAuthClient {
    private var session: SupabaseSession?
    private let anonymousSession: SupabaseSession
    private(set) var anonymousDisplayNames: [String] = []

    init(
        currentSession: SupabaseSession? = nil,
        anonymousSession: SupabaseSession = SupabaseSession(userID: "guest-user", isAnonymous: true)
    ) {
        self.session = currentSession
        self.anonymousSession = anonymousSession
    }

    func currentSession() -> SupabaseSession? {
        session
    }

    func signInWithApple(idToken: String, nonce: String) throws -> SupabaseSession {
        let session = SupabaseSession(userID: "apple-user", isAnonymous: false)
        self.session = session
        return session
    }

    func signInWithGoogle() throws -> SupabaseSession {
        let session = SupabaseSession(userID: "google-user", isAnonymous: false)
        self.session = session
        return session
    }

    func signInAnonymously(displayName: String) throws -> SupabaseSession {
        anonymousDisplayNames.append(displayName)
        session = anonymousSession
        return anonymousSession
    }

    func signOut() {
        session = nil
    }
}

private actor MockInviteDatabaseClient: SupabaseDatabaseClient {
    private let preview: GroupInvitePreview
    private let acceptedInvite: AcceptedGroupInvite
    private(set) var previewTokens: [String] = []
    private(set) var acceptTokens: [String] = []
    private(set) var acceptDisplayNames: [String] = []
    private(set) var acceptSharingTiers: [GroupPlanSharingTier] = []

    init(
        preview: GroupInvitePreview = .fixture(),
        acceptedInvite: AcceptedGroupInvite = .fixture()
    ) {
        self.preview = preview
        self.acceptedInvite = acceptedInvite
    }

    func previewGroupInvite(inviteToken: String) throws -> GroupInvitePreview {
        previewTokens.append(inviteToken)
        return preview
    }

    func acceptGroupInvite(
        inviteToken: String,
        displayName: String,
        sharingTier: GroupPlanSharingTier
    ) throws -> AcceptedGroupInvite {
        acceptTokens.append(inviteToken)
        acceptDisplayNames.append(displayName)
        acceptSharingTiers.append(sharingTier)
        return AcceptedGroupInvite(
            participantID: acceptedInvite.participantID,
            sharedEventID: acceptedInvite.sharedEventID,
            eventName: acceptedInvite.eventName,
            arrivalTime: acceptedInvite.arrivalTime,
            location: acceptedInvite.location,
            latitude: acceptedInvite.latitude,
            longitude: acceptedInvite.longitude,
            timelineRevision: acceptedInvite.timelineRevision,
            role: acceptedInvite.role,
            sharingTier: sharingTier,
            status: acceptedInvite.status
        )
    }

    func createSharedEvent(_ draft: SharedEventDraft) throws -> CreatedSharedEvent {
        throw URLError(.unsupportedURL)
    }

    func createSharedCheckpoints(
        sharedEventID: UUID,
        checkpoints: [SharedCheckpointDraft]
    ) throws -> [CreatedSharedCheckpoint] {
        throw URLError(.unsupportedURL)
    }

    func createHostParticipant(
        sharedEventID: UUID,
        displayName: String
    ) throws -> GroupPlanParticipant {
        throw URLError(.unsupportedURL)
    }

    func createGroupInvite(sharedEventID: UUID, inviteToken: String) throws -> UUID {
        throw URLError(.unsupportedURL)
    }

    func updateParticipantSharing(
        sharedEventID: UUID,
        sharingTier: GroupPlanSharingTier
    ) throws -> GroupPlanParticipant {
        throw URLError(.unsupportedURL)
    }

    func updateParticipantStatus(_ update: ParticipantUpdate) throws -> GroupPlanParticipant {
        throw URLError(.unsupportedURL)
    }

    func markParticipantArrived(sharedEventID: UUID) throws -> GroupPlanParticipant {
        throw URLError(.unsupportedURL)
    }
}

private extension GroupInvitePreview {
    static func fixture(sharedEventID: UUID = UUID()) -> GroupInvitePreview {
        GroupInvitePreview(
            sharedEventID: sharedEventID,
            eventName: "Dinner downtown",
            hostDisplayName: "Ben",
            arrivalTime: Date(timeIntervalSince1970: 1_900_000_000),
            location: "North Star Cafe"
        )
    }
}

private extension AcceptedGroupInvite {
    static func fixture(sharedEventID: UUID = UUID()) -> AcceptedGroupInvite {
        AcceptedGroupInvite(
            participantID: UUID(),
            sharedEventID: sharedEventID,
            eventName: "Dinner downtown",
            arrivalTime: Date(timeIntervalSince1970: 1_900_000_000),
            location: "North Star Cafe",
            latitude: nil,
            longitude: nil,
            timelineRevision: 1,
            role: .invitee,
            sharingTier: .status,
            status: .notStarted
        )
    }
}
