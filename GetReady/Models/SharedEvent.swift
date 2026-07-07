import Foundation
import SwiftData

@Model
final class SharedEvent {
    var id: UUID
    var name: String
    var arrivalTime: Date
    var hostUserID: String
    var hostDisplayName: String
    var location: String?
    var latitude: Double?
    var longitude: Double?
    var timelineRevision: Int
    var createdAt: Date
    var updatedAt: Date
    @Relationship(deleteRule: .cascade, inverse: \SharedCheckpoint.sharedEvent)
    var checkpoints: [SharedCheckpoint]
    @Relationship(deleteRule: .cascade, inverse: \Participant.sharedEvent)
    var participants: [Participant]

    init(
        id: UUID,
        name: String,
        arrivalTime: Date,
        hostUserID: String,
        hostDisplayName: String,
        location: String? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil,
        timelineRevision: Int,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        checkpoints: [SharedCheckpoint] = [],
        participants: [Participant] = []
    ) {
        self.id = id
        self.name = name
        self.arrivalTime = arrivalTime
        self.hostUserID = hostUserID
        self.hostDisplayName = hostDisplayName
        self.location = location
        self.latitude = latitude
        self.longitude = longitude
        self.timelineRevision = timelineRevision
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.checkpoints = checkpoints
        self.participants = participants
    }
}

@Model
final class SharedCheckpoint {
    var id: UUID
    var sharedEventID: UUID
    var name: String
    var startTime: Date
    var position: Int
    var sharedEvent: SharedEvent?

    init(
        id: UUID,
        sharedEventID: UUID,
        name: String,
        startTime: Date,
        position: Int,
        sharedEvent: SharedEvent? = nil
    ) {
        self.id = id
        self.sharedEventID = sharedEventID
        self.name = name
        self.startTime = startTime
        self.position = position
        self.sharedEvent = sharedEvent
    }
}

@Model
final class Participant {
    var id: UUID
    var sharedEventID: UUID
    var userID: String
    var displayName: String
    var role: String
    var sharingTier: String
    var status: String
    var etaArrivalTime: Date?
    var etaUpdatedAt: Date?
    var lastSeenTimelineRevision: Int?
    var lastSeenAt: Date?
    var joinedAt: Date
    var sharedEvent: SharedEvent?

    init(
        id: UUID,
        sharedEventID: UUID,
        userID: String,
        displayName: String,
        role: GroupPlanRole,
        sharingTier: GroupPlanSharingTier,
        status: GroupPlanParticipantStatus,
        etaArrivalTime: Date? = nil,
        etaUpdatedAt: Date? = nil,
        lastSeenTimelineRevision: Int? = nil,
        lastSeenAt: Date? = nil,
        joinedAt: Date,
        sharedEvent: SharedEvent? = nil
    ) {
        self.id = id
        self.sharedEventID = sharedEventID
        self.userID = userID
        self.displayName = displayName
        self.role = role.rawValue
        self.sharingTier = sharingTier.rawValue
        self.status = status.rawValue
        self.etaArrivalTime = etaArrivalTime
        self.etaUpdatedAt = etaUpdatedAt
        self.lastSeenTimelineRevision = lastSeenTimelineRevision
        self.lastSeenAt = lastSeenAt
        self.joinedAt = joinedAt
        self.sharedEvent = sharedEvent
    }
}
