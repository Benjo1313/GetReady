import Foundation
import SwiftData

protocol ParticipantStatusSyncing: Sendable {
    @MainActor
    func syncParticipantState(for sharedEventID: UUID, in modelContext: ModelContext) async throws

    @MainActor
    func syncLocalParticipantStates(in modelContext: ModelContext) async throws
}

struct ParticipantStatusSyncService: ParticipantStatusSyncing {
    private let authService: GroupPlanAuthService
    private let databaseClient: any SupabaseDatabaseClient
    private let now: @Sendable () -> Date

    init(
        authService: GroupPlanAuthService,
        databaseClient: any SupabaseDatabaseClient,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.authService = authService
        self.databaseClient = databaseClient
        self.now = now
    }

    @MainActor
    func syncParticipantState(for sharedEventID: UUID, in modelContext: ModelContext) async throws {
        let state = await authService.restoreSession()
        guard case .signedIn(let session) = state else { return }

        guard
            let prepEvent = try fetchEvent(sharedEventID: sharedEventID, in: modelContext),
            let participant = try fetchParticipant(
                sharedEventID: sharedEventID,
                userID: session.userID,
                in: modelContext
            ),
            participant.role == GroupPlanRole.invitee.rawValue
        else {
            return
        }

        let desiredState = deriveState(for: prepEvent, participant: participant, now: now())
        try await apply(
            desiredState,
            to: participant,
            sharedEventID: sharedEventID,
            in: modelContext
        )
    }

    @MainActor
    func syncLocalParticipantStates(in modelContext: ModelContext) async throws {
        let sharedEventIDs = Set(
            try modelContext.fetch(FetchDescriptor<Event>())
                .compactMap(\.sharedEventID)
        )

        for sharedEventID in sharedEventIDs {
            try await syncParticipantState(for: sharedEventID, in: modelContext)
        }
    }

    @MainActor
    private func apply(
        _ desiredState: DerivedParticipantState,
        to participant: Participant,
        sharedEventID: UUID,
        in modelContext: ModelContext
    ) async throws {
        if desiredState.status == .arrived {
            guard participant.status != GroupPlanParticipantStatus.arrived.rawValue || participant.etaArrivalTime != nil else {
                return
            }

            let updated = try await databaseClient.markParticipantArrived(sharedEventID: sharedEventID)
            updateLocalParticipant(participant, from: updated)
            try modelContext.save()
            return
        }

        guard needsRemoteUpdate(current: participant, desired: desiredState) else {
            return
        }

        let updated = try await databaseClient.updateParticipantStatus(
            ParticipantUpdate(
                sharedEventID: sharedEventID,
                status: desiredState.status,
                etaArrivalTime: desiredState.etaArrivalTime
            )
        )
        updateLocalParticipant(participant, from: updated)
        try modelContext.save()
    }

    @MainActor
    private func fetchEvent(sharedEventID: UUID, in modelContext: ModelContext) throws -> Event? {
        var descriptor = FetchDescriptor<Event>(
            predicate: #Predicate<Event> { event in
                event.sharedEventID == sharedEventID
            }
        )
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }

    @MainActor
    private func fetchParticipant(
        sharedEventID: UUID,
        userID: String,
        in modelContext: ModelContext
    ) throws -> Participant? {
        var descriptor = FetchDescriptor<Participant>(
            predicate: #Predicate<Participant> { participant in
                participant.sharedEventID == sharedEventID && participant.userID == userID
            }
        )
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }

    private func deriveState(
        for event: Event,
        participant: Participant,
        now: Date
    ) -> DerivedParticipantState {
        let checkpoints = event.checkpoints.sorted { $0.startTime < $1.startTime }

        guard !checkpoints.isEmpty else {
            return DerivedParticipantState(
                status: now >= event.arrivalTime ? .arrived : .onTrack,
                etaArrivalTime: normalizedETA(
                    GroupPlanSharingTier(rawValue: participant.sharingTier) == .eta && now < event.arrivalTime
                        ? event.arrivalTime
                        : nil
                )
            )
        }

        if checkpoints.allSatisfy(\.isCompleted) {
            return DerivedParticipantState(status: .arrived, etaArrivalTime: nil)
        }

        guard let firstIncomplete = checkpoints.first(where: { !$0.isCompleted }) else {
            return DerivedParticipantState(status: .arrived, etaArrivalTime: nil)
        }

        let scheduledEnd = firstIncomplete.startTime.addingTimeInterval(TimeInterval(firstIncomplete.durationMinutes * 60))
        let status: GroupPlanParticipantStatus = now > scheduledEnd ? .behind : .onTrack
        let sharingTier = GroupPlanSharingTier(rawValue: participant.sharingTier)

        return DerivedParticipantState(
            status: status,
            etaArrivalTime: sharingTier == .eta ? estimatedArrivalTime(for: checkpoints, at: now) : nil
        )
    }

    private func estimatedArrivalTime(for checkpoints: [Checkpoint], at now: Date) -> Date? {
        let remaining = checkpoints.filter { !$0.isCompleted }
        guard !remaining.isEmpty else { return nil }

        var cursor = now
        var isFirstIncomplete = true

        for checkpoint in remaining {
            let duration = TimeInterval(checkpoint.durationMinutes * 60)
            let scheduledEnd = checkpoint.startTime.addingTimeInterval(duration)

            if isFirstIncomplete {
                cursor = now <= scheduledEnd ? scheduledEnd : now.addingTimeInterval(duration)
                isFirstIncomplete = false
            } else {
                cursor = max(cursor, checkpoint.startTime).addingTimeInterval(duration)
            }
        }

        return normalizedETA(cursor)
    }

    private func normalizedETA(_ date: Date?) -> Date? {
        guard let date else { return nil }
        let minute = floor(date.timeIntervalSince1970 / 60)
        return Date(timeIntervalSince1970: minute * 60)
    }

    private func needsRemoteUpdate(
        current: Participant,
        desired: DerivedParticipantState
    ) -> Bool {
        current.status != desired.status.rawValue ||
        normalizedETA(current.etaArrivalTime) != normalizedETA(desired.etaArrivalTime)
    }

    private func updateLocalParticipant(
        _ participant: Participant,
        from updated: GroupPlanParticipant
    ) {
        participant.displayName = updated.displayName
        participant.role = updated.role.rawValue
        participant.sharingTier = updated.sharingTier.rawValue
        participant.status = updated.status.rawValue
        participant.etaArrivalTime = updated.etaArrivalTime
        participant.etaUpdatedAt = updated.etaUpdatedAt
        participant.lastSeenTimelineRevision = updated.lastSeenTimelineRevision
        participant.lastSeenAt = updated.lastSeenAt
        participant.joinedAt = updated.joinedAt
    }
}

private struct DerivedParticipantState: Equatable {
    let status: GroupPlanParticipantStatus
    let etaArrivalTime: Date?
}
