import Foundation
import Testing
@testable import GetReady

@Suite("Group plan auth service")
struct GroupPlanAuthServiceTests {
    @Test("restore session signs out when Supabase has no persisted session")
    func restoreSessionSignsOutWithoutPersistedSession() async {
        let mock = MockPhaseBAuthClient()
        let existingSession = SupabaseSession(userID: "existing-user", isAnonymous: false)
        let service = GroupPlanAuthService(
            authClient: mock,
            initialState: .signedIn(existingSession)
        )

        let state = await service.restoreSession()

        #expect(state == .signedOut)
        #expect(await service.state == .signedOut)
    }

    @Test("restore session adopts a persisted Supabase session")
    func restoreSessionAdoptsPersistedSession() async {
        let persistedSession = SupabaseSession(userID: "apple-user", isAnonymous: false)
        let mock = MockPhaseBAuthClient(currentSession: persistedSession)
        let service = GroupPlanAuthService(authClient: mock)

        let state = await service.restoreSession()

        #expect(state == .signedIn(persistedSession))
        #expect(await service.state == .signedIn(persistedSession))
    }

    @Test("Apple sign-in trims credential values and updates state")
    func appleSignInTrimsCredentialsAndUpdatesState() async throws {
        let appleSession = SupabaseSession(userID: "apple-user", isAnonymous: false)
        let mock = MockPhaseBAuthClient(appleSession: appleSession)
        let service = GroupPlanAuthService(authClient: mock)

        let session = try await service.signInWithApple(
            credential: AppleSignInCredential(
                idToken: " id-token ",
                nonce: "\nnonce\t"
            )
        )

        #expect(session == appleSession)
        #expect(await service.state == .signedIn(appleSession))
        #expect(await mock.lastAppleIDToken == "id-token")
        #expect(await mock.lastAppleNonce == "nonce")
    }

    @Test("Apple sign-in rejects blank credentials without changing state")
    func appleSignInRejectsBlankCredentialsWithoutChangingState() async {
        let existingSession = SupabaseSession(userID: "existing-user", isAnonymous: false)
        let mock = MockPhaseBAuthClient()
        let service = GroupPlanAuthService(
            authClient: mock,
            initialState: .signedIn(existingSession)
        )

        await #expect(throws: GroupPlanAuthError.blankAppleIdentityToken) {
            try await service.signInWithApple(
                credential: AppleSignInCredential(idToken: " ", nonce: "nonce")
            )
        }
        await #expect(throws: GroupPlanAuthError.blankAppleNonce) {
            try await service.signInWithApple(
                credential: AppleSignInCredential(idToken: "id-token", nonce: " ")
            )
        }

        #expect(await service.state == .signedIn(existingSession))
        #expect(await mock.appleSignInCallCount == 0)
    }

    @Test("guest sign-in trims display name and updates state")
    func guestSignInTrimsDisplayNameAndUpdatesState() async throws {
        let guestSession = SupabaseSession(userID: "guest-user", isAnonymous: true)
        let mock = MockPhaseBAuthClient(anonymousSession: guestSession)
        let service = GroupPlanAuthService(authClient: mock)

        let session = try await service.continueAsGuest(displayName: "  Alex  ")

        #expect(session == guestSession)
        #expect(await service.state == .signedIn(guestSession))
        #expect(await mock.lastAnonymousDisplayName == "Alex")
    }

    @Test("guest sign-in rejects blank display names without changing state")
    func guestSignInRejectsBlankDisplayNameWithoutChangingState() async {
        let existingSession = SupabaseSession(userID: "existing-user", isAnonymous: false)
        let mock = MockPhaseBAuthClient()
        let service = GroupPlanAuthService(
            authClient: mock,
            initialState: .signedIn(existingSession)
        )

        await #expect(throws: GroupPlanAuthError.blankGuestDisplayName) {
            try await service.continueAsGuest(displayName: " \n ")
        }

        #expect(await service.state == .signedIn(existingSession))
        #expect(await mock.anonymousSignInCallCount == 0)
    }

    @Test("sign out clears state after Supabase signs out")
    func signOutClearsStateAfterSupabaseSignsOut() async throws {
        let existingSession = SupabaseSession(userID: "existing-user", isAnonymous: false)
        let mock = MockPhaseBAuthClient(currentSession: existingSession)
        let service = GroupPlanAuthService(
            authClient: mock,
            initialState: .signedIn(existingSession)
        )

        try await service.signOut()

        #expect(await service.state == .signedOut)
        #expect(await mock.signOutCallCount == 1)
    }

    @Test("Google sign-in delegates to auth client and updates state")
    func googleSignInDelegatesToAuthClientAndUpdatesState() async throws {
        let googleSession = SupabaseSession(userID: "google-user", isAnonymous: false)
        let mock = MockPhaseBAuthClient(googleSession: googleSession)
        let service = GroupPlanAuthService(authClient: mock)

        let session = try await service.signInWithGoogle()

        #expect(session == googleSession)
        #expect(await service.state == .signedIn(googleSession))
        #expect(await mock.googleSignInCallCount == 1)
    }

    @Test("Google sign-in failure does not clear existing state")
    func googleSignInFailureDoesNotClearExistingState() async {
        let existingSession = SupabaseSession(userID: "existing-user", isAnonymous: false)
        let mock = MockPhaseBAuthClient(error: MockPhaseBAuthClientError.forcedFailure)
        let service = GroupPlanAuthService(
            authClient: mock,
            initialState: .signedIn(existingSession)
        )

        await #expect(throws: MockPhaseBAuthClientError.forcedFailure) {
            try await service.signInWithGoogle()
        }

        #expect(await service.state == .signedIn(existingSession))
    }

    @Test("auth client failures do not clear an existing state")
    func authClientFailuresDoNotClearExistingState() async {
        let existingSession = SupabaseSession(userID: "existing-user", isAnonymous: false)
        let mock = MockPhaseBAuthClient(error: MockPhaseBAuthClientError.forcedFailure)
        let service = GroupPlanAuthService(
            authClient: mock,
            initialState: .signedIn(existingSession)
        )

        await #expect(throws: MockPhaseBAuthClientError.forcedFailure) {
            try await service.continueAsGuest(displayName: "Alex")
        }
        await #expect(throws: MockPhaseBAuthClientError.forcedFailure) {
            try await service.signOut()
        }

        #expect(await service.state == .signedIn(existingSession))
    }
}

private actor MockPhaseBAuthClient: SupabaseAuthClient {
    private var session: SupabaseSession?
    private let appleSession: SupabaseSession
    private let googleSession: SupabaseSession
    private let anonymousSession: SupabaseSession
    private let error: Error?
    private(set) var lastAppleIDToken: String?
    private(set) var lastAppleNonce: String?
    private(set) var lastAnonymousDisplayName: String?
    private(set) var appleSignInCallCount = 0
    private(set) var googleSignInCallCount = 0
    private(set) var anonymousSignInCallCount = 0
    private(set) var signOutCallCount = 0

    init(
        currentSession: SupabaseSession? = nil,
        appleSession: SupabaseSession = SupabaseSession(userID: "apple-user", isAnonymous: false),
        googleSession: SupabaseSession = SupabaseSession(userID: "google-user", isAnonymous: false),
        anonymousSession: SupabaseSession = SupabaseSession(userID: "guest-user", isAnonymous: true),
        error: Error? = nil
    ) {
        self.session = currentSession
        self.appleSession = appleSession
        self.googleSession = googleSession
        self.anonymousSession = anonymousSession
        self.error = error
    }

    func currentSession() -> SupabaseSession? {
        session
    }

    func signInWithApple(idToken: String, nonce: String) throws -> SupabaseSession {
        appleSignInCallCount += 1
        lastAppleIDToken = idToken
        lastAppleNonce = nonce

        if let error {
            throw error
        }

        session = appleSession
        return appleSession
    }

    func signInWithGoogle() throws -> SupabaseSession {
        googleSignInCallCount += 1

        if let error {
            throw error
        }

        session = googleSession
        return googleSession
    }

    func signInAnonymously(displayName: String) throws -> SupabaseSession {
        anonymousSignInCallCount += 1
        lastAnonymousDisplayName = displayName

        if let error {
            throw error
        }

        session = anonymousSession
        return anonymousSession
    }

    func signOut() throws {
        signOutCallCount += 1

        if let error {
            throw error
        }

        session = nil
    }
}

private enum MockPhaseBAuthClientError: Error, Equatable {
    case forcedFailure
}

@Suite("Onboarding auth state")
@MainActor
struct OnboardingAuthStateTests {
    @Test("restore session adopts existing Google session")
    func restoreSessionAdoptsExistingGoogleSession() async {
        let session = SupabaseSession(userID: "google-user", isAnonymous: false)
        let mock = MockPhaseBAuthClient(currentSession: session)
        let service = GroupPlanAuthService(authClient: mock)
        let model = OnboardingAuthModel()

        await model.restoreSession(authService: service)

        #expect(model.authState == .signedIn(session))
        #expect(model.isRestoringSession == false)
    }

    @Test("Google sign-in updates onboarding state")
    func googleSignInUpdatesOnboardingState() async {
        let session = SupabaseSession(userID: "google-user", isAnonymous: false)
        let mock = MockPhaseBAuthClient(googleSession: session)
        let service = GroupPlanAuthService(authClient: mock)
        let model = OnboardingAuthModel()

        let didSignIn = await model.signInWithGoogle(authService: service)

        #expect(didSignIn)
        #expect(model.authState == .signedIn(session))
        #expect(model.isSigningIn == false)
        #expect(model.errorMessage == nil)
        #expect(await mock.googleSignInCallCount == 1)
    }

    @Test("Google sign-in failure preserves existing state and surfaces error")
    func googleSignInFailurePreservesExistingStateAndSurfacesError() async {
        let existingSession = SupabaseSession(userID: "existing-user", isAnonymous: false)
        let mock = MockPhaseBAuthClient(error: MockPhaseBAuthClientError.forcedFailure)
        let service = GroupPlanAuthService(
            authClient: mock,
            initialState: .signedIn(existingSession)
        )
        let model = OnboardingAuthModel(authState: .signedIn(existingSession))

        let didSignIn = await model.signInWithGoogle(authService: service)

        #expect(!didSignIn)
        #expect(model.authState == .signedIn(existingSession))
        #expect(model.isSigningIn == false)
        #expect(model.errorMessage == "Sign in with Google failed. You can try again or continue as guest.")
    }

    @Test("local guest choice does not create Supabase anonymous session")
    func localGuestChoiceDoesNotCreateSupabaseAnonymousSession() async {
        let mock = MockPhaseBAuthClient()
        let service = GroupPlanAuthService(authClient: mock)
        let model = OnboardingAuthModel(
            authState: .signedIn(SupabaseSession(userID: "stale-user", isAnonymous: false)),
            errorMessage: "Previous error"
        )

        model.continueAsLocalGuest()

        #expect(model.authState == .signedOut)
        #expect(model.errorMessage == nil)
        #expect(await service.state == .signedOut)
        #expect(await mock.anonymousSignInCallCount == 0)
    }
}
