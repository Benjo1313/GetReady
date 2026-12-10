import CoreLocation
import SwiftUI
import UserNotifications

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

@MainActor
@Observable
final class OnboardingAuthModel {
    var authState: GroupPlanAuthState
    var isRestoringSession = false
    var isSigningIn = false
    var errorMessage: String?

    init(authState: GroupPlanAuthState = .signedOut, errorMessage: String? = nil) {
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let onComplete: () -> Void

    @State private var currentPage = 0
    @State private var authModel = OnboardingAuthModel()
    @State private var notificationStatus: String?
    @State private var isRequestingNotifications = false
    @State private var locationStatus: String?
    @State private var isRequestingLocation = false
    @State private var locationRequester = LocationPermissionRequester()

    var body: some View {
        ZStack {
            GetReadyScreenBackground()

            TabView(selection: $currentPage) {
                welcomePage.tag(0)
                if AppFeatureFlags.groupPlansEnabled {
                    accountPage.tag(accountPageIndex)
                }
                notificationsPage.tag(notificationsPageIndex)
                locationPage.tag(locationPageIndex)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
        }
        .foregroundStyle(GetReadyTheme.textPrimary)
        .tint(GetReadyTheme.berry)
    }

    private var accountPageIndex: Int { 1 }
    private var notificationsPageIndex: Int { AppFeatureFlags.groupPlansEnabled ? 2 : 1 }
    private var locationPageIndex: Int { AppFeatureFlags.groupPlansEnabled ? 3 : 2 }
    private var pageCount: Int { AppFeatureFlags.groupPlansEnabled ? 4 : 3 }

    private var welcomePage: some View {
        OnboardingPageLayout(
            title: "GetReady",
            headline: "Be ready, right on time.",
            message: "A personalised schedule that works backward from your arrival.",
            currentPage: 0,
            pageCount: pageCount,
            illustration: { SunriseClockIllustration() },
            primaryTitle: "Let's go",
            primaryAction: { advance(to: AppFeatureFlags.groupPlansEnabled ? accountPageIndex : notificationsPageIndex) }
        )
    }

    private var accountPage: some View {
        OnboardingPageLayout(
            headline: "Keep plans together",
            message: "Sign in to save shared plans, or continue locally for personal schedules.",
            currentPage: accountPageIndex,
            pageCount: pageCount,
            illustration: {
                PermissionIllustration(systemName: "person.crop.circle.badge.checkmark", color: GetReadyTheme.cobalt)
            },
            status: { accountStatusView },
            primaryTitle: accountPrimaryTitle,
            isPrimaryLoading: authModel.isSigningIn || authModel.isRestoringSession,
            primaryAction: { Task { await handleAccountPrimaryAction() } },
            secondaryTitle: "Continue as guest",
            secondaryAction: {
                authModel.continueAsLocalGuest()
                advance(to: notificationsPageIndex)
            }
        )
        .task {
            guard !authModel.isRestoringSession else { return }
            await authModel.restoreSession(authService: groupPlanAuthService)
        }
    }

    private var notificationsPage: some View {
        OnboardingPageLayout(
            headline: "Stay on track",
            message: "Get a gentle nudge when each task begins and ends.",
            currentPage: notificationsPageIndex,
            pageCount: pageCount,
            illustration: {
                PermissionIllustration(systemName: "bell.fill", color: GetReadyTheme.coral)
            },
            status: {
                if let notificationStatus {
                    OnboardingStatusView(message: notificationStatus)
                }
            },
            primaryTitle: "Enable notifications",
            isPrimaryLoading: isRequestingNotifications,
            primaryAction: { Task { await requestNotificationPermission() } },
            secondaryTitle: "Not now",
            secondaryAction: { advance(to: locationPageIndex) }
        )
    }

    private var locationPage: some View {
        OnboardingPageLayout(
            headline: "Plan real travel time",
            message: "Use your location to calculate when you need to leave.",
            currentPage: locationPageIndex,
            pageCount: pageCount,
            illustration: { LocationRouteIllustration() },
            status: {
                if let locationStatus {
                    OnboardingStatusView(message: locationStatus)
                }
            },
            primaryTitle: "Enable location",
            isPrimaryLoading: isRequestingLocation,
            primaryAction: { Task { await requestLocationPermission() } },
            secondaryTitle: "Not now",
            secondaryAction: onComplete
        )
    }

    @ViewBuilder
    private var accountStatusView: some View {
        if authModel.isRestoringSession {
            ProgressView("Checking for an existing session…")
                .font(.subheadline)
        } else if case .signedIn(let session) = authModel.authState, !session.isAnonymous {
            OnboardingStatusView(message: "Signed in with Google")
        } else if let errorMessage = authModel.errorMessage {
            Text(errorMessage)
                .font(.footnote)
                .foregroundStyle(GetReadyTheme.destructive)
                .multilineTextAlignment(.center)
        }
    }

    private var accountPrimaryTitle: String {
        if case .signedIn(let session) = authModel.authState, !session.isAnonymous {
            return "Continue"
        }
        return "Sign in with Google"
    }

    private func handleAccountPrimaryAction() async {
        if case .signedIn(let session) = authModel.authState, !session.isAnonymous {
            advance(to: notificationsPageIndex)
            return
        }

        if await authModel.signInWithGoogle(authService: groupPlanAuthService) {
            advance(to: notificationsPageIndex)
        }
    }

    private func advance(to page: Int) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.32)) {
            currentPage = page
        }
    }

    @MainActor
    private func requestNotificationPermission() async {
        isRequestingNotifications = true
        defer { isRequestingNotifications = false }

        do {
            let granted = try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
            notificationStatus = granted ? "Notifications enabled" : "Notifications not enabled"
        } catch {
            notificationStatus = "Could not request permission"
        }

        try? await Task.sleep(for: .milliseconds(550))
        advance(to: locationPageIndex)
    }

    @MainActor
    private func requestLocationPermission() async {
        isRequestingLocation = true
        defer { isRequestingLocation = false }

        let status = await locationRequester.requestPermission()
        let granted = status == .authorizedWhenInUse || status == .authorizedAlways
        locationStatus = granted ? "Location enabled" : "Location not enabled"
        try? await Task.sleep(for: .milliseconds(550))
        onComplete()
    }
}

private struct OnboardingPageLayout<Illustration: View, Status: View>: View {
    var title: String?
    let headline: String
    let message: String
    let currentPage: Int
    let pageCount: Int
    let illustration: () -> Illustration
    var status: () -> Status
    let primaryTitle: String
    var isPrimaryLoading: Bool
    let primaryAction: () -> Void
    var secondaryTitle: String?
    var secondaryAction: (() -> Void)?

    init(
        title: String? = nil,
        headline: String,
        message: String,
        currentPage: Int,
        pageCount: Int,
        @ViewBuilder illustration: @escaping () -> Illustration,
        @ViewBuilder status: @escaping () -> Status,
        primaryTitle: String,
        isPrimaryLoading: Bool = false,
        primaryAction: @escaping () -> Void,
        secondaryTitle: String? = nil,
        secondaryAction: (() -> Void)? = nil
    ) {
        self.title = title
        self.headline = headline
        self.message = message
        self.currentPage = currentPage
        self.pageCount = pageCount
        self.illustration = illustration
        self.status = status
        self.primaryTitle = primaryTitle
        self.isPrimaryLoading = isPrimaryLoading
        self.primaryAction = primaryAction
        self.secondaryTitle = secondaryTitle
        self.secondaryAction = secondaryAction
    }

    init(
        title: String? = nil,
        headline: String,
        message: String,
        currentPage: Int,
        pageCount: Int,
        @ViewBuilder illustration: @escaping () -> Illustration,
        primaryTitle: String,
        isPrimaryLoading: Bool = false,
        primaryAction: @escaping () -> Void,
        secondaryTitle: String? = nil,
        secondaryAction: (() -> Void)? = nil
    ) where Status == EmptyView {
        self.init(
            title: title,
            headline: headline,
            message: message,
            currentPage: currentPage,
            pageCount: pageCount,
            illustration: illustration,
            status: { EmptyView() },
            primaryTitle: primaryTitle,
            isPrimaryLoading: isPrimaryLoading,
            primaryAction: primaryAction,
            secondaryTitle: secondaryTitle,
            secondaryAction: secondaryAction
        )
    }

    var body: some View {
        VStack(spacing: GetReadyTheme.Spacing.lg) {
            Spacer(minLength: GetReadyTheme.Spacing.xxl)

            VStack(spacing: GetReadyTheme.Spacing.sm) {
                if let title {
                    Text(title)
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                }
                Text(headline)
                    .font(title == nil ? .title.bold() : .title3)
                    .multilineTextAlignment(.center)
                Text(message)
                    .font(.body)
                    .foregroundStyle(GetReadyTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
            }
            .padding(.horizontal, GetReadyTheme.Spacing.xxl)

            illustration()
                .frame(maxWidth: 320, maxHeight: 320)

            status()
                .frame(minHeight: 24)

            Spacer(minLength: GetReadyTheme.Spacing.md)

            HStack(spacing: GetReadyTheme.Spacing.md) {
                ForEach(0..<pageCount, id: \.self) { index in
                    Circle()
                        .fill(index == currentPage ? GetReadyTheme.berry : GetReadyTheme.border)
                        .frame(width: 10, height: 10)
                }
            }
            .accessibilityHidden(true)

            VStack(spacing: GetReadyTheme.Spacing.sm) {
                Button(action: primaryAction) {
                    if isPrimaryLoading {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Text(primaryTitle)
                    }
                }
                .buttonStyle(GetReadyPrimaryButtonStyle())
                .disabled(isPrimaryLoading)
                .accessibilityIdentifier(accountIdentifier(for: primaryTitle))

                if let secondaryTitle, let secondaryAction {
                    Button(secondaryTitle, action: secondaryAction)
                        .font(.headline)
                        .foregroundStyle(GetReadyTheme.berry)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier(secondaryIdentifier(for: secondaryTitle))
                }
            }
            .padding(.horizontal, GetReadyTheme.Spacing.xl)
            .padding(.bottom, GetReadyTheme.Spacing.xl)
        }
    }

    private func accountIdentifier(for title: String) -> String {
        title == "Sign in with Google" ? "onboarding.googleSignInButton" : ""
    }

    private func secondaryIdentifier(for title: String) -> String {
        title == "Continue as guest" ? "onboarding.continueAsGuestButton" : ""
    }
}

private struct OnboardingStatusView: View {
    let message: String

    var body: some View {
        Label(message, systemImage: "checkmark.circle.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(GetReadyTheme.mintDeep)
            .padding(.horizontal, GetReadyTheme.Spacing.md)
            .padding(.vertical, GetReadyTheme.Spacing.sm)
            .background(GetReadyTheme.mint.opacity(0.14), in: Capsule())
    }
}

private struct PermissionIllustration: View {
    let systemName: String
    let color: Color

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .stroke(color.opacity(0.12 + Double(index) * 0.08), lineWidth: 2)
                    .padding(CGFloat(index) * 24)
            }
            Circle()
                .fill(
                    RadialGradient(
                        colors: [color.opacity(0.75), color.opacity(0.18)],
                        center: .center,
                        startRadius: 10,
                        endRadius: 130
                    )
                )
                .padding(42)
            Image(systemName: systemName)
                .font(.system(size: 72, weight: .semibold))
                .foregroundStyle(.white)
        }
        .aspectRatio(1, contentMode: .fit)
        .padding(GetReadyTheme.Spacing.lg)
        .accessibilityHidden(true)
    }
}

private struct SunriseClockIllustration: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(GetReadyTheme.sunriseGradient)
            Image(systemName: "sunrise.fill")
                .font(.system(size: 112, weight: .light))
                .foregroundStyle(.white.opacity(0.92))
            Circle()
                .trim(from: 0.08, to: 0.78)
                .stroke(
                    AngularGradient(
                        colors: [GetReadyTheme.coral, GetReadyTheme.apricot, GetReadyTheme.mint],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 12, lineCap: .round, dash: [4, 8])
                )
                .rotationEffect(.degrees(-90))
                .padding(10)
        }
        .aspectRatio(1, contentMode: .fit)
        .padding(GetReadyTheme.Spacing.lg)
        .accessibilityHidden(true)
    }
}

private struct LocationRouteIllustration: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: GetReadyTheme.Radius.large, style: .continuous)
                .fill(GetReadyTheme.surface)
            Image(systemName: "map.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(GetReadyTheme.apricot.opacity(0.4))
                .padding(GetReadyTheme.Spacing.xl)
            Path { path in
                path.move(to: CGPoint(x: 70, y: 230))
                path.addCurve(
                    to: CGPoint(x: 235, y: 72),
                    control1: CGPoint(x: 165, y: 220),
                    control2: CGPoint(x: 120, y: 95)
                )
            }
            .stroke(GetReadyTheme.mintDeep, style: StrokeStyle(lineWidth: 8, lineCap: .round))
            Image(systemName: "location.fill")
                .font(.system(size: 56))
                .foregroundStyle(GetReadyTheme.cobalt)
                .offset(x: 72, y: -88)
        }
        .aspectRatio(1, contentMode: .fit)
        .padding(GetReadyTheme.Spacing.lg)
        .accessibilityHidden(true)
    }
}
