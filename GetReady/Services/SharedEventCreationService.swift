import Foundation

enum SharedEventCreationError: Error, Equatable, LocalizedError {
    case hostSignInRequired
    case permanentHostSignInRequired
    case blankEventName
    case blankHostDisplayName
    case missingCheckpoints
    case blankCheckpointName
    case checkpointStartAfterArrival
    case checkpointsOutOfOrder
    case blankInviteToken

    var errorDescription: String? {
        switch self {
        case .hostSignInRequired:
            "Sign in is required to create a shared event."
        case .permanentHostSignInRequired:
            "Sign in with Apple is required to host a shared event."
        case .blankEventName:
            "Event name is required."
        case .blankHostDisplayName:
            "Host display name is required."
        case .missingCheckpoints:
            "At least one checkpoint is required."
        case .blankCheckpointName:
            "Checkpoint names cannot be blank."
        case .checkpointStartAfterArrival:
            "Checkpoints must start before the arrival time."
        case .checkpointsOutOfOrder:
            "Checkpoints must be ordered by start time."
        case .blankInviteToken:
            "Invite token generation failed."
        }
    }
}

struct SharedEventCheckpointInput: Equatable, Sendable {
    let name: String
    let startTime: Date

    init(name: String, startTime: Date) {
        self.name = name
        self.startTime = startTime
    }
}

struct SharedEventCreationRequest: Equatable, Sendable {
    let name: String
    let hostDisplayName: String
    let arrivalTime: Date
    let location: String?
    let latitude: Double?
    let longitude: Double?
    let checkpoints: [SharedEventCheckpointInput]

    init(
        name: String,
        hostDisplayName: String,
        arrivalTime: Date,
        location: String? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil,
        checkpoints: [SharedEventCheckpointInput]
    ) {
        self.name = name
        self.hostDisplayName = hostDisplayName
        self.arrivalTime = arrivalTime
        self.location = location
        self.latitude = latitude
        self.longitude = longitude
        self.checkpoints = checkpoints
    }
}

struct SharedEventCreationResult: Equatable, Sendable {
    let event: CreatedSharedEvent
    let checkpoints: [CreatedSharedCheckpoint]
    let hostParticipant: GroupPlanParticipant
    let inviteID: UUID
    let inviteToken: String
}

protocol SharedEventCreating: Sendable {
    func createSharedEvent(_ request: SharedEventCreationRequest) async throws -> SharedEventCreationResult
}

protocol GroupPlanInviteTokenGenerator: Sendable {
    func makeInviteToken() throws -> String
}

struct UUIDGroupPlanInviteTokenGenerator: GroupPlanInviteTokenGenerator {
    func makeInviteToken() -> String {
        let first = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        let second = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        return first + second
    }
}

actor SharedEventCreationService {
    private let authClient: any SupabaseAuthClient
    private let databaseClient: any SupabaseDatabaseClient
    private let inviteTokenGenerator: any GroupPlanInviteTokenGenerator

    init(
        authClient: any SupabaseAuthClient,
        databaseClient: any SupabaseDatabaseClient,
        inviteTokenGenerator: any GroupPlanInviteTokenGenerator = UUIDGroupPlanInviteTokenGenerator()
    ) {
        self.authClient = authClient
        self.databaseClient = databaseClient
        self.inviteTokenGenerator = inviteTokenGenerator
    }

    func createSharedEvent(_ request: SharedEventCreationRequest) async throws -> SharedEventCreationResult {
        guard let session = await authClient.currentSession() else {
            throw SharedEventCreationError.hostSignInRequired
        }

        guard !session.isAnonymous else {
            throw SharedEventCreationError.permanentHostSignInRequired
        }

        let normalized = try normalize(request)
        let event = try await databaseClient.createSharedEvent(normalized.eventDraft)
        let checkpoints = try await databaseClient.createSharedCheckpoints(
            sharedEventID: event.id,
            checkpoints: normalized.checkpointDrafts
        )
        let hostParticipant = try await databaseClient.createHostParticipant(
            sharedEventID: event.id,
            displayName: normalized.hostDisplayName
        )
        let inviteToken = try inviteTokenGenerator.makeInviteToken()
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !inviteToken.isEmpty else {
            throw SharedEventCreationError.blankInviteToken
        }

        let inviteID = try await databaseClient.createGroupInvite(
            sharedEventID: event.id,
            inviteToken: inviteToken
        )

        return SharedEventCreationResult(
            event: event,
            checkpoints: checkpoints,
            hostParticipant: hostParticipant,
            inviteID: inviteID,
            inviteToken: inviteToken
        )
    }
}

extension SharedEventCreationService: SharedEventCreating {}

private extension SharedEventCreationService {
    struct NormalizedRequest {
        let eventDraft: SharedEventDraft
        let checkpointDrafts: [SharedCheckpointDraft]
        let hostDisplayName: String
    }

    func normalize(_ request: SharedEventCreationRequest) throws -> NormalizedRequest {
        let name = request.name.trimmedForSharedEventCreation
        let hostDisplayName = request.hostDisplayName.trimmedForSharedEventCreation
        let location = request.location?.trimmedForSharedEventCreation.nilIfEmpty

        guard !name.isEmpty else {
            throw SharedEventCreationError.blankEventName
        }

        guard !hostDisplayName.isEmpty else {
            throw SharedEventCreationError.blankHostDisplayName
        }

        guard !request.checkpoints.isEmpty else {
            throw SharedEventCreationError.missingCheckpoints
        }

        var previousStartTime: Date?
        var checkpointDrafts: [SharedCheckpointDraft] = []
        checkpointDrafts.reserveCapacity(request.checkpoints.count)

        for (position, checkpoint) in request.checkpoints.enumerated() {
            let checkpointName = checkpoint.name.trimmedForSharedEventCreation

            guard !checkpointName.isEmpty else {
                throw SharedEventCreationError.blankCheckpointName
            }

            guard checkpoint.startTime <= request.arrivalTime else {
                throw SharedEventCreationError.checkpointStartAfterArrival
            }

            if let previousStartTime, checkpoint.startTime < previousStartTime {
                throw SharedEventCreationError.checkpointsOutOfOrder
            }

            checkpointDrafts.append(
                SharedCheckpointDraft(
                    name: checkpointName,
                    startTime: checkpoint.startTime,
                    position: position
                )
            )
            previousStartTime = checkpoint.startTime
        }

        return NormalizedRequest(
            eventDraft: SharedEventDraft(
                name: name,
                arrivalTime: request.arrivalTime,
                location: location,
                latitude: request.latitude,
                longitude: request.longitude
            ),
            checkpointDrafts: checkpointDrafts,
            hostDisplayName: hostDisplayName
        )
    }
}

private extension String {
    var trimmedForSharedEventCreation: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
