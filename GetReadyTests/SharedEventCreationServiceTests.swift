import Foundation
import Testing
@testable import GetReady

@Suite("Shared event creation service")
struct SharedEventCreationServiceTests {
    @Test("signed-in host creates event, checkpoints, host participant, and invite")
    func signedInHostCreatesSharedEvent() async throws {
        let eventID = UUID()
        let inviteID = UUID()
        let arrivalTime = Date(timeIntervalSince1970: 1_800_000_000)
        let firstCheckpointTime = arrivalTime.addingTimeInterval(-1_800)
        let secondCheckpointTime = arrivalTime.addingTimeInterval(-900)
        let auth = MockPhaseCCreationAuthClient(
            session: SupabaseSession(userID: "host-user", isAnonymous: false)
        )
        let database = MockPhaseCCreationDatabaseClient(
            event: .fixture(id: eventID, arrivalTime: arrivalTime),
            inviteID: inviteID
        )
        let service = SharedEventCreationService(
            authClient: auth,
            databaseClient: database,
            inviteTokenGenerator: StaticInviteTokenGenerator(token: "invite-token-12345678901234567890123456789012")
        )

        let result = try await service.createSharedEvent(
            SharedEventCreationRequest(
                name: "  Dinner downtown  ",
                hostDisplayName: "  Ben  ",
                arrivalTime: arrivalTime,
                location: "  North Star Cafe  ",
                latitude: 40.0,
                longitude: -73.0,
                checkpoints: [
                    SharedEventCheckpointInput(name: "  Shower  ", startTime: firstCheckpointTime),
                    SharedEventCheckpointInput(name: "Leave", startTime: secondCheckpointTime),
                ]
            )
        )

        #expect(result.event.id == eventID)
        #expect(result.inviteID == inviteID)
        #expect(result.inviteToken == "invite-token-12345678901234567890123456789012")
        #expect(await database.createdEventDrafts == [
            SharedEventDraft(
                name: "Dinner downtown",
                arrivalTime: arrivalTime,
                location: "North Star Cafe",
                latitude: 40.0,
                longitude: -73.0
            ),
        ])
        #expect(await database.createdCheckpointDrafts == [
            SharedCheckpointDraft(name: "Shower", startTime: firstCheckpointTime, position: 0),
            SharedCheckpointDraft(name: "Leave", startTime: secondCheckpointTime, position: 1),
        ])
        #expect(await database.hostParticipantDisplayNames == ["Ben"])
        #expect(await database.createdInviteTokens == ["invite-token-12345678901234567890123456789012"])
    }

    @Test("signed-out and anonymous users cannot create host events")
    func rejectsMissingOrAnonymousHostSession() async {
        let signedOutDatabase = MockPhaseCCreationDatabaseClient()
        let signedOutService = SharedEventCreationService(
            authClient: MockPhaseCCreationAuthClient(session: nil),
            databaseClient: signedOutDatabase,
            inviteTokenGenerator: StaticInviteTokenGenerator()
        )
        let anonymousDatabase = MockPhaseCCreationDatabaseClient()
        let anonymousService = SharedEventCreationService(
            authClient: MockPhaseCCreationAuthClient(
                session: SupabaseSession(userID: "guest-user", isAnonymous: true)
            ),
            databaseClient: anonymousDatabase,
            inviteTokenGenerator: StaticInviteTokenGenerator()
        )

        await #expect(throws: SharedEventCreationError.hostSignInRequired) {
            try await signedOutService.createSharedEvent(.validFixture())
        }
        await #expect(throws: SharedEventCreationError.permanentHostSignInRequired) {
            try await anonymousService.createSharedEvent(.validFixture())
        }

        #expect(await signedOutDatabase.totalWriteCount == 0)
        #expect(await anonymousDatabase.totalWriteCount == 0)
    }

    @Test("validation rejects incomplete event input before database writes")
    func validationRejectsIncompleteInput() async {
        let database = MockPhaseCCreationDatabaseClient()
        let service = SharedEventCreationService(
            authClient: MockPhaseCCreationAuthClient(
                session: SupabaseSession(userID: "host-user", isAnonymous: false)
            ),
            databaseClient: database,
            inviteTokenGenerator: StaticInviteTokenGenerator()
        )
        let valid = SharedEventCreationRequest.validFixture()

        await #expect(throws: SharedEventCreationError.blankEventName) {
            try await service.createSharedEvent(valid.replacing(name: " "))
        }
        await #expect(throws: SharedEventCreationError.blankHostDisplayName) {
            try await service.createSharedEvent(valid.replacing(hostDisplayName: "\n"))
        }
        await #expect(throws: SharedEventCreationError.missingCheckpoints) {
            try await service.createSharedEvent(valid.replacing(checkpoints: []))
        }
        await #expect(throws: SharedEventCreationError.blankCheckpointName) {
            try await service.createSharedEvent(
                valid.replacing(checkpoints: [
                    SharedEventCheckpointInput(name: " ", startTime: valid.arrivalTime.addingTimeInterval(-60)),
                ])
            )
        }

        #expect(await database.totalWriteCount == 0)
    }

    @Test("validation rejects checkpoints after arrival or out of order")
    func validationRejectsInvalidCheckpointTiming() async {
        let database = MockPhaseCCreationDatabaseClient()
        let service = SharedEventCreationService(
            authClient: MockPhaseCCreationAuthClient(
                session: SupabaseSession(userID: "host-user", isAnonymous: false)
            ),
            databaseClient: database,
            inviteTokenGenerator: StaticInviteTokenGenerator()
        )
        let valid = SharedEventCreationRequest.validFixture()

        await #expect(throws: SharedEventCreationError.checkpointStartAfterArrival) {
            try await service.createSharedEvent(
                valid.replacing(checkpoints: [
                    SharedEventCheckpointInput(
                        name: "Late",
                        startTime: valid.arrivalTime.addingTimeInterval(60)
                    ),
                ])
            )
        }
        await #expect(throws: SharedEventCreationError.checkpointsOutOfOrder) {
            try await service.createSharedEvent(
                valid.replacing(checkpoints: [
                    SharedEventCheckpointInput(
                        name: "Second",
                        startTime: valid.arrivalTime.addingTimeInterval(-60)
                    ),
                    SharedEventCheckpointInput(
                        name: "First",
                        startTime: valid.arrivalTime.addingTimeInterval(-120)
                    ),
                ])
            )
        }

        #expect(await database.totalWriteCount == 0)
    }

    @Test("checkpoint failures prevent host participant and invite creation")
    func checkpointFailureStopsLaterWrites() async {
        let database = MockPhaseCCreationDatabaseClient(errorStep: .checkpoints)
        let service = SharedEventCreationService(
            authClient: MockPhaseCCreationAuthClient(
                session: SupabaseSession(userID: "host-user", isAnonymous: false)
            ),
            databaseClient: database,
            inviteTokenGenerator: StaticInviteTokenGenerator()
        )

        await #expect(throws: MockPhaseCCreationError.forcedFailure) {
            try await service.createSharedEvent(.validFixture())
        }

        #expect(await database.createdEventDrafts.count == 1)
        #expect(await database.hostParticipantDisplayNames.isEmpty)
        #expect(await database.createdInviteTokens.isEmpty)
    }

    @Test("blank generated invite token fails before invite row creation")
    func blankInviteTokenFailsBeforeInviteRowCreation() async {
        let database = MockPhaseCCreationDatabaseClient()
        let service = SharedEventCreationService(
            authClient: MockPhaseCCreationAuthClient(
                session: SupabaseSession(userID: "host-user", isAnonymous: false)
            ),
            databaseClient: database,
            inviteTokenGenerator: StaticInviteTokenGenerator(token: " ")
        )

        await #expect(throws: SharedEventCreationError.blankInviteToken) {
            try await service.createSharedEvent(.validFixture())
        }

        #expect(await database.createdEventDrafts.count == 1)
        #expect(await database.createdCheckpointDrafts.count == 1)
        #expect(await database.hostParticipantDisplayNames.count == 1)
        #expect(await database.createdInviteTokens.isEmpty)
    }

    @Test("invite creation failure is surfaced after required rows are written")
    func inviteCreationFailureIsSurfaced() async {
        let database = MockPhaseCCreationDatabaseClient(errorStep: .invite)
        let service = SharedEventCreationService(
            authClient: MockPhaseCCreationAuthClient(
                session: SupabaseSession(userID: "host-user", isAnonymous: false)
            ),
            databaseClient: database,
            inviteTokenGenerator: StaticInviteTokenGenerator()
        )

        await #expect(throws: MockPhaseCCreationError.forcedFailure) {
            try await service.createSharedEvent(.validFixture())
        }

        #expect(await database.createdEventDrafts.count == 1)
        #expect(await database.createdCheckpointDrafts.count == 1)
        #expect(await database.hostParticipantDisplayNames.count == 1)
        #expect(await database.createdInviteTokens == ["invite-token-12345678901234567890123456789012"])
    }
}

private actor MockPhaseCCreationAuthClient: SupabaseAuthClient {
    private let session: SupabaseSession?

    init(session: SupabaseSession?) {
        self.session = session
    }

    func currentSession() -> SupabaseSession? {
        session
    }

    func signInWithApple(idToken: String, nonce: String) throws -> SupabaseSession {
        SupabaseSession(userID: "host-user", isAnonymous: false)
    }

    func signInWithGoogle() throws -> SupabaseSession {
        SupabaseSession(userID: "host-user", isAnonymous: false)
    }

    func signInAnonymously(displayName: String) throws -> SupabaseSession {
        SupabaseSession(userID: "guest-user", isAnonymous: true)
    }

    func signOut() throws {}
}

private actor MockPhaseCCreationDatabaseClient: SupabaseDatabaseClient {
    enum Step {
        case event
        case checkpoints
        case hostParticipant
        case invite
    }

    private let event: CreatedSharedEvent
    private let inviteID: UUID
    private let errorStep: Step?
    private(set) var createdEventDrafts: [SharedEventDraft] = []
    private(set) var createdCheckpointDrafts: [SharedCheckpointDraft] = []
    private(set) var hostParticipantDisplayNames: [String] = []
    private(set) var createdInviteTokens: [String] = []

    var totalWriteCount: Int {
        createdEventDrafts.count
            + createdCheckpointDrafts.count
            + hostParticipantDisplayNames.count
            + createdInviteTokens.count
    }

    init(
        event: CreatedSharedEvent = .fixture(),
        inviteID: UUID = UUID(),
        errorStep: Step? = nil
    ) {
        self.event = event
        self.inviteID = inviteID
        self.errorStep = errorStep
    }

    func createSharedEvent(_ draft: SharedEventDraft) throws -> CreatedSharedEvent {
        if errorStep == .event {
            throw MockPhaseCCreationError.forcedFailure
        }

        createdEventDrafts.append(draft)
        return event
    }

    func createSharedCheckpoints(
        sharedEventID: UUID,
        checkpoints: [SharedCheckpointDraft]
    ) throws -> [CreatedSharedCheckpoint] {
        if errorStep == .checkpoints {
            throw MockPhaseCCreationError.forcedFailure
        }

        createdCheckpointDrafts.append(contentsOf: checkpoints)
        return checkpoints.map {
            CreatedSharedCheckpoint(
                id: UUID(),
                sharedEventID: sharedEventID,
                name: $0.name,
                startTime: $0.startTime,
                position: $0.position
            )
        }
    }

    func createHostParticipant(
        sharedEventID: UUID,
        displayName: String
    ) throws -> GroupPlanParticipant {
        if errorStep == .hostParticipant {
            throw MockPhaseCCreationError.forcedFailure
        }

        hostParticipantDisplayNames.append(displayName)
        return .fixture(sharedEventID: sharedEventID, displayName: displayName)
    }

    func createGroupInvite(sharedEventID: UUID, inviteToken: String) throws -> UUID {
        createdInviteTokens.append(inviteToken)

        if errorStep == .invite {
            throw MockPhaseCCreationError.forcedFailure
        }

        return inviteID
    }

    func previewGroupInvite(inviteToken: String) throws -> GroupInvitePreview {
        .fixture(sharedEventID: event.id)
    }

    func acceptGroupInvite(
        inviteToken: String,
        displayName: String,
        sharingTier: GroupPlanSharingTier
    ) throws -> AcceptedGroupInvite {
        .fixture(sharedEventID: event.id)
    }

    func updateParticipantSharing(
        sharedEventID: UUID,
        sharingTier: GroupPlanSharingTier
    ) throws -> GroupPlanParticipant {
        .fixture(sharedEventID: sharedEventID)
    }

    func updateParticipantStatus(_ update: ParticipantUpdate) throws -> GroupPlanParticipant {
        .fixture(sharedEventID: update.sharedEventID)
    }

    func markParticipantArrived(sharedEventID: UUID) throws -> GroupPlanParticipant {
        .fixture(sharedEventID: sharedEventID)
    }
}

private struct StaticInviteTokenGenerator: GroupPlanInviteTokenGenerator {
    let token: String

    init(token: String = "invite-token-12345678901234567890123456789012") {
        self.token = token
    }

    func makeInviteToken() -> String {
        token
    }
}

private enum MockPhaseCCreationError: Error, Equatable {
    case forcedFailure
}

private extension SharedEventCreationRequest {
    static func validFixture() -> SharedEventCreationRequest {
        let arrivalTime = Date(timeIntervalSince1970: 1_800_000_000)
        return SharedEventCreationRequest(
            name: "Dinner downtown",
            hostDisplayName: "Ben",
            arrivalTime: arrivalTime,
            location: "North Star Cafe",
            checkpoints: [
                SharedEventCheckpointInput(
                    name: "Leave",
                    startTime: arrivalTime.addingTimeInterval(-900)
                ),
            ]
        )
    }

    func replacing(
        name: String? = nil,
        hostDisplayName: String? = nil,
        checkpoints: [SharedEventCheckpointInput]? = nil
    ) -> SharedEventCreationRequest {
        SharedEventCreationRequest(
            name: name ?? self.name,
            hostDisplayName: hostDisplayName ?? self.hostDisplayName,
            arrivalTime: arrivalTime,
            location: location,
            latitude: latitude,
            longitude: longitude,
            checkpoints: checkpoints ?? self.checkpoints
        )
    }
}

private extension CreatedSharedEvent {
    static func fixture(
        id: UUID = UUID(),
        arrivalTime: Date = Date(timeIntervalSince1970: 1_800_000_000)
    ) -> CreatedSharedEvent {
        CreatedSharedEvent(
            id: id,
            hostUserID: "host-user",
            name: "Dinner downtown",
            arrivalTime: arrivalTime,
            location: "North Star Cafe",
            latitude: 40.0,
            longitude: -73.0,
            timelineRevision: 1
        )
    }
}

private extension GroupInvitePreview {
    static func fixture(sharedEventID: UUID) -> GroupInvitePreview {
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
    static func fixture(sharedEventID: UUID) -> AcceptedGroupInvite {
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

private extension GroupPlanParticipant {
    static func fixture(
        sharedEventID: UUID,
        displayName: String = "Ben"
    ) -> GroupPlanParticipant {
        GroupPlanParticipant(
            id: UUID(),
            sharedEventID: sharedEventID,
            userID: "host-user",
            displayName: displayName,
            role: .host,
            sharingTier: .full,
            status: .notStarted,
            etaArrivalTime: nil,
            etaUpdatedAt: nil,
            lastSeenTimelineRevision: 1,
            lastSeenAt: nil,
            joinedAt: Date(timeIntervalSince1970: 1_800_000_000)
        )
    }
}
