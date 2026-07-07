import Foundation

struct UITestPreseededAuthClient: SupabaseAuthClient {
    let session: SupabaseSession

    func currentSession() async -> SupabaseSession? { session }
    func signInWithApple(idToken: String, nonce: String) async throws -> SupabaseSession { session }
    func signInWithGoogle() async throws -> SupabaseSession { session }
    func signInAnonymously(displayName: String) async throws -> SupabaseSession { session }
    func signOut() async throws {}
}

struct UITestSharedEventCreator: SharedEventCreating {
    func createSharedEvent(_ request: SharedEventCreationRequest) async throws -> SharedEventCreationResult {
        let sharedEventID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        let checkpoints = request.checkpoints.enumerated().map { index, checkpoint in
            CreatedSharedCheckpoint(
                id: UUID(),
                sharedEventID: sharedEventID,
                name: checkpoint.name,
                startTime: checkpoint.startTime,
                position: index
            )
        }

        return SharedEventCreationResult(
            event: CreatedSharedEvent(
                id: sharedEventID,
                hostUserID: "ui-test-host",
                name: request.name,
                arrivalTime: request.arrivalTime,
                location: request.location,
                latitude: request.latitude,
                longitude: request.longitude,
                timelineRevision: 1
            ),
            checkpoints: checkpoints,
            hostParticipant: GroupPlanParticipant(
                id: UUID(),
                sharedEventID: sharedEventID,
                userID: "ui-test-host",
                displayName: request.hostDisplayName,
                role: .host,
                sharingTier: .full,
                status: .notStarted,
                etaArrivalTime: nil,
                etaUpdatedAt: nil,
                lastSeenTimelineRevision: nil,
                lastSeenAt: nil,
                joinedAt: Date()
            ),
            inviteID: UUID(),
            inviteToken: "ui-test-invite-token"
        )
    }
}
