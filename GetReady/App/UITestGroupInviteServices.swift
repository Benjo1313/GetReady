import Foundation
import SwiftData

struct UITestGroupInviteAcceptanceService: GroupInviteAccepting {
    private let sharedEventID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!

    func previewGroupInvite(inviteToken: String) async throws -> GroupInvitePreview {
        GroupInvitePreview(
            sharedEventID: sharedEventID,
            eventName: "Invite Dinner",
            hostDisplayName: "Ben",
            arrivalTime: Date(timeIntervalSinceNow: 2 * 60 * 60),
            location: "North Star Cafe"
        )
    }

    func acceptGroupInvite(
        inviteToken: String,
        displayName: String,
        sharingTier: GroupPlanSharingTier
    ) async throws -> AcceptedGroupInvite {
        AcceptedGroupInvite(
            participantID: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!,
            sharedEventID: sharedEventID,
            eventName: "Invite Dinner",
            arrivalTime: Date(timeIntervalSinceNow: 2 * 60 * 60),
            location: "North Star Cafe",
            latitude: nil,
            longitude: nil,
            timelineRevision: 1,
            role: .invitee,
            sharingTier: sharingTier,
            status: .notStarted
        )
    }
}

struct UITestInviteAcceptedSharedEventSyncService: SharedEventSyncing {
    private let sharedEventID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!

    @MainActor
    func syncVisibleSharedEvents(in modelContext: ModelContext) async throws {
        let arrivalTime = Date(timeIntervalSinceNow: 2 * 60 * 60)
        let snapshot = SharedEventSnapshot(
            event: CreatedSharedEvent(
                id: sharedEventID,
                hostUserID: "ui-test-host",
                name: "Invite Dinner",
                arrivalTime: arrivalTime,
                location: "North Star Cafe",
                latitude: nil,
                longitude: nil,
                timelineRevision: 1
            ),
            checkpoints: [
                CreatedSharedCheckpoint(
                    id: UUID(uuidString: "44444444-4444-4444-4444-444444444444")!,
                    sharedEventID: sharedEventID,
                    name: "Leave",
                    startTime: arrivalTime.addingTimeInterval(-15 * 60),
                    position: 0
                )
            ],
            participants: [
                GroupPlanParticipant(
                    id: UUID(uuidString: "55555555-5555-5555-5555-555555555555")!,
                    sharedEventID: sharedEventID,
                    userID: "ui-test-host",
                    displayName: "Ben",
                    role: .host,
                    sharingTier: .full,
                    status: .notStarted,
                    etaArrivalTime: nil,
                    etaUpdatedAt: nil,
                    lastSeenTimelineRevision: nil,
                    lastSeenAt: nil,
                    joinedAt: arrivalTime.addingTimeInterval(-60 * 60)
                ),
                GroupPlanParticipant(
                    id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!,
                    sharedEventID: sharedEventID,
                    userID: "ui-test-invitee",
                    displayName: "Alex",
                    role: .invitee,
                    sharingTier: .status,
                    status: .notStarted,
                    etaArrivalTime: nil,
                    etaUpdatedAt: nil,
                    lastSeenTimelineRevision: 1,
                    lastSeenAt: nil,
                    joinedAt: arrivalTime.addingTimeInterval(-5 * 60)
                ),
            ]
        )

        try SharedEventLocalStore().replaceSharedEventSnapshots([snapshot], in: modelContext)
    }
}
