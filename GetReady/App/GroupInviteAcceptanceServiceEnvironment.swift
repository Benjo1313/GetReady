import SwiftUI

extension EnvironmentValues {
    @Entry var groupInviteAcceptanceService: any GroupInviteAccepting = UnavailableGroupInviteAcceptanceService()
}

struct UnavailableGroupInviteAcceptanceService: GroupInviteAccepting {
    func previewGroupInvite(inviteToken: String) async throws -> GroupInvitePreview {
        throw URLError(.unsupportedURL)
    }

    func acceptGroupInvite(
        inviteToken: String,
        displayName: String,
        sharingTier: GroupPlanSharingTier
    ) async throws -> AcceptedGroupInvite {
        throw URLError(.unsupportedURL)
    }
}
