import Foundation
import SwiftData

struct SharedEventLocalStore {
    private let now: () -> Date

    init(now: @escaping () -> Date = Date.init) {
        self.now = now
    }

    @discardableResult
    @MainActor
    func upsertCreatedSharedEvent(
        _ result: SharedEventCreationResult,
        in modelContext: ModelContext
    ) throws -> SharedEvent {
        try upsertSharedEventSnapshot(result.snapshot, in: modelContext)
    }

    @discardableResult
    @MainActor
    func replaceSharedEventSnapshots(
        _ snapshots: [SharedEventSnapshot],
        in modelContext: ModelContext
    ) throws -> [SharedEvent] {
        var events: [SharedEvent] = []
        events.reserveCapacity(snapshots.count)

        for snapshot in snapshots {
            events.append(try upsertSharedEventSnapshot(snapshot, in: modelContext, saves: false))
        }

        let visibleIDs = Set(snapshots.map(\.event.id))
        for localEvent in try modelContext.fetch(FetchDescriptor<SharedEvent>()) where !visibleIDs.contains(localEvent.id) {
            modelContext.delete(localEvent)
        }

        try modelContext.save()
        return events.sorted { $0.arrivalTime < $1.arrivalTime }
    }

    @discardableResult
    @MainActor
    private func upsertSharedEventSnapshot(
        _ snapshot: SharedEventSnapshot,
        in modelContext: ModelContext,
        saves: Bool = true
    ) throws -> SharedEvent {
        let result = snapshot
        let sharedEventID = result.event.id
        let timestamp = now()
        let existingEvent = try fetchSharedEvent(id: sharedEventID, in: modelContext)
        let event = existingEvent ?? SharedEvent(
            id: result.event.id,
            name: result.event.name,
            arrivalTime: result.event.arrivalTime,
            hostUserID: result.event.hostUserID,
            hostDisplayName: result.hostDisplayName,
            location: result.event.location,
            latitude: result.event.latitude,
            longitude: result.event.longitude,
            timelineRevision: result.event.timelineRevision,
            createdAt: timestamp,
            updatedAt: timestamp
        )

        event.name = result.event.name
        event.arrivalTime = result.event.arrivalTime
        event.hostUserID = result.event.hostUserID
        event.hostDisplayName = result.hostDisplayName
        event.location = result.event.location
        event.latitude = result.event.latitude
        event.longitude = result.event.longitude
        event.timelineRevision = result.event.timelineRevision
        event.updatedAt = timestamp

        replaceCheckpoints(
            result.checkpoints,
            for: event,
            in: modelContext
        )
        replaceParticipants(result.participants, for: event, in: modelContext)

        if existingEvent == nil {
            modelContext.insert(event)
        }

        if saves {
            try modelContext.save()
        }
        return event
    }

    @MainActor
    private func fetchSharedEvent(id: UUID, in modelContext: ModelContext) throws -> SharedEvent? {
        var descriptor = FetchDescriptor<SharedEvent>(
            predicate: #Predicate { $0.id == id }
        )
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }

    @MainActor
    private func replaceCheckpoints(
        _ checkpoints: [CreatedSharedCheckpoint],
        for event: SharedEvent,
        in modelContext: ModelContext
    ) {
        event.checkpoints.forEach { modelContext.delete($0) }
        event.checkpoints = checkpoints
            .sorted { $0.position < $1.position }
            .map {
                SharedCheckpoint(
                    id: $0.id,
                    sharedEventID: $0.sharedEventID,
                    name: $0.name,
                    startTime: $0.startTime,
                    position: $0.position,
                    sharedEvent: event
                )
            }
    }

    @MainActor
    private func replaceParticipants(
        _ participants: [GroupPlanParticipant],
        for event: SharedEvent,
        in modelContext: ModelContext
    ) {
        event.participants.forEach { modelContext.delete($0) }
        event.participants = participants.map {
            Participant(
                id: $0.id,
                sharedEventID: $0.sharedEventID,
                userID: $0.userID,
                displayName: $0.displayName,
                role: $0.role,
                sharingTier: $0.sharingTier,
                status: $0.status,
                etaArrivalTime: $0.etaArrivalTime,
                etaUpdatedAt: $0.etaUpdatedAt,
                lastSeenTimelineRevision: $0.lastSeenTimelineRevision,
                lastSeenAt: $0.lastSeenAt,
                joinedAt: $0.joinedAt,
                sharedEvent: event
            )
        }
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

private extension SharedEventSnapshot {
    var hostDisplayName: String {
        participants.first { $0.role == .host }?.displayName
            ?? participants.first?.displayName
            ?? "Host"
    }
}
