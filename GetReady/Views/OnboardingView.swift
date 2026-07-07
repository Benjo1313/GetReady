import SwiftUI
import UserNotifications
import CoreLocation

// MARK: - Location permission helper (async wrapper around CLLocationManager delegate)

@MainActor
private final class LocationPermissionRequester: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLAuthorizationStatus, Never>?

    override init() {
        super.init()
        manager.delegate = self
    }

    func requestPermission() async -> CLAuthorizationStatus {
        guard manager.authorizationStatus == .notDetermined else {
            return manager.authorizationStatus
        }
        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            manager.requestWhenInUseAuthorization()
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            guard let continuation = self.continuation else { return }
            self.continuation = nil
            continuation.resume(returning: status)
        }
    }
}

// MARK: - Onboarding

@MainActor
@Observable
final class OnboardingAuthModel {
    var authState: GroupPlanAuthState
    var isRestoringSession = false
    var isSigningIn = false
    var errorMessage: String?

    init(
        authState: GroupPlanAuthState = .signedOut,
        errorMessage: String? = nil
    ) {
        self.authState = authState
        self.errorMessage = errorMessage
    }

    func restoreSession(authService: GroupPlanAuthService) async {
        isRestoringSession = true
        defer { isRestoringSession = false }

        authState = await authService.restoreSession()
    }

    @discardableResult
    func signInWithGoogle(authService: GroupPlanAuthService) async -> Bool {
        errorMessage = nil
        isSigningIn = true
        defer { isSigningIn = false }

        do {
            let session = try await authService.signInWithGoogle()
            authState = .signedIn(session)
            return true
        } catch {
            errorMessage = "Sign in with Google failed. You can try again or continue as guest."
            return false
        }
    }

    func continueAsLocalGuest() {
        authState = .signedOut
        errorMessage = nil
    }
}

struct OnboardingView: View {
    @Environment(\.groupPlanAuthService) private var groupPlanAuthService

    let onComplete: () -> Void

    @State private var currentPage = 0
    @State private var authModel = OnboardingAuthModel()
    @State private var notificationStatus: String?
    @State private var hasRequestedNotification = false
    @State private var locationStatus: String?
    @State private var hasRequestedLocation = false
    @State private var locationRequester = LocationPermissionRequester()

    var body: some View {
        TabView(selection: $currentPage) {
            welcomePage.tag(0)
            if AppFeatureFlags.groupPlansEnabled {
                accountPage.tag(accountPageIndex)
            }
            permissionsPage.tag(permissionsPageIndex)
            locationPage.tag(locationPageIndex)
            getStartedPage.tag(getStartedPageIndex)
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .indexViewStyle(.page(backgroundDisplayMode: .always))
    }

    private var accountPageIndex: Int { 1 }
    private var permissionsPageIndex: Int { AppFeatureFlags.groupPlansEnabled ? 2 : 1 }
    private var locationPageIndex: Int { AppFeatureFlags.groupPlansEnabled ? 3 : 2 }
    private var getStartedPageIndex: Int { AppFeatureFlags.groupPlansEnabled ? 4 : 3 }

    // MARK: - Welcome

    private var welcomePage: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "clock.arrow.2.circlepath")
                .font(.system(size: 72))
                .foregroundStyle(Color.accentColor)
            Text("Welcome to GetReady")
                .font(.largeTitle.weight(.bold))
            Text("Never be late again. Build a personalised schedule that works backward from your deadline.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Spacer()
            Button {
                withAnimation { currentPage = AppFeatureFlags.groupPlansEnabled ? accountPageIndex : permissionsPageIndex }
            } label: {
                Text("Next")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal, 32)
            .padding(.bottom, 48)
        }
    }

    // MARK: - Account

    private var accountPage: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "person.crop.circle.badge.checkmark")
                .font(.system(size: 72))
                .foregroundStyle(Color.accentColor)
            Text("Save Group Plans")
                .font(.largeTitle.weight(.bold))
                .multilineTextAlignment(.center)
            Text("Sign in with Google to save shared plans with Supabase, or continue as a guest for local-only schedules.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            accountStatusView

            Spacer()

            VStack(spacing: 12) {
                if case .signedIn(let session) = authModel.authState, !session.isAnonymous {
                    Button {
                        withAnimation { currentPage = permissionsPageIndex }
                    } label: {
                        Text("Continue")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Button {
                        Task {
                            let didSignIn = await authModel.signInWithGoogle(authService: groupPlanAuthService)
                            if didSignIn {
                                withAnimation { currentPage = permissionsPageIndex }
                            }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if authModel.isSigningIn {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Image(systemName: "globe")
                                Text("Sign in with Google")
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(authModel.isSigningIn || authModel.isRestoringSession)
                    .accessibilityIdentifier("onboarding.googleSignInButton")

                    Button {
                        authModel.continueAsLocalGuest()
                        withAnimation { currentPage = permissionsPageIndex }
                    } label: {
                        Text("Continue as Guest")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(authModel.isSigningIn || authModel.isRestoringSession)
                    .accessibilityIdentifier("onboarding.continueAsGuestButton")
                }
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 48)
        }
        .task {
            guard !authModel.isRestoringSession else { return }
            await authModel.restoreSession(authService: groupPlanAuthService)
        }
    }

    @ViewBuilder
    private var accountStatusView: some View {
        if authModel.isRestoringSession {
            ProgressView("Checking for existing session...")
                .font(.subheadline)
        } else if case .signedIn(let session) = authModel.authState, !session.isAnonymous {
            Label("Signed in with Google", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .font(.subheadline.weight(.medium))
        } else if let errorMessage = authModel.errorMessage {
            Text(errorMessage)
                .font(.footnote)
                .foregroundStyle(.red)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
    }

    // MARK: - Notifications

    private var permissionsPage: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "bell.badge")
                .font(.system(size: 72))
                .foregroundStyle(Color.accentColor)
            Text("Stay on Track")
                .font(.largeTitle.weight(.bold))
            Text("GetReady sends you a notification for each checkpoint so you never miss a step.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            if let status = notificationStatus {
                Label(status, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.subheadline.weight(.medium))
                    .transition(.opacity.combined(with: .scale))
            }

            Spacer()

            VStack(spacing: 12) {
                Button {
                    hasRequestedNotification = true
                    Task { await requestNotificationPermission() }
                } label: {
                    Text("Enable Notifications")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(hasRequestedNotification)

                Button {
                    withAnimation { currentPage = locationPageIndex }
                } label: {
                    Text("Skip for Now")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 48)
        }
    }

    // MARK: - Location

    private var locationPage: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "location.fill")
                .font(.system(size: 72))
                .foregroundStyle(Color.accentColor)
            Text("Know Your Travel Time")
                .font(.largeTitle.weight(.bold))
            Text("GetReady uses your location to calculate accurate travel time to your destination, so your schedule is always realistic.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            if let status = locationStatus {
                Label(status, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.subheadline.weight(.medium))
                    .transition(.opacity.combined(with: .scale))
            }

            Spacer()

            VStack(spacing: 12) {
                Button {
                    hasRequestedLocation = true
                    Task { await requestLocationPermission() }
                } label: {
                    Text("Enable Location")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(hasRequestedLocation)

                Button {
                    withAnimation { currentPage = getStartedPageIndex }
                } label: {
                    Text("Skip for Now")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 48)
        }
    }

    // MARK: - Get Started

    private var getStartedPage: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 72))
                .foregroundStyle(.green)
            Text("You're All Set")
                .font(.largeTitle.weight(.bold))
            Text("Create your first event and let GetReady handle the timing.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Spacer()
            Button {
                onComplete()
            } label: {
                Text("Get Started")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal, 32)
            .padding(.bottom, 48)
        }
    }

    // MARK: - Helpers

    @MainActor
    private func requestNotificationPermission() async {
        do {
            let granted = try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
            withAnimation {
                notificationStatus = granted ? "Notifications enabled" : "Notifications not enabled"
            }
            if granted {
                try? await Task.sleep(for: .seconds(1))
                withAnimation { currentPage = locationPageIndex }
            }
        } catch {
            withAnimation {
                notificationStatus = "Could not request permission"
            }
        }
    }

    @MainActor
    private func requestLocationPermission() async {
        let status = await locationRequester.requestPermission()
        let granted = status == .authorizedWhenInUse || status == .authorizedAlways
        withAnimation {
            locationStatus = granted ? "Location enabled" : "Location not enabled"
        }
        try? await Task.sleep(for: .seconds(1))
        withAnimation { currentPage = getStartedPageIndex }
    }
}
