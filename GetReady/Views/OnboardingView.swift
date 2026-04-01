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

struct OnboardingView: View {
    let onComplete: () -> Void

    @State private var currentPage = 0
    @State private var notificationStatus: String?
    @State private var hasRequestedNotification = false
    @State private var locationStatus: String?
    @State private var hasRequestedLocation = false
    @State private var locationRequester = LocationPermissionRequester()

    var body: some View {
        TabView(selection: $currentPage) {
            welcomePage.tag(0)
            permissionsPage.tag(1)
            locationPage.tag(2)
            getStartedPage.tag(3)
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .indexViewStyle(.page(backgroundDisplayMode: .always))
    }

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
                withAnimation { currentPage = 1 }
            } label: {
                Text("Next")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal, 32)
            .padding(.bottom, 48)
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
                    withAnimation { currentPage = 2 }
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
                    withAnimation { currentPage = 3 }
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
                withAnimation { currentPage = 2 }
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
        withAnimation { currentPage = 3 }
    }
}
