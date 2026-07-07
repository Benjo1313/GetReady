import Foundation
import SwiftData
import Testing
@testable import GetReady

@MainActor
@Suite("SharedEventSyncService")
struct SharedEventSyncServiceTests {
    @Test("sync fetches visible shared events and replaces the local mirror")
    func syncVisibleSharedEvents() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let retained = SharedEventSnapshot.fixture(eventName: "Synced")
        let stale = SharedEventCreationResult.fixture(eventName: "Stale")
        try SharedEventLocalStore().upsertCreatedSharedEvent(stale, in: context)

        let databaseClient = MockSyncDatabaseClient(snapshots: [retained])
        let service = SharedEventSyncService(databaseClient: databaseClient)

        try await service.syncVisibleSharedEvents(in: context)

        #expect(await databaseClient.fetchCount == 1)
        let events = try context.fetch(FetchDescriptor<SharedEvent>())
        #expect(events.count == 1)
        #expect(events[0].name == "Synced")
        #expect(events[0].checkpoints.map(\.name) == ["Leave"])
    }

    @Test("sync failure preserves existing local mirror")
    func syncFailurePreservesExistingMirror() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let existing = SharedEventCreationResult.fixture(eventName: "Existing")
        try SharedEventLocalStore().upsertCreatedSharedEvent(existing, in: context)

        let databaseClient = MockSyncDatabaseClient(error: URLError(.notConnectedToInternet))
        let service = SharedEventSyncService(databaseClient: databaseClient)

        do {
            try await service.syncVisibleSharedEvents(in: context)
            Issue.record("Expected sync to throw")
        } catch {
            let events = try context.fetch(FetchDescriptor<SharedEvent>())
            #expect(events.count == 1)
            #expect(events[0].name == "Existing")
        }
    }

    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(
            for: SharedEvent.self, SharedCheckpoint.self, Participant.self,
            configurations: config
        )
    }
}

private actor MockSyncDatabaseClient: SupabaseDatabaseClient {
    private let snapshots: [SharedEventSnapshot]
    private let error: (any Error)?
    private(set) var fetchCount = 0

    init(snapshots: [SharedEventSnapshot] = [], error: (any Error)? = nil) {
        self.snapshots = snapshots
        self.error = error
    }

    func fetchSharedEventSnapshots() async throws -> [SharedEventSnapshot] {
        fetchCount += 1
        if let error {
            throw error
        }
        return snapshots
    }

    func createSharedEvent(_ draft: SharedEventDraft) async throws -> CreatedSharedEvent {
        throw URLError(.unsupportedURL)
    }

    func createSharedCheckpoints(
        sharedEventID: UUID,
        checkpoints: [SharedCheckpointDraft]
    ) async throws -> [CreatedSharedCheckpoint] {
        throw URLError(.unsupportedURL)
    }

    func createHostParticipant(
        sharedEventID: UUID,
        displayName: String
    ) async throws -> GroupPlanParticipant {
        throw URLError(.unsupportedURL)
    }

    func previewGroupInvite(inviteToken: String) async throws -> GroupInvitePreview {
        throw URLError(.unsupportedURL)
    }

    func acceptGroupInvite(
        inviteToken: String,
        displayName: String,
        sharingTier: GroupPlanSharingTier
    ) async throws -> AcceptedGroupInvite {
        throw URLError(.unsupportedURL)
    }

    func createGroupInvite(sharedEventID: UUID, inviteToken: String) async throws -> UUID {
        throw URLError(.unsupportedURL)
    }

    func updateParticipantSharing(
        sharedEventID: UUID,
        sharingTier: GroupPlanSharingTier
    ) async throws -> GroupPlanParticipant {
        throw URLError(.unsupportedURL)
    }

    func updateParticipantStatus(_ update: ParticipantUpdate) async throws -> GroupPlanParticipant {
        throw URLError(.unsupportedURL)
    }

    func markParticipantArrived(sharedEventID: UUID) async throws -> GroupPlanParticipant {
        throw URLError(.unsupportedURL)
    }
}

private extension SharedEventSnapshot {
    static func fixture(
        sharedEventID: UUID = UUID(),
        eventName: String = "Dinner"
    ) -> SharedEventSnapshot {
        let result = SharedEventCreationResult.fixture(
            sharedEventID: sharedEventID,
            eventName: eventName,
            checkpointNames: ["Leave"]
        )
        return SharedEventSnapshot(
            event: result.event,
            checkpoints: result.checkpoints,
            participants: [result.hostParticipant]
        )
    }
}

private extension SharedEventCreationResult {
    static func fixture(
        sharedEventID: UUID = UUID(),
        eventName: String = "Dinner",
        checkpointNames: [String] = ["Leave"]
    ) -> SharedEventCreationResult {
        let arrivalTime = Date(timeIntervalSince1970: 1_900_100_000)
        let checkpoints = checkpointNames.enumerated().map { index, name in
            CreatedSharedCheckpoint(
                id: UUID(),
                sharedEventID: sharedEventID,
                name: name,
                startTime: arrivalTime.addingTimeInterval(Double(index - checkpointNames.count) * 900),
                position: index
            )
        }

        return SharedEventCreationResult(
            event: CreatedSharedEvent(
                id: sharedEventID,
                hostUserID: "host-user",
                name: eventName,
                arrivalTime: arrivalTime,
                location: "123 Main",
                latitude: nil,
                longitude: nil,
                timelineRevision: 1
            ),
            checkpoints: checkpoints,
            hostParticipant: GroupPlanParticipant(
                id: UUID(),
                sharedEventID: sharedEventID,
                userID: "host-user",
                displayName: "Ben",
                role: .host,
                sharingTier: .full,
                status: .notStarted,
                etaArrivalTime: nil,
                etaUpdatedAt: nil,
                lastSeenTimelineRevision: nil,
                lastSeenAt: nil,
                joinedAt: arrivalTime.addingTimeInterval(-3_600)
            ),
            inviteID: UUID(),
            inviteToken: "invite-token"
        )
    }
}
