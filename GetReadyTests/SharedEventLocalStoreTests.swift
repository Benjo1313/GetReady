import Foundation
import SwiftData
import Testing
@testable import GetReady

@MainActor
@Suite("SharedEventLocalStore")
struct SharedEventLocalStoreTests {
    @Test("created shared event result is mirrored locally with checkpoints and host participant")
    func insertsCreatedSharedEvent() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let now = Date(timeIntervalSince1970: 1_900_000_000)
        let result = SharedEventCreationResult.fixture()
        let store = SharedEventLocalStore(now: { now })

        let event = try store.upsertCreatedSharedEvent(result, in: context)

        #expect(event.id == result.event.id)
        #expect(event.name == result.event.name)
        #expect(event.hostDisplayName == result.hostParticipant.displayName)
        #expect(event.createdAt == now)
        #expect(event.updatedAt == now)

        let events = try context.fetch(FetchDescriptor<SharedEvent>())
        #expect(events.count == 1)
        #expect(events[0].checkpoints.sorted { $0.position < $1.position }.map(\.name) == ["Get dressed", "Leave"])
        #expect(events[0].participants.map(\.displayName) == ["Ben"])
    }

    @Test("upsert updates existing mirror instead of duplicating rows")
    func upsertsExistingSharedEvent() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let sharedEventID = UUID()
        let firstDate = Date(timeIntervalSince1970: 1_900_000_000)
        let secondDate = firstDate.addingTimeInterval(60)
        let store = SharedEventLocalStore(now: { firstDate })
        let initial = SharedEventCreationResult.fixture(sharedEventID: sharedEventID, eventName: "Dinner")

        try store.upsertCreatedSharedEvent(initial, in: context)

        let updatedStore = SharedEventLocalStore(now: { secondDate })
        let updated = SharedEventCreationResult.fixture(
            sharedEventID: sharedEventID,
            eventName: "Late Dinner",
            checkpointNames: ["Meet at venue"]
        )
        try updatedStore.upsertCreatedSharedEvent(updated, in: context)

        let events = try context.fetch(FetchDescriptor<SharedEvent>())
        let checkpoints = try context.fetch(FetchDescriptor<SharedCheckpoint>())
        let participants = try context.fetch(FetchDescriptor<Participant>())
        #expect(events.count == 1)
        #expect(events[0].name == "Late Dinner")
        #expect(events[0].createdAt == firstDate)
        #expect(events[0].updatedAt == secondDate)
        #expect(events[0].checkpoints.map(\.name) == ["Meet at venue"])
        #expect(checkpoints.count == 1)
        #expect(participants.count == 1)
    }

    @Test("deleting shared event cascades mirror children")
    func deleteCascadesMirrorChildren() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let store = SharedEventLocalStore()
        let event = try store.upsertCreatedSharedEvent(.fixture(), in: context)

        context.delete(event)
        try context.save()

        #expect(try context.fetch(FetchDescriptor<SharedEvent>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<SharedCheckpoint>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<Participant>()).isEmpty)
    }

    @Test("replace snapshots removes stale local shared events")
    func replaceSnapshotsRemovesStaleEvents() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let store = SharedEventLocalStore()
        let retained = SharedEventCreationResult.fixture(eventName: "Retained")
        let stale = SharedEventCreationResult.fixture(eventName: "Stale")
        try store.upsertCreatedSharedEvent(retained, in: context)
        try store.upsertCreatedSharedEvent(stale, in: context)

        try store.replaceSharedEventSnapshots([retained.snapshot], in: context)

        let events = try context.fetch(FetchDescriptor<SharedEvent>())
        #expect(events.count == 1)
        #expect(events[0].id == retained.event.id)
    }

    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(
            for: SharedEvent.self, SharedCheckpoint.self, Participant.self,
            configurations: config
        )
    }
}

private extension SharedEventCreationResult {
    var snapshot: SharedEventSnapshot {
        SharedEventSnapshot(
            event: event,
            checkpoints: checkpoints,
            participants: [hostParticipant]
        )
    }
}

private extension SharedEventCreationResult {
    static func fixture(
        sharedEventID: UUID = UUID(),
        eventName: String = "Dinner",
        checkpointNames: [String] = ["Leave", "Get dressed"]
    ) -> SharedEventCreationResult {
        let arrivalTime = Date(timeIntervalSince1970: 1_900_100_000)
        let checkpoints = checkpointNames.enumerated().map { index, name in
            CreatedSharedCheckpoint(
                id: UUID(),
                sharedEventID: sharedEventID,
                name: name,
                startTime: arrivalTime.addingTimeInterval(Double(index - checkpointNames.count) * 900),
                position: checkpointNames.count - index - 1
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
