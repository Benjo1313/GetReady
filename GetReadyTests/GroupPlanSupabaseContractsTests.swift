import Foundation
import Testing
@testable import GetReady

@Suite("Group plan Supabase contracts")
struct GroupPlanSupabaseContractsTests {
    @Test("configuration accepts http and https URLs with a non-empty publishable key")
    func configurationAcceptsValidValues() throws {
        let configuration = try SupabaseConfiguration(
            urlString: " http://127.0.0.1:54321 ",
            publishableKey: " local-key "
        )

        #expect(configuration.url.absoluteString == "http://127.0.0.1:54321")
        #expect(configuration.publishableKey == "local-key")
    }

    @Test("configuration rejects invalid URLs")
    func configurationRejectsInvalidURLs() {
        #expect(throws: SupabaseConfigurationError.invalidURL) {
            _ = try SupabaseConfiguration(urlString: "not a url", publishableKey: "key")
        }
    }

    @Test("configuration rejects blank publishable keys")
    func configurationRejectsBlankPublishableKeys() {
        #expect(throws: SupabaseConfigurationError.missingPublishableKey) {
            _ = try SupabaseConfiguration(urlString: "https://example.supabase.co", publishableKey: "  ")
        }
    }

    @Test("client enum raw values match the database contract")
    func rawValuesMatchDatabaseContract() {
        #expect(GroupPlanRole.host.rawValue == "host")
        #expect(GroupPlanRole.invitee.rawValue == "invitee")
        #expect(GroupPlanSharingTier.status.rawValue == "status")
        #expect(GroupPlanSharingTier.eta.rawValue == "eta")
        #expect(GroupPlanParticipantStatus.notStarted.rawValue == "not_started")
        #expect(GroupPlanParticipantStatus.onTrack.rawValue == "on_track")
        #expect(GroupPlanParticipantStatus.behind.rawValue == "behind")
        #expect(GroupPlanParticipantStatus.arrived.rawValue == "arrived")
    }

    @Test("auth client mock preserves anonymous and Apple sessions")
    func authClientMockPreservesSessions() async throws {
        let appleSession = SupabaseSession(userID: "apple-user", isAnonymous: false)
        let anonymousSession = SupabaseSession(userID: "anonymous-user", isAnonymous: true)
        let mock = MockSupabaseAuthClient(
            appleSession: appleSession,
            anonymousSession: anonymousSession
        )

        #expect(await mock.currentSession() == nil)
        #expect(try await mock.signInWithApple(idToken: "id-token", nonce: "nonce") == appleSession)
        #expect(await mock.currentSession() == appleSession)
        #expect(try await mock.signInAnonymously(displayName: "Alex") == anonymousSession)
        #expect(await mock.currentSession() == anonymousSession)
        try await mock.signOut()
        #expect(await mock.currentSession() == nil)
    }

    @Test("database client mock captures invite acceptance parameters")
    func databaseClientMockCapturesInviteAcceptance() async throws {
        let sharedEventID = UUID()
        let response = AcceptedGroupInvite.fixture(sharedEventID: sharedEventID)
        let mock = MockSupabaseDatabaseClient(acceptedInvite: response)

        let accepted = try await mock.acceptGroupInvite(
            inviteToken: "invite-token",
            displayName: "Alex",
            sharingTier: .eta
        )

        #expect(accepted == response)
        #expect(await mock.acceptedInviteToken == "invite-token")
        #expect(await mock.acceptedDisplayName == "Alex")
        #expect(await mock.acceptedSharingTier == .eta)
    }

    @Test("realtime client mock exposes subscription cancellation")
    func realtimeClientMockExposesCancellation() async throws {
        let sharedEventID = UUID()
        let event = GroupPlanRealtimeEvent.participantChanged(
            sharedEventID: sharedEventID,
            participantID: UUID()
        )
        let mock = MockSupabaseRealtimeClient()

        let subscription = try await mock.subscribeToSharedEvent(id: sharedEventID) { change in
            await mock.record(change)
        }

        await mock.emit(event)
        #expect(await mock.receivedEvents == [event])
        await subscription.cancel()
        #expect(await mock.isCancelled)
    }

    @Test("push client mock captures APNs token upsert")
    func pushClientMockCapturesTokenUpsert() async throws {
        let mock = MockPushNotificationClient()

        try await mock.upsertDeviceToken(
            "apns-token",
            environment: .sandbox,
            bundleID: "com.benkaul.GetReady"
        )

        #expect(await mock.lastToken == "apns-token")
        #expect(await mock.lastEnvironment == .sandbox)
        #expect(await mock.lastBundleID == "com.benkaul.GetReady")
    }
}

private actor MockSupabaseAuthClient: SupabaseAuthClient {
    private let appleSession: SupabaseSession
    private let anonymousSession: SupabaseSession
    private var session: SupabaseSession?

    init(appleSession: SupabaseSession, anonymousSession: SupabaseSession) {
        self.appleSession = appleSession
        self.anonymousSession = anonymousSession
    }

    func currentSession() -> SupabaseSession? {
        session
    }

    func signInWithApple(idToken: String, nonce: String) throws -> SupabaseSession {
        session = appleSession
        return appleSession
    }

    func signInWithGoogle() throws -> SupabaseSession {
        session = appleSession
        return appleSession
    }

    func signInAnonymously(displayName: String) throws -> SupabaseSession {
        session = anonymousSession
        return anonymousSession
    }

    func signOut() throws {
        session = nil
    }
}

private actor MockSupabaseDatabaseClient: SupabaseDatabaseClient {
    private let preview: GroupInvitePreview
    private let acceptedInvite: AcceptedGroupInvite
    private let participant: GroupPlanParticipant
    private let event: CreatedSharedEvent
    private let checkpoints: [CreatedSharedCheckpoint]
    private let inviteID: UUID
    private(set) var acceptedInviteToken: String?
    private(set) var acceptedDisplayName: String?
    private(set) var acceptedSharingTier: GroupPlanSharingTier?

    init(
        preview: GroupInvitePreview = .fixture(),
        acceptedInvite: AcceptedGroupInvite = .fixture(),
        participant: GroupPlanParticipant = .fixture(),
        event: CreatedSharedEvent = .fixture(),
        checkpoints: [CreatedSharedCheckpoint] = [.fixture()],
        inviteID: UUID = UUID()
    ) {
        self.preview = preview
        self.acceptedInvite = acceptedInvite
        self.participant = participant
        self.event = event
        self.checkpoints = checkpoints
        self.inviteID = inviteID
    }

    func createSharedEvent(_ draft: SharedEventDraft) throws -> CreatedSharedEvent {
        event
    }

    func createSharedCheckpoints(
        sharedEventID: UUID,
        checkpoints: [SharedCheckpointDraft]
    ) throws -> [CreatedSharedCheckpoint] {
        self.checkpoints
    }

    func createHostParticipant(
        sharedEventID: UUID,
        displayName: String
    ) throws -> GroupPlanParticipant {
        participant
    }

    func previewGroupInvite(inviteToken: String) throws -> GroupInvitePreview {
        preview
    }

    func acceptGroupInvite(
        inviteToken: String,
        displayName: String,
        sharingTier: GroupPlanSharingTier
    ) throws -> AcceptedGroupInvite {
        acceptedInviteToken = inviteToken
        acceptedDisplayName = displayName
        acceptedSharingTier = sharingTier
        return acceptedInvite
    }

    func createGroupInvite(sharedEventID: UUID, inviteToken: String) throws -> UUID {
        inviteID
    }

    func updateParticipantSharing(
        sharedEventID: UUID,
        sharingTier: GroupPlanSharingTier
    ) throws -> GroupPlanParticipant {
        participant
    }

    func updateParticipantStatus(_ update: ParticipantUpdate) throws -> GroupPlanParticipant {
        participant
    }

    func markParticipantArrived(sharedEventID: UUID) throws -> GroupPlanParticipant {
        participant
    }
}

private actor MockSupabaseRealtimeClient: SupabaseRealtimeClient {
    private var onChange: (@Sendable (GroupPlanRealtimeEvent) async -> Void)?
    private(set) var receivedEvents: [GroupPlanRealtimeEvent] = []
    private let subscription = MockGroupPlanRealtimeSubscription()

    var isCancelled: Bool {
        get async {
            await subscription.isCancelled
        }
    }

    func subscribeToSharedEvent(
        id sharedEventID: UUID,
        onChange: @Sendable @escaping (GroupPlanRealtimeEvent) async -> Void
    ) throws -> any GroupPlanRealtimeSubscription {
        self.onChange = onChange
        return subscription
    }

    func emit(_ event: GroupPlanRealtimeEvent) async {
        await onChange?(event)
    }

    func record(_ event: GroupPlanRealtimeEvent) {
        receivedEvents.append(event)
    }
}

private actor MockGroupPlanRealtimeSubscription: GroupPlanRealtimeSubscription {
    private(set) var isCancelled = false

    func cancel() {
        isCancelled = true
    }
}

private actor MockPushNotificationClient: PushNotificationClient {
    private(set) var lastToken: String?
    private(set) var lastEnvironment: APNsEnvironment?
    private(set) var lastBundleID: String?

    func upsertDeviceToken(
        _ token: String,
        environment: APNsEnvironment,
        bundleID: String
    ) {
        lastToken = token
        lastEnvironment = environment
        lastBundleID = bundleID
    }
}

private extension GroupInvitePreview {
    static func fixture(sharedEventID: UUID = UUID()) -> GroupInvitePreview {
        GroupInvitePreview(
            sharedEventID: sharedEventID,
            eventName: "Dinner downtown",
            hostDisplayName: "Ben",
            arrivalTime: Date(timeIntervalSince1970: 1_800_000_000),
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
            arrivalTime: Date(timeIntervalSince1970: 1_800_000_000),
            location: "North Star Cafe",
            latitude: 40.0,
            longitude: -73.0,
            timelineRevision: 1,
            role: .invitee,
            sharingTier: .status,
            status: .notStarted
        )
    }
}

private extension CreatedSharedEvent {
    static func fixture(sharedEventID: UUID = UUID()) -> CreatedSharedEvent {
        CreatedSharedEvent(
            id: sharedEventID,
            hostUserID: "host-user",
            name: "Dinner downtown",
            arrivalTime: Date(timeIntervalSince1970: 1_800_000_000),
            location: "North Star Cafe",
            latitude: 40.0,
            longitude: -73.0,
            timelineRevision: 1
        )
    }
}

private extension CreatedSharedCheckpoint {
    static func fixture(sharedEventID: UUID = UUID()) -> CreatedSharedCheckpoint {
        CreatedSharedCheckpoint(
            id: UUID(),
            sharedEventID: sharedEventID,
            name: "Leave",
            startTime: Date(timeIntervalSince1970: 1_800_000_000).addingTimeInterval(-900),
            position: 0
        )
    }
}

private extension GroupPlanParticipant {
    static func fixture(sharedEventID: UUID = UUID()) -> GroupPlanParticipant {
        GroupPlanParticipant(
            id: UUID(),
            sharedEventID: sharedEventID,
            userID: "anonymous-user",
            displayName: "Alex",
            role: .invitee,
            sharingTier: .status,
            status: .notStarted,
            etaArrivalTime: nil,
            etaUpdatedAt: nil,
            lastSeenTimelineRevision: 1,
            lastSeenAt: nil,
            joinedAt: Date(timeIntervalSince1970: 1_800_000_000)
        )
    }
}
