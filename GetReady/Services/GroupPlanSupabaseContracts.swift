import Foundation

enum SupabaseConfigurationError: Error, Equatable, LocalizedError {
    case invalidURL
    case missingPublishableKey

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            "Supabase URL is missing or invalid."
        case .missingPublishableKey:
            "Supabase publishable key is missing."
        }
    }
}

struct SupabaseConfiguration: Equatable, Sendable {
    let url: URL
    let publishableKey: String

    init(urlString: String, publishableKey: String) throws {
        let trimmedURL = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedKey = publishableKey.trimmingCharacters(in: .whitespacesAndNewlines)

        guard
            let url = URL(string: trimmedURL),
            let scheme = url.scheme,
            ["http", "https"].contains(scheme),
            url.host != nil
        else {
            throw SupabaseConfigurationError.invalidURL
        }

        guard !trimmedKey.isEmpty else {
            throw SupabaseConfigurationError.missingPublishableKey
        }

        self.url = url
        self.publishableKey = trimmedKey
    }
}

enum GroupPlanRole: String, Codable, Sendable {
    case host
    case invitee
}

enum GroupPlanSharingTier: String, Codable, Sendable {
    case status
    case eta
    case full
}

enum GroupPlanParticipantStatus: String, Codable, Sendable {
    case notStarted = "not_started"
    case onTrack = "on_track"
    case behind
    case arrived
}

enum APNsEnvironment: String, Codable, Sendable {
    case sandbox
    case production
}

struct SupabaseSession: Equatable, Sendable {
    let userID: String
    let isAnonymous: Bool
}

struct GroupInvitePreview: Equatable, Sendable {
    let sharedEventID: UUID
    let eventName: String
    let hostDisplayName: String
    let arrivalTime: Date
    let location: String?
}

struct AcceptedGroupInvite: Equatable, Sendable {
    let participantID: UUID
    let sharedEventID: UUID
    let eventName: String
    let arrivalTime: Date
    let location: String?
    let latitude: Double?
    let longitude: Double?
    let timelineRevision: Int
    let role: GroupPlanRole
    let sharingTier: GroupPlanSharingTier
    let status: GroupPlanParticipantStatus
}

struct SharedEventDraft: Equatable, Sendable {
    let name: String
    let arrivalTime: Date
    let location: String?
    let latitude: Double?
    let longitude: Double?
}

struct CreatedSharedEvent: Equatable, Sendable {
    let id: UUID
    let hostUserID: String
    let name: String
    let arrivalTime: Date
    let location: String?
    let latitude: Double?
    let longitude: Double?
    let timelineRevision: Int
}

struct SharedCheckpointDraft: Equatable, Sendable {
    let name: String
    let startTime: Date
    let position: Int
}

struct CreatedSharedCheckpoint: Equatable, Sendable {
    let id: UUID
    let sharedEventID: UUID
    let name: String
    let startTime: Date
    let position: Int
}

struct GroupPlanParticipant: Equatable, Sendable {
    let id: UUID
    let sharedEventID: UUID
    let userID: String
    let displayName: String
    let role: GroupPlanRole
    let sharingTier: GroupPlanSharingTier
    let status: GroupPlanParticipantStatus
    let etaArrivalTime: Date?
    let etaUpdatedAt: Date?
    let lastSeenTimelineRevision: Int?
    let lastSeenAt: Date?
    let joinedAt: Date
}

struct SharedEventSnapshot: Equatable, Sendable {
    let event: CreatedSharedEvent
    let checkpoints: [CreatedSharedCheckpoint]
    let participants: [GroupPlanParticipant]
}

struct ParticipantUpdate: Equatable, Sendable {
    let sharedEventID: UUID
    let status: GroupPlanParticipantStatus
    let etaArrivalTime: Date?
}

enum GroupPlanRealtimeEvent: Equatable, Sendable {
    case sharedEventChanged(UUID)
    case sharedCheckpointChanged(sharedEventID: UUID)
    case participantChanged(sharedEventID: UUID, participantID: UUID)
}

protocol SupabaseAuthClient: Sendable {
    func currentSession() async -> SupabaseSession?
    func signInWithApple(idToken: String, nonce: String) async throws -> SupabaseSession
    func signInWithGoogle() async throws -> SupabaseSession
    func signInAnonymously(displayName: String) async throws -> SupabaseSession
    func signOut() async throws
}

protocol SupabaseDatabaseClient: Sendable {
    func createSharedEvent(_ draft: SharedEventDraft) async throws -> CreatedSharedEvent
    func createSharedCheckpoints(
        sharedEventID: UUID,
        checkpoints: [SharedCheckpointDraft]
    ) async throws -> [CreatedSharedCheckpoint]
    func createHostParticipant(
        sharedEventID: UUID,
        displayName: String
    ) async throws -> GroupPlanParticipant
    func previewGroupInvite(inviteToken: String) async throws -> GroupInvitePreview
    func acceptGroupInvite(
        inviteToken: String,
        displayName: String,
        sharingTier: GroupPlanSharingTier
    ) async throws -> AcceptedGroupInvite
    func createGroupInvite(sharedEventID: UUID, inviteToken: String) async throws -> UUID
    func updateParticipantSharing(
        sharedEventID: UUID,
        sharingTier: GroupPlanSharingTier
    ) async throws -> GroupPlanParticipant
    func updateParticipantStatus(_ update: ParticipantUpdate) async throws -> GroupPlanParticipant
    func markParticipantArrived(sharedEventID: UUID) async throws -> GroupPlanParticipant
    func fetchSharedEventSnapshots() async throws -> [SharedEventSnapshot]
}

extension SupabaseDatabaseClient {
    func fetchSharedEventSnapshots() async throws -> [SharedEventSnapshot] {
        throw URLError(.unsupportedURL)
    }
}

protocol GroupPlanRealtimeSubscription: Sendable {
    func cancel() async
}

protocol SupabaseRealtimeClient: Sendable {
    func subscribeToSharedEvent(
        id sharedEventID: UUID,
        onChange: @Sendable @escaping (GroupPlanRealtimeEvent) async -> Void
    ) async throws -> any GroupPlanRealtimeSubscription
}

protocol PushNotificationClient: Sendable {
    func upsertDeviceToken(
        _ token: String,
        environment: APNsEnvironment,
        bundleID: String
    ) async throws
}
