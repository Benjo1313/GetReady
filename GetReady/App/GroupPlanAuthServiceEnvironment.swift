import SwiftUI

extension EnvironmentValues {
    @Entry var groupPlanAuthService: GroupPlanAuthService = GroupPlanAuthService(
        authClient: UnavailableGroupPlanAuthClient()
    )
}

struct UnavailableGroupPlanAuthClient: SupabaseAuthClient {
    func currentSession() async -> SupabaseSession? {
        nil
    }

    func signInWithApple(idToken: String, nonce: String) async throws -> SupabaseSession {
        throw UnavailableGroupPlanAuthClientError.missingLiveClient
    }

    func signInWithGoogle() async throws -> SupabaseSession {
        throw UnavailableGroupPlanAuthClientError.missingLiveClient
    }

    func signInAnonymously(displayName: String) async throws -> SupabaseSession {
        throw UnavailableGroupPlanAuthClientError.missingLiveClient
    }

    func signOut() async throws {
        throw UnavailableGroupPlanAuthClientError.missingLiveClient
    }
}

private enum UnavailableGroupPlanAuthClientError: Error {
    case missingLiveClient
}
