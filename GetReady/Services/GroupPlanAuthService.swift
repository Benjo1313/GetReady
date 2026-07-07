import Foundation

enum GroupPlanAuthState: Equatable, Sendable {
    case signedOut
    case signedIn(SupabaseSession)
}

enum GroupPlanAuthError: Error, Equatable, LocalizedError {
    case blankAppleIdentityToken
    case blankAppleNonce
    case blankGuestDisplayName

    var errorDescription: String? {
        switch self {
        case .blankAppleIdentityToken:
            "Apple identity token is missing."
        case .blankAppleNonce:
            "Apple sign-in nonce is missing."
        case .blankGuestDisplayName:
            "Display name is required to continue as a guest."
        }
    }
}

struct AppleSignInCredential: Equatable, Sendable {
    let idToken: String
    let nonce: String

    init(idToken: String, nonce: String) {
        self.idToken = idToken
        self.nonce = nonce
    }
}

protocol AppleSignInCredentialProvider: Sendable {
    func requestCredential() async throws -> AppleSignInCredential
}

actor GroupPlanAuthService {
    private let authClient: any SupabaseAuthClient
    private(set) var state: GroupPlanAuthState

    init(
        authClient: any SupabaseAuthClient,
        initialState: GroupPlanAuthState = .signedOut
    ) {
        self.authClient = authClient
        self.state = initialState
    }

    @discardableResult
    func restoreSession() async -> GroupPlanAuthState {
        guard let session = await authClient.currentSession() else {
            state = .signedOut
            return state
        }

        state = .signedIn(session)
        return state
    }

    @discardableResult
    func signInWithApple(credential: AppleSignInCredential) async throws -> SupabaseSession {
        let idToken = credential.idToken.trimmedForGroupPlanAuth
        let nonce = credential.nonce.trimmedForGroupPlanAuth

        guard !idToken.isEmpty else {
            throw GroupPlanAuthError.blankAppleIdentityToken
        }

        guard !nonce.isEmpty else {
            throw GroupPlanAuthError.blankAppleNonce
        }

        let session = try await authClient.signInWithApple(idToken: idToken, nonce: nonce)
        state = .signedIn(session)
        return session
    }

    @discardableResult
    func signInWithGoogle() async throws -> SupabaseSession {
        let session = try await authClient.signInWithGoogle()
        state = .signedIn(session)
        return session
    }

    @discardableResult
    func continueAsGuest(displayName: String) async throws -> SupabaseSession {
        let normalizedDisplayName = displayName.trimmedForGroupPlanAuth

        guard !normalizedDisplayName.isEmpty else {
            throw GroupPlanAuthError.blankGuestDisplayName
        }

        let session = try await authClient.signInAnonymously(displayName: normalizedDisplayName)
        state = .signedIn(session)
        return session
    }

    func signOut() async throws {
        try await authClient.signOut()
        state = .signedOut
    }
}

private extension String {
    var trimmedForGroupPlanAuth: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
