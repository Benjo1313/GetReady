import Foundation
import SwiftData
import Testing
@testable import GetReady

@MainActor
@Suite("ParticipantStatusSyncService")
struct ParticipantStatusSyncServiceTests {
    @Test("eta-sharing invitee publishes on-track status with ETA and updates the local mirror")
    func etaInviteePublishesOnTrackStatus() async throws {
        let now = Date(timeIntervalSince1970: 1_900_000_000)
        let roundedArrivalTime = roundedToMinute(now.addingTimeInterval(1_500))
        let sharedEventID = UUID()
        let container = try makeContainer()
        let context = ModelContext(container)
        let event = makePrepEvent(sharedEventID: sharedEventID, arrivalTime: now.addingTimeInterval(1_500))
        event.checkpoints = [
            Checkpoint(name: "Get dressed", startTime: now.addingTimeInterval(-300), durationMinutes: 600 / 60),
            Checkpoint(name: "Travel", startTime: now.addingTimeInterval(300), durationMinutes: 1_200 / 60),
        ]
        event.checkpoints.forEach { $0.event = event }
        context.insert(event)
        context.insert(
            Participant(
                id: UUID(),
                sharedEventID: sharedEventID,
                userID: "invitee-user",
                displayName: "Alex",
                role: .invitee,
                sharingTier: .eta,
                status: .notStarted,
                etaArrivalTime: nil,
                etaUpdatedAt: nil,
                lastSeenTimelineRevision: 1,
                lastSeenAt: nil,
                joinedAt: now.addingTimeInterval(-600)
            )
        )
        try context.save()

        let authService = GroupPlanAuthService(
            authClient: MockParticipantStatusAuthClient(
                session: SupabaseSession(userID: "invitee-user", isAnonymous: true)
            )
        )
        let databaseClient = MockParticipantStatusDatabaseClient()
        let service = ParticipantStatusSyncService(
            authService: authService,
            databaseClient: databaseClient,
            now: { now }
        )

        try await service.syncParticipantState(for: sharedEventID, in: context)

        #expect(await databaseClient.updatedStatuses.count == 1)
        #expect(await databaseClient.updatedStatuses[0].status == .onTrack)
        #expect(await databaseClient.updatedStatuses[0].etaArrivalTime == roundedArrivalTime)

        let participants = try context.fetch(FetchDescriptor<Participant>())
        #expect(participants.count == 1)
        #expect(participants[0].status == GroupPlanParticipantStatus.onTrack.rawValue)
        #expect(participants[0].etaArrivalTime == roundedArrivalTime)
    }

    @Test("status-only invitee publishes behind without ETA")
    func statusOnlyInviteePublishesBehindWithoutETA() async throws {
        let now = Date(timeIntervalSince1970: 1_900_000_000)
        let sharedEventID = UUID()
        let container = try makeContainer()
        let context = ModelContext(container)
        let event = makePrepEvent(sharedEventID: sharedEventID, arrivalTime: now.addingTimeInterval(1_800))
        event.checkpoints = [
            Checkpoint(name: "Hair", startTime: now.addingTimeInterval(-1_200), durationMinutes: 10),
            Checkpoint(name: "Travel", startTime: now.addingTimeInterval(-600), durationMinutes: 20),
        ]
        event.checkpoints.forEach { $0.event = event }
        context.insert(event)
        context.insert(
            Participant(
                id: UUID(),
                sharedEventID: sharedEventID,
                userID: "invitee-user",
                displayName: "Alex",
                role: .invitee,
                sharingTier: .status,
                status: .notStarted,
                etaArrivalTime: nil,
                etaUpdatedAt: nil,
                lastSeenTimelineRevision: 1,
                lastSeenAt: nil,
                joinedAt: now.addingTimeInterval(-600)
            )
        )
        try context.save()

        let authService = GroupPlanAuthService(
            authClient: MockParticipantStatusAuthClient(
                session: SupabaseSession(userID: "invitee-user", isAnonymous: true)
            )
        )
        let databaseClient = MockParticipantStatusDatabaseClient()
        let service = ParticipantStatusSyncService(
            authService: authService,
            databaseClient: databaseClient,
            now: { now }
        )

        try await service.syncParticipantState(for: sharedEventID, in: context)

        #expect(await databaseClient.updatedStatuses.count == 1)
        #expect(await databaseClient.updatedStatuses[0].status == .behind)
        #expect(await databaseClient.updatedStatuses[0].etaArrivalTime == nil)
    }

    @Test("completed prep marks the participant arrived")
    func completedPrepMarksParticipantArrived() async throws {
        let now = Date(timeIntervalSince1970: 1_900_000_000)
        let sharedEventID = UUID()
        let container = try makeContainer()
        let context = ModelContext(container)
        let event = makePrepEvent(sharedEventID: sharedEventID, arrivalTime: now.addingTimeInterval(900))
        let checkpoint = Checkpoint(name: "Travel", startTime: now.addingTimeInterval(-900), durationMinutes: 15)
        checkpoint.isCompleted = true
        checkpoint.event = event
        event.checkpoints = [checkpoint]
        context.insert(event)
        context.insert(
            Participant(
                id: UUID(),
                sharedEventID: sharedEventID,
                userID: "invitee-user",
                displayName: "Alex",
                role: .invitee,
                sharingTier: .eta,
                status: .onTrack,
                etaArrivalTime: now,
                etaUpdatedAt: now,
                lastSeenTimelineRevision: 1,
                lastSeenAt: nil,
                joinedAt: now.addingTimeInterval(-600)
            )
        )
        try context.save()

        let authService = GroupPlanAuthService(
            authClient: MockParticipantStatusAuthClient(
                session: SupabaseSession(userID: "invitee-user", isAnonymous: true)
            )
        )
        let databaseClient = MockParticipantStatusDatabaseClient()
        let service = ParticipantStatusSyncService(
            authService: authService,
            databaseClient: databaseClient,
            now: { now }
        )

        try await service.syncParticipantState(for: sharedEventID, in: context)

        #expect(await databaseClient.markedArrivedSharedEventIDs == [sharedEventID])
        #expect(await databaseClient.updatedStatuses.isEmpty)

        let participants = try context.fetch(FetchDescriptor<Participant>())
        #expect(participants[0].status == GroupPlanParticipantStatus.arrived.rawValue)
        #expect(participants[0].etaArrivalTime == nil)
    }

    @Test("syncing all local shared prep events publishes each linked participant")
    func syncingAllSharedPrepEventsPublishesEachLinkedParticipant() async throws {
        let now = Date(timeIntervalSince1970: 1_900_000_000)
        let firstID = UUID()
        let secondID = UUID()
        let container = try makeContainer()
        let context = ModelContext(container)
        let firstEvent = makePrepEvent(sharedEventID: firstID, arrivalTime: now.addingTimeInterval(1_200))
        let secondEvent = makePrepEvent(sharedEventID: secondID, arrivalTime: now.addingTimeInterval(2_400))
        firstEvent.checkpoints = [Checkpoint(name: "A", startTime: now.addingTimeInterval(-300), durationMinutes: 10)]
        secondEvent.checkpoints = [Checkpoint(name: "B", startTime: now.addingTimeInterval(300), durationMinutes: 10)]
        (firstEvent.checkpoints + secondEvent.checkpoints).forEach { $0.event = $0.name == "A" ? firstEvent : secondEvent }
        context.insert(firstEvent)
        context.insert(secondEvent)
        context.insert(makeInviteeParticipant(sharedEventID: firstID, userID: "invitee-user", joinedAt: now))
        context.insert(makeInviteeParticipant(sharedEventID: secondID, userID: "invitee-user", joinedAt: now))
        try context.save()

        let authService = GroupPlanAuthService(
            authClient: MockParticipantStatusAuthClient(
                session: SupabaseSession(userID: "invitee-user", isAnonymous: true)
            )
        )
        let databaseClient = MockParticipantStatusDatabaseClient()
        let service = ParticipantStatusSyncService(
            authService: authService,
            databaseClient: databaseClient,
            now: { now }
        )

        try await service.syncLocalParticipantStates(in: context)

        #expect(await databaseClient.updatedStatuses.count == 2)
    }

    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(
            for: Event.self, Checkpoint.self, SharedEvent.self, SharedCheckpoint.self, Participant.self,
            configurations: config
        )
    }

    private func makePrepEvent(sharedEventID: UUID, arrivalTime: Date) -> Event {
        Event(
            name: "Invite Dinner prep",
            arrivalTime: arrivalTime,
            sharedEventID: sharedEventID
        )
    }

    private func makeInviteeParticipant(sharedEventID: UUID, userID: String, joinedAt: Date) -> Participant {
        Participant(
            id: UUID(),
            sharedEventID: sharedEventID,
            userID: userID,
            displayName: "Alex",
            role: .invitee,
            sharingTier: .status,
            status: .notStarted,
            etaArrivalTime: nil,
            etaUpdatedAt: nil,
            lastSeenTimelineRevision: 1,
            lastSeenAt: nil,
            joinedAt: joinedAt
        )
    }

    private func roundedToMinute(_ date: Date) -> Date {
        Date(timeIntervalSince1970: floor(date.timeIntervalSince1970 / 60) * 60)
    }
}

private actor MockParticipantStatusAuthClient: SupabaseAuthClient {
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

private actor MockParticipantStatusDatabaseClient: SupabaseDatabaseClient {
    private(set) var updatedStatuses: [ParticipantUpdate] = []
    private(set) var markedArrivedSharedEventIDs: [UUID] = []

    func updateParticipantStatus(_ update: ParticipantUpdate) throws -> GroupPlanParticipant {
        updatedStatuses.append(update)
        return GroupPlanParticipant(
            id: UUID(),
            sharedEventID: update.sharedEventID,
            userID: "invitee-user",
            displayName: "Alex",
            role: .invitee,
            sharingTier: update.etaArrivalTime == nil ? .status : .eta,
            status: update.status,
            etaArrivalTime: update.etaArrivalTime,
            etaUpdatedAt: update.etaArrivalTime,
            lastSeenTimelineRevision: 1,
            lastSeenAt: update.etaArrivalTime,
            joinedAt: Date(timeIntervalSince1970: 1_900_000_000)
        )
    }

    func markParticipantArrived(sharedEventID: UUID) throws -> GroupPlanParticipant {
        markedArrivedSharedEventIDs.append(sharedEventID)
        return GroupPlanParticipant(
            id: UUID(),
            sharedEventID: sharedEventID,
            userID: "invitee-user",
            displayName: "Alex",
            role: .invitee,
            sharingTier: .eta,
            status: .arrived,
            etaArrivalTime: nil,
            etaUpdatedAt: nil,
            lastSeenTimelineRevision: 1,
            lastSeenAt: Date(timeIntervalSince1970: 1_900_000_000),
            joinedAt: Date(timeIntervalSince1970: 1_900_000_000)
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

    func previewGroupInvite(inviteToken: String) throws -> GroupInvitePreview {
        throw URLError(.unsupportedURL)
    }

    func acceptGroupInvite(
        inviteToken: String,
        displayName: String,
        sharingTier: GroupPlanSharingTier
    ) throws -> AcceptedGroupInvite {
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

    func fetchSharedEventSnapshots() throws -> [SharedEventSnapshot] {
        throw URLError(.unsupportedURL)
    }
}
