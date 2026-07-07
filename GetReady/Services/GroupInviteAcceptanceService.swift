import Foundation

enum GroupInviteAcceptanceError: Error, Equatable, LocalizedError {
    case blankInviteToken
    case blankDisplayName
    case unsupportedSharingTier

    var errorDescription: String? {
        switch self {
        case .blankInviteToken:
            "This invite link is missing its invite token."
        case .blankDisplayName:
            "Enter a name so the host knows who joined."
        case .unsupportedSharingTier:
            "Choose status only or status with ETA for this invite."
        }
    }
}

protocol GroupInviteAccepting: Sendable {
    func previewGroupInvite(inviteToken: String) async throws -> GroupInvitePreview
    func acceptGroupInvite(
        inviteToken: String,
        displayName: String,
        sharingTier: GroupPlanSharingTier
    ) async throws -> AcceptedGroupInvite
}

struct GroupInviteAcceptanceService: GroupInviteAccepting {
    private let authService: GroupPlanAuthService
    private let databaseClient: any SupabaseDatabaseClient

    init(
        authService: GroupPlanAuthService,
        databaseClient: any SupabaseDatabaseClient
    ) {
        self.authService = authService
        self.databaseClient = databaseClient
    }

    func previewGroupInvite(inviteToken: String) async throws -> GroupInvitePreview {
        let token = try normalizeInviteToken(inviteToken)
        return try await databaseClient.previewGroupInvite(inviteToken: token)
    }

    func acceptGroupInvite(
        inviteToken: String,
        displayName: String,
        sharingTier: GroupPlanSharingTier
    ) async throws -> AcceptedGroupInvite {
        let token = try normalizeInviteToken(inviteToken)
        let normalizedDisplayName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedDisplayName.isEmpty else {
            throw GroupInviteAcceptanceError.blankDisplayName
        }
        guard sharingTier == .status || sharingTier == .eta else {
            throw GroupInviteAcceptanceError.unsupportedSharingTier
        }

        let state = await authService.restoreSession()
        if state == .signedOut {
            try await authService.continueAsGuest(displayName: normalizedDisplayName)
        }

        return try await databaseClient.acceptGroupInvite(
            inviteToken: token,
            displayName: normalizedDisplayName,
            sharingTier: sharingTier
        )
    }

    private func normalizeInviteToken(_ inviteToken: String) throws -> String {
        let token = inviteToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else {
            throw GroupInviteAcceptanceError.blankInviteToken
        }
        return token
    }
}
