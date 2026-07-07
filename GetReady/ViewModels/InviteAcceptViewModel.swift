import Foundation
import Observation

@Observable
@MainActor
final class InviteAcceptViewModel {
    let inviteToken: String
    var displayName = ""
    var sharingTier: GroupPlanSharingTier = .status
    var preview: GroupInvitePreview?
    var acceptedInvite: AcceptedGroupInvite?
    var isLoadingPreview = false
    var isAccepting = false
    var errorMessage: String?

    @ObservationIgnored private let acceptanceService: any GroupInviteAccepting

    init(
        inviteToken: String,
        acceptanceService: any GroupInviteAccepting = UnavailableGroupInviteAcceptanceService()
    ) {
        self.inviteToken = inviteToken
        self.acceptanceService = acceptanceService
    }

    var canAccept: Bool {
        preview != nil
            && !isLoadingPreview
            && !isAccepting
            && !displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func loadPreview() async {
        guard preview == nil, !isLoadingPreview else { return }

        isLoadingPreview = true
        errorMessage = nil
        defer { isLoadingPreview = false }

        do {
            preview = try await acceptanceService.previewGroupInvite(inviteToken: inviteToken)
        } catch let error as GroupInviteAcceptanceError {
            errorMessage = error.errorDescription
        } catch {
            errorMessage = "Couldn't load this invite. Check the link and try again."
        }
    }

    @discardableResult
    func accept() async -> AcceptedGroupInvite? {
        guard !isAccepting else { return nil }

        isAccepting = true
        errorMessage = nil
        defer { isAccepting = false }

        do {
            let accepted = try await acceptanceService.acceptGroupInvite(
                inviteToken: inviteToken,
                displayName: displayName,
                sharingTier: sharingTier
            )
            acceptedInvite = accepted
            return accepted
        } catch let error as GroupInviteAcceptanceError {
            errorMessage = error.errorDescription
        } catch {
            errorMessage = "Couldn't join this shared event. Check your connection and try again."
        }

        return nil
    }
}
