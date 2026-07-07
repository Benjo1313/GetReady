import Foundation
import Supabase

enum SupabaseGroupPlanClientError: Error, Equatable, LocalizedError {
    case emptyInvitePreview
    case emptyInviteAcceptance

    var errorDescription: String? {
        switch self {
        case .emptyInvitePreview:
            "Invite preview returned no event."
        case .emptyInviteAcceptance:
            "Invite acceptance returned no participant."
        }
    }
}

struct SupabaseClientFactory {
    static func makeClient(configuration: SupabaseConfiguration) -> SupabaseClient {
        SupabaseClient(
            supabaseURL: configuration.url,
            supabaseKey: configuration.publishableKey
        )
    }
}

final class LiveSupabaseAuthClient: SupabaseAuthClient {
    private let client: SupabaseClient

    init(client: SupabaseClient) {
        self.client = client
    }

    func currentSession() async -> SupabaseSession? {
        client.auth.currentSession.map(SupabaseSession.init(session:))
    }

    func signInWithApple(idToken: String, nonce: String) async throws -> SupabaseSession {
        let session = try await client.auth.signInWithIdToken(
            credentials: OpenIDConnectCredentials(
                provider: .apple,
                idToken: idToken,
                nonce: nonce
            )
        )
        return SupabaseSession(session: session)
    }

    func signInWithGoogle() async throws -> SupabaseSession {
        let session = try await client.auth.signInWithOAuth(
            provider: .google,
            redirectTo: URL(string: "com.benkaul.GetReady://auth-callback")
        )
        return SupabaseSession(session: session)
    }

    func signInAnonymously(displayName: String) async throws -> SupabaseSession {
        let session = try await client.auth.signInAnonymously(
            data: ["display_name": .string(displayName)]
        )
        return SupabaseSession(session: session)
    }

    func signOut() async throws {
        try await client.auth.signOut()
    }
}

final class LiveSupabaseDatabaseClient: SupabaseDatabaseClient {
    private let client: SupabaseClient

    init(client: SupabaseClient) {
        self.client = client
    }

    func createSharedEvent(_ draft: SharedEventDraft) async throws -> CreatedSharedEvent {
        let session = try await client.auth.session
        let row = SharedEventInsertRow(
            hostUserID: session.user.id,
            name: draft.name,
            arrivalTime: draft.arrivalTime,
            location: draft.location,
            latitude: draft.latitude,
            longitude: draft.longitude
        )

        let created: SharedEventRow = try await client
            .from("shared_events")
            .insert(row)
            .select()
            .single()
            .execute()
            .value

        return created.domain
    }

    func createSharedCheckpoints(
        sharedEventID: UUID,
        checkpoints: [SharedCheckpointDraft]
    ) async throws -> [CreatedSharedCheckpoint] {
        let rows = checkpoints.map {
            SharedCheckpointInsertRow(
                sharedEventID: sharedEventID,
                name: $0.name,
                startTime: $0.startTime,
                position: $0.position
            )
        }

        let created: [SharedCheckpointRow] = try await client
            .from("shared_checkpoints")
            .insert(rows)
            .select()
            .execute()
            .value

        return created
            .map(\.domain)
            .sorted { $0.position < $1.position }
    }

    func createHostParticipant(
        sharedEventID: UUID,
        displayName: String
    ) async throws -> GroupPlanParticipant {
        let session = try await client.auth.session
        let row = HostParticipantInsertRow(
            sharedEventID: sharedEventID,
            userID: session.user.id,
            displayName: displayName
        )

        let created: ParticipantRow = try await client
            .from("participants")
            .insert(row)
            .select()
            .single()
            .execute()
            .value

        return created.domain
    }

    func previewGroupInvite(inviteToken: String) async throws -> GroupInvitePreview {
        let rows: [InvitePreviewRow] = try await client
            .rpc("preview_group_invite", params: InviteTokenParams(inviteToken: inviteToken))
            .execute()
            .value

        guard let row = rows.first else {
            throw SupabaseGroupPlanClientError.emptyInvitePreview
        }

        return row.domain
    }

    func acceptGroupInvite(
        inviteToken: String,
        displayName: String,
        sharingTier: GroupPlanSharingTier
    ) async throws -> AcceptedGroupInvite {
        let rows: [AcceptedInviteRow] = try await client
            .rpc(
                "accept_group_invite",
                params: AcceptInviteParams(
                    inviteToken: inviteToken,
                    displayName: displayName,
                    sharingTier: sharingTier.rawValue
                )
            )
            .execute()
            .value

        guard let row = rows.first else {
            throw SupabaseGroupPlanClientError.emptyInviteAcceptance
        }

        return row.domain
    }

    func createGroupInvite(sharedEventID: UUID, inviteToken: String) async throws -> UUID {
        try await client
            .rpc(
                "create_group_invite",
                params: CreateInviteParams(
                    sharedEventID: sharedEventID,
                    inviteToken: inviteToken
                )
            )
            .execute()
            .value
    }

    func updateParticipantSharing(
        sharedEventID: UUID,
        sharingTier: GroupPlanSharingTier
    ) async throws -> GroupPlanParticipant {
        let row: ParticipantRow = try await client
            .rpc(
                "update_participant_sharing",
                params: UpdateSharingParams(
                    sharedEventID: sharedEventID,
                    sharingTier: sharingTier.rawValue
                )
            )
            .execute()
            .value
        return row.domain
    }

    func updateParticipantStatus(_ update: ParticipantUpdate) async throws -> GroupPlanParticipant {
        let row: ParticipantRow = try await client
            .rpc(
                "update_participant_status",
                params: UpdateStatusParams(
                    sharedEventID: update.sharedEventID,
                    status: update.status.rawValue,
                    etaArrivalTime: update.etaArrivalTime
                )
            )
            .execute()
            .value
        return row.domain
    }

    func markParticipantArrived(sharedEventID: UUID) async throws -> GroupPlanParticipant {
        let row: ParticipantRow = try await client
            .rpc(
                "mark_participant_arrived",
                params: SharedEventIDParams(sharedEventID: sharedEventID)
            )
            .execute()
            .value
        return row.domain
    }

    func fetchSharedEventSnapshots() async throws -> [SharedEventSnapshot] {
        let eventRows: [SharedEventRow] = try await client
            .from("shared_events")
            .select()
            .execute()
            .value

        var snapshots: [SharedEventSnapshot] = []
        snapshots.reserveCapacity(eventRows.count)

        for eventRow in eventRows {
            let checkpointRows: [SharedCheckpointRow] = try await client
                .from("shared_checkpoints")
                .select()
                .eq("shared_event_id", value: eventRow.id)
                .execute()
                .value
            let participantRows: [ParticipantRow] = try await client
                .from("participants")
                .select()
                .eq("shared_event_id", value: eventRow.id)
                .execute()
                .value

            snapshots.append(
                SharedEventSnapshot(
                    event: eventRow.domain,
                    checkpoints: checkpointRows
                        .map(\.domain)
                        .sorted { $0.position < $1.position },
                    participants: participantRows.map(\.domain)
                )
            )
        }

        return snapshots.sorted { $0.event.arrivalTime < $1.event.arrivalTime }
    }
}

final class LiveSupabaseRealtimeClient: SupabaseRealtimeClient {
    private let client: SupabaseClient

    init(client: SupabaseClient) {
        self.client = client
    }

    func subscribeToSharedEvent(
        id sharedEventID: UUID,
        onChange: @Sendable @escaping (GroupPlanRealtimeEvent) async -> Void
    ) async throws -> any GroupPlanRealtimeSubscription {
        let channel = client.channel("shared-event-\(sharedEventID.uuidString)")
        let sharedEventChanges = channel.postgresChange(
            AnyAction.self,
            schema: "public",
            table: "shared_events",
            filter: .eq("id", value: sharedEventID)
        )
        let checkpointChanges = channel.postgresChange(
            AnyAction.self,
            schema: "public",
            table: "shared_checkpoints",
            filter: .eq("shared_event_id", value: sharedEventID)
        )
        let participantChanges = channel.postgresChange(
            AnyAction.self,
            schema: "public",
            table: "participants",
            filter: .eq("shared_event_id", value: sharedEventID)
        )

        try await channel.subscribeWithError()

        let tasks = [
            Task {
                for await _ in sharedEventChanges {
                    await onChange(.sharedEventChanged(sharedEventID))
                }
            },
            Task {
                for await _ in checkpointChanges {
                    await onChange(.sharedCheckpointChanged(sharedEventID: sharedEventID))
                }
            },
            Task {
                for await action in participantChanges {
                    guard let participantID = action.participantID else { continue }
                    await onChange(
                        .participantChanged(
                            sharedEventID: sharedEventID,
                            participantID: participantID
                        )
                    )
                }
            },
        ]

        return LiveGroupPlanRealtimeSubscription(
            client: client,
            channel: channel,
            tasks: tasks
        )
    }
}

final class LiveSupabasePushNotificationClient: PushNotificationClient {
    private let client: SupabaseClient

    init(client: SupabaseClient) {
        self.client = client
    }

    func upsertDeviceToken(
        _ token: String,
        environment: APNsEnvironment,
        bundleID: String
    ) async throws {
        let session = try await client.auth.session
        let row = PushTokenUpsertRow(
            userID: session.user.id,
            token: token,
            platform: "ios",
            environment: environment.rawValue,
            bundleID: bundleID
        )

        try await client
            .from("push_tokens")
            .upsert(row, onConflict: "user_id,token")
            .execute()
    }
}

private final class LiveGroupPlanRealtimeSubscription: GroupPlanRealtimeSubscription {
    private let client: SupabaseClient
    private let channel: RealtimeChannelV2
    private let tasks: [Task<Void, Never>]

    init(client: SupabaseClient, channel: RealtimeChannelV2, tasks: [Task<Void, Never>]) {
        self.client = client
        self.channel = channel
        self.tasks = tasks
    }

    func cancel() async {
        tasks.forEach { $0.cancel() }
        await client.removeChannel(channel)
    }
}

private extension SupabaseSession {
    init(session: Session) {
        self.init(
            userID: session.user.id.uuidString,
            isAnonymous: session.user.isAnonymous
        )
    }
}

private extension AnyAction {
    var participantID: UUID? {
        switch self {
        case .insert(let action):
            action.record.uuidValue(for: "id")
        case .update(let action):
            action.record.uuidValue(for: "id")
        case .delete(let action):
            action.oldRecord.uuidValue(for: "id")
        }
    }
}

private extension [String: AnyJSON] {
    func uuidValue(for key: String) -> UUID? {
        guard case .string(let value) = self[key] else { return nil }
        return UUID(uuidString: value)
    }
}

private struct InviteTokenParams: Encodable {
    let inviteToken: String

    enum CodingKeys: String, CodingKey {
        case inviteToken = "invite_token"
    }
}

private struct AcceptInviteParams: Encodable {
    let inviteToken: String
    let displayName: String
    let sharingTier: String

    enum CodingKeys: String, CodingKey {
        case inviteToken = "invite_token"
        case displayName = "display_name"
        case sharingTier = "sharing_tier"
    }
}

private struct CreateInviteParams: Encodable {
    let sharedEventID: UUID
    let inviteToken: String

    enum CodingKeys: String, CodingKey {
        case sharedEventID = "p_shared_event_id"
        case inviteToken = "p_invite_token"
    }
}

private struct UpdateSharingParams: Encodable {
    let sharedEventID: UUID
    let sharingTier: String

    enum CodingKeys: String, CodingKey {
        case sharedEventID = "p_shared_event_id"
        case sharingTier = "p_sharing_tier"
    }
}

private struct UpdateStatusParams: Encodable {
    let sharedEventID: UUID
    let status: String
    let etaArrivalTime: Date?

    enum CodingKeys: String, CodingKey {
        case sharedEventID = "p_shared_event_id"
        case status = "p_status"
        case etaArrivalTime = "p_eta_arrival_time"
    }
}

private struct SharedEventIDParams: Encodable {
    let sharedEventID: UUID

    enum CodingKeys: String, CodingKey {
        case sharedEventID = "p_shared_event_id"
    }
}

private struct SharedEventInsertRow: Encodable {
    let hostUserID: UUID
    let name: String
    let arrivalTime: Date
    let location: String?
    let latitude: Double?
    let longitude: Double?

    enum CodingKeys: String, CodingKey {
        case hostUserID = "host_user_id"
        case name
        case arrivalTime = "arrival_time"
        case location
        case latitude
        case longitude
    }
}

private struct SharedCheckpointInsertRow: Encodable {
    let sharedEventID: UUID
    let name: String
    let startTime: Date
    let position: Int

    enum CodingKeys: String, CodingKey {
        case sharedEventID = "shared_event_id"
        case name
        case startTime = "start_time"
        case position
    }
}

private struct HostParticipantInsertRow: Encodable {
    let sharedEventID: UUID
    let userID: UUID
    let displayName: String
    let role = GroupPlanRole.host.rawValue
    let sharingTier = GroupPlanSharingTier.full.rawValue
    let status = GroupPlanParticipantStatus.notStarted.rawValue

    enum CodingKeys: String, CodingKey {
        case sharedEventID = "shared_event_id"
        case userID = "user_id"
        case displayName = "display_name"
        case role
        case sharingTier = "sharing_tier"
        case status
    }
}

private struct PushTokenUpsertRow: Encodable {
    let userID: UUID
    let token: String
    let platform: String
    let environment: String
    let bundleID: String

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case token
        case platform
        case environment
        case bundleID = "bundle_id"
    }
}

private struct SharedEventRow: Decodable {
    let id: UUID
    let hostUserID: UUID
    let name: String
    let arrivalTime: Date
    let location: String?
    let latitude: Double?
    let longitude: Double?
    let timelineRevision: Int

    var domain: CreatedSharedEvent {
        CreatedSharedEvent(
            id: id,
            hostUserID: hostUserID.uuidString,
            name: name,
            arrivalTime: arrivalTime,
            location: location,
            latitude: latitude,
            longitude: longitude,
            timelineRevision: timelineRevision
        )
    }

    enum CodingKeys: String, CodingKey {
        case id
        case hostUserID = "host_user_id"
        case name
        case arrivalTime = "arrival_time"
        case location
        case latitude
        case longitude
        case timelineRevision = "timeline_revision"
    }
}

private struct SharedCheckpointRow: Decodable {
    let id: UUID
    let sharedEventID: UUID
    let name: String
    let startTime: Date
    let position: Int

    var domain: CreatedSharedCheckpoint {
        CreatedSharedCheckpoint(
            id: id,
            sharedEventID: sharedEventID,
            name: name,
            startTime: startTime,
            position: position
        )
    }

    enum CodingKeys: String, CodingKey {
        case id
        case sharedEventID = "shared_event_id"
        case name
        case startTime = "start_time"
        case position
    }
}

private struct InvitePreviewRow: Decodable {
    let sharedEventID: UUID
    let eventName: String
    let hostDisplayName: String
    let arrivalTime: Date
    let location: String?

    var domain: GroupInvitePreview {
        GroupInvitePreview(
            sharedEventID: sharedEventID,
            eventName: eventName,
            hostDisplayName: hostDisplayName,
            arrivalTime: arrivalTime,
            location: location
        )
    }

    enum CodingKeys: String, CodingKey {
        case sharedEventID = "shared_event_id"
        case eventName = "event_name"
        case hostDisplayName = "host_display_name"
        case arrivalTime = "arrival_time"
        case location
    }
}

private struct AcceptedInviteRow: Decodable {
    let participantID: UUID
    let sharedEventID: UUID
    let eventName: String
    let arrivalTime: Date
    let location: String?
    let latitude: Double?
    let longitude: Double?
    let timelineRevision: Int
    let participantRole: GroupPlanRole
    let participantSharingTier: GroupPlanSharingTier
    let participantStatus: GroupPlanParticipantStatus

    var domain: AcceptedGroupInvite {
        AcceptedGroupInvite(
            participantID: participantID,
            sharedEventID: sharedEventID,
            eventName: eventName,
            arrivalTime: arrivalTime,
            location: location,
            latitude: latitude,
            longitude: longitude,
            timelineRevision: timelineRevision,
            role: participantRole,
            sharingTier: participantSharingTier,
            status: participantStatus
        )
    }

    enum CodingKeys: String, CodingKey {
        case participantID = "participant_id"
        case sharedEventID = "shared_event_id"
        case eventName = "event_name"
        case arrivalTime = "arrival_time"
        case location
        case latitude
        case longitude
        case timelineRevision = "timeline_revision"
        case participantRole = "participant_role"
        case participantSharingTier = "participant_sharing_tier"
        case participantStatus = "participant_status"
    }
}

private struct ParticipantRow: Decodable {
    let id: UUID
    let sharedEventID: UUID
    let userID: UUID
    let displayName: String
    let role: GroupPlanRole
    let sharingTier: GroupPlanSharingTier
    let status: GroupPlanParticipantStatus
    let etaArrivalTime: Date?
    let etaUpdatedAt: Date?
    let lastSeenTimelineRevision: Int?
    let lastSeenAt: Date?
    let joinedAt: Date

    var domain: GroupPlanParticipant {
        GroupPlanParticipant(
            id: id,
            sharedEventID: sharedEventID,
            userID: userID.uuidString,
            displayName: displayName,
            role: role,
            sharingTier: sharingTier,
            status: status,
            etaArrivalTime: etaArrivalTime,
            etaUpdatedAt: etaUpdatedAt,
            lastSeenTimelineRevision: lastSeenTimelineRevision,
            lastSeenAt: lastSeenAt,
            joinedAt: joinedAt
        )
    }

    enum CodingKeys: String, CodingKey {
        case id
        case sharedEventID = "shared_event_id"
        case userID = "user_id"
        case displayName = "display_name"
        case role
        case sharingTier = "sharing_tier"
        case status
        case etaArrivalTime = "eta_arrival_time"
        case etaUpdatedAt = "eta_updated_at"
        case lastSeenTimelineRevision = "last_seen_timeline_revision"
        case lastSeenAt = "last_seen_at"
        case joinedAt = "joined_at"
    }
}
