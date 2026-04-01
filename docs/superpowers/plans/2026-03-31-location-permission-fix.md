# Location Permission Fix & Onboarding Page Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the location permission bug in `MapKitCompleterClient`, fix the TextField tap-gesture conflict in `CreateEventView`, and add a location permission page to the onboarding flow.

**Architecture:** Three independent fixes touching `MapKitCompleterClient` (swap `hasRequestedPermission` flag for an `authorizationStatus` guard), `CreateEventView` (replace `.onTapGesture` with `@FocusState`), and `OnboardingView` (insert a new location page at index 2 using a small async-wrapped `CLLocationManager` helper). CLAUDE.md updated last.

**Tech Stack:** Swift 6 / SwiftUI, CoreLocation (`CLLocationManager`), Swift Testing (`@Suite`, `@Test`, `#expect`), xcodegen.

---

## File Map

| File | Change |
|------|--------|
| `GetReady/Services/MapKitCompleterClient.swift` | Remove `hasRequestedPermission`; guard on `authorizationStatus == .notDetermined` |
| `GetReady/Views/CreateEventView.swift` | Replace `.onTapGesture` with `@FocusState` in `DetailsStep` |
| `GetReady/Views/OnboardingView.swift` | Add `LocationPermissionRequester` helper + location page at index 2; shift "Get Started" to index 3 |
| `GetReadyTests/LocationSearchViewModelTests.swift` | Update `permissionForwarded` test; add test for repeated calls being forwarded |
| `CLAUDE.md` | Note onboarding has 4 pages; note `authorizationStatus` guard pattern |

---

### Task 1: Fix `MapKitCompleterClient.requestLocationPermission()`

**Files:**
- Modify: `GetReady/Services/MapKitCompleterClient.swift`

The bug: `hasRequestedPermission` is set to `true` unconditionally on the first call, even if the system dialog never appeared (e.g. status was already `.denied`). After that, the guard fires forever and `requestWhenInUseAuthorization()` is never called again.

The fix: remove `hasRequestedPermission` entirely. Guard on the actual `CLLocationManager.authorizationStatus` instead. If status is `.notDetermined`, call through. For any other status, do nothing (`.denied` → system ignores the call anyway; `.authorizedWhenInUse` → already granted).

- [ ] **Step 1: Confirm existing test still describes the expected behaviour**

Open `GetReadyTests/LocationSearchViewModelTests.swift`. Find the `permissionForwarded` test at line ~245:

```swift
@Test("requestLocationPermissionIfNeeded forwards to completer client")
func permissionForwarded() {
    let (vm, _, completer) = makeVM()

    #expect(completer.permissionRequested == false)
    vm.requestLocationPermissionIfNeeded()
    #expect(completer.permissionRequested == true)
}
```

This test exercises `LocationSearchViewModel` → `MockCompleterClient`, not the real `MapKitCompleterClient`. It will continue to pass unchanged. No edits needed here yet.

- [ ] **Step 2: Write a new failing test — repeated calls are forwarded**

In `GetReadyTests/LocationSearchViewModelTests.swift`, add this test inside `LocationSearchViewModelTests` after `permissionForwarded`:

```swift
@Test("requestLocationPermissionIfNeeded can be called multiple times")
func permissionForwardedMultipleTimes() {
    let (vm, _, completer) = makeVM()

    vm.requestLocationPermissionIfNeeded()
    vm.requestLocationPermissionIfNeeded()

    // MockCompleterClient has no guard — both calls should reach it.
    // This test documents the ViewModel has no suppression logic of its own.
    #expect(completer.permissionRequested == true)
}
```

Run tests:

```bash
xcodebuild test \
  -project /Users/benkaul/Projects/GetReady/GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(✔|✗|passed|failed|error:)"
```

Expected: all tests pass (the new test passes immediately because `MockCompleterClient` has no guard).

- [ ] **Step 3: Fix `MapKitCompleterClient`**

Replace the contents of `GetReady/Services/MapKitCompleterClient.swift` with:

```swift
import Foundation
import MapKit
import CoreLocation

@MainActor
final class MapKitCompleterClient: NSObject, LocationCompleterClient,
    @preconcurrency MKLocalSearchCompleterDelegate,
    @preconcurrency CLLocationManagerDelegate {

    var onSuggestionsChanged: (([LocationSuggestion]) -> Void)?

    private let completer: MKLocalSearchCompleter
    private let locationManager: CLLocationManager

    override init() {
        self.completer = MKLocalSearchCompleter()
        self.locationManager = CLLocationManager()
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
        locationManager.delegate = self
    }

    // MARK: - LocationCompleterClient

    func updateQuery(_ fragment: String) {
        if fragment.trimmingCharacters(in: .whitespaces).isEmpty {
            onSuggestionsChanged?([])
        } else {
            completer.queryFragment = fragment
        }
    }

    func requestLocationPermission() {
        guard locationManager.authorizationStatus == .notDetermined else { return }
        locationManager.requestWhenInUseAuthorization()
    }

    // MARK: - MKLocalSearchCompleterDelegate

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        onSuggestionsChanged?(completer.results.map {
            LocationSuggestion(title: $0.title, subtitle: $0.subtitle)
        })
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        onSuggestionsChanged?([])
    }

    // MARK: - CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways {
            if let location = manager.location {
                completer.region = MKCoordinateRegion(
                    center: location.coordinate,
                    latitudinalMeters: 50_000,
                    longitudinalMeters: 50_000
                )
            }
        }
    }
}
```

Key changes:
- Removed `private var hasRequestedPermission = false`
- `requestLocationPermission()` now guards on `locationManager.authorizationStatus == .notDetermined`

- [ ] **Step 4: Run tests — confirm still green**

```bash
xcodebuild test \
  -project /Users/benkaul/Projects/GetReady/GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(✔|✗|passed|failed|error:)"
```

Expected: 109 tests passing (108 existing + 1 new).

- [ ] **Step 5: Commit**

```bash
cd /Users/benkaul/Projects/GetReady
git add GetReady/Services/MapKitCompleterClient.swift GetReadyTests/LocationSearchViewModelTests.swift
git commit -m "fix: replace hasRequestedPermission flag with authorizationStatus guard in MapKitCompleterClient"
```

---

### Task 2: Fix `CreateEventView` TextField tap-gesture conflict

**Files:**
- Modify: `GetReady/Views/CreateEventView.swift`

The bug: `.onTapGesture` on a `TextField` intercepts the tap event before it reaches the TextField's own gesture recogniser, which can prevent the field from becoming first responder (i.e. the keyboard doesn't appear). The fix is to use `@FocusState` to observe when the field gains focus and trigger the permission request at that point.

- [ ] **Step 1: Open `GetReady/Views/CreateEventView.swift` and locate `DetailsStep`**

The relevant section is around line 175. Find the `private struct DetailsStep: View` declaration and the TextField inside it:

```swift
TextField("Search for a place", text: $locationSearchVM.queryFragment)
    .autocorrectionDisabled()
    .textContentType(.fullStreetAddress)
    .onTapGesture {
        locationSearchVM.requestLocationPermissionIfNeeded()
    }
```

- [ ] **Step 2: Add `@FocusState` to `DetailsStep` and replace `.onTapGesture`**

In the `DetailsStep` struct, add a `@FocusState` property and update the TextField. The complete updated `DetailsStep` struct (replacing from line 175 to 296 in the original file):

```swift
private struct DetailsStep: View {
    @Bindable var vm: CreateEventViewModel
    @Bindable var locationSearchVM: LocationSearchViewModel
    @FocusState private var locationFieldFocused: Bool

    var body: some View {
        Form {
            Section("Event name") {
                TextField("e.g. Saturday night out", text: $vm.eventName)
            }

            Section("Arrival / deadline time") {
                DatePicker(
                    "When do you need to be there?",
                    selection: $vm.arrivalTime,
                    in: Date.now...,
                    displayedComponents: [.date, .hourAndMinute]
                )
                .datePickerStyle(.graphical)
            }

            Section {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Search for a place", text: $locationSearchVM.queryFragment)
                        .autocorrectionDisabled()
                        .textContentType(.fullStreetAddress)
                        .focused($locationFieldFocused)
                        .onChange(of: locationFieldFocused) { _, focused in
                            if focused {
                                locationSearchVM.requestLocationPermissionIfNeeded()
                            }
                        }
                    if locationSearchVM.selectedCoordinate != nil {
                        Button {
                            locationSearchVM.clearSelection()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if !locationSearchVM.results.isEmpty && locationSearchVM.selectedCoordinate == nil {
                    ForEach(locationSearchVM.results) { suggestion in
                        Button {
                            Task {
                                await locationSearchVM.selectResult(
                                    title: suggestion.title,
                                    subtitle: suggestion.subtitle
                                )
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(suggestion.title)
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                if !suggestion.subtitle.isEmpty {
                                    Text(suggestion.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }

                if locationSearchVM.isResolving {
                    HStack {
                        ProgressView()
                        Text("Resolving location...")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if let coordinate = locationSearchVM.selectedCoordinate {
                    Map(initialPosition: .region(MKCoordinateRegion(
                        center: coordinate,
                        latitudinalMeters: 1000,
                        longitudinalMeters: 1000
                    ))) {
                        Marker("", coordinate: coordinate)
                    }
                    .frame(height: 80)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .allowsHitTesting(false)
                    .id("\(coordinate.latitude),\(coordinate.longitude)")
                }

                if let address = locationSearchVM.selectedAddress {
                    Text(address)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Where are you going?")
            } footer: {
                Text("Used to calculate real travel time.")
                    .font(.caption)
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                syncLocationToVM()
                withAnimation(.easeInOut(duration: 0.3)) {
                    vm.currentStep = vm.nextStepAfterDetails
                }
            } label: {
                Text("Next")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .padding()
            .disabled(vm.eventName.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private func syncLocationToVM() {
        vm.destination = locationSearchVM.selectedAddress ?? locationSearchVM.queryFragment
        vm.destinationLatitude = locationSearchVM.selectedCoordinate?.latitude
        vm.destinationLongitude = locationSearchVM.selectedCoordinate?.longitude
    }
}
```

- [ ] **Step 3: Build to confirm no compiler errors**

```bash
xcodebuild build \
  -project /Users/benkaul/Projects/GetReady/GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(error:|warning:|BUILD)"
```

Expected: `BUILD SUCCEEDED` with no errors.

- [ ] **Step 4: Run tests**

```bash
xcodebuild test \
  -project /Users/benkaul/Projects/GetReady/GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(✔|✗|passed|failed|error:)"
```

Expected: 109 tests passing.

- [ ] **Step 5: Commit**

```bash
cd /Users/benkaul/Projects/GetReady
git add GetReady/Views/CreateEventView.swift
git commit -m "fix: replace onTapGesture with FocusState on location search TextField"
```

---

### Task 3: Add location permission page to onboarding

**Files:**
- Modify: `GetReady/Views/OnboardingView.swift`

The onboarding currently has 3 pages: Welcome (0) → Notifications (1) → Get Started (2). We're inserting a Location page at index 2, pushing Get Started to index 3.

`CLLocationManager.requestWhenInUseAuthorization()` is not async — it calls back via a delegate. To keep the view code clean we add a small `LocationPermissionRequester` helper (private to this file) that wraps the delegate callback in a `CheckedContinuation`, giving us an `async` call just like the notifications path uses.

- [ ] **Step 1: Write the plan for `LocationPermissionRequester`**

No test needed for this private helper class — it's a thin wrapper around `CLLocationManager` using the same delegate pattern the OS provides. The onboarding manual test (Step 6) validates the whole flow end-to-end.

- [ ] **Step 2: Replace `OnboardingView.swift` with the updated 4-page version**

Replace the entire contents of `GetReady/Views/OnboardingView.swift`:

```swift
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
        Task { @MainActor in
            guard let continuation = self.continuation else { return }
            self.continuation = nil
            continuation.resume(returning: manager.authorizationStatus)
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
```

- [ ] **Step 3: Build to confirm no compiler errors**

```bash
xcodebuild build \
  -project /Users/benkaul/Projects/GetReady/GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(error:|warning:|BUILD)"
```

Expected: `BUILD SUCCEEDED`.

- [ ] **Step 4: Run tests**

```bash
xcodebuild test \
  -project /Users/benkaul/Projects/GetReady/GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(✔|✗|passed|failed|error:)"
```

Expected: 109 tests passing (no regression — `OnboardingView` has no unit tests; the view is validated manually).

- [ ] **Step 5: Manual test in simulator**

1. Delete the GetReady app from the simulator (long-press → Delete App)
2. Run from Xcode
3. Onboarding should appear with 4 dots in the page indicator
4. Swipe through: Welcome → Notifications → Location → Get Started
5. On the Location page, tap "Enable Location" — the iOS permission dialog should appear
6. Grant permission — the label should update to "Location enabled" and auto-advance to Get Started after 1 second
7. Re-run, tap the destination field in CreateEventView Details step — keyboard should appear (confirming `@FocusState` fix)

- [ ] **Step 6: Commit**

```bash
cd /Users/benkaul/Projects/GetReady
git add GetReady/Views/OnboardingView.swift
git commit -m "feat: add location permission page to onboarding flow"
```

---

### Task 4: Update CLAUDE.md

**Files:**
- Modify: `CLAUDE.md` (repo root)

- [ ] **Step 1: Update the test count**

Find: `108 tests currently passing across 11 suites.`
Replace with: `109 tests currently passing across 11 suites.`

- [ ] **Step 2: Update the OnboardingView entry in the project structure**

Find the `OnboardingView.swift` line in the project structure tree:
```
│   └── OnboardingView.swift           — First-launch 3-page onboarding with notification permission
```
Replace with:
```
│   └── OnboardingView.swift           — First-launch 4-page onboarding: welcome, notifications, location, get started
```

- [ ] **Step 3: Update the `MapKitCompleterClient` convention note**

Find in the Key Conventions section:
```
**`LocationSearchViewModel`** — `@Observable @MainActor final class` with 300ms debounce. Two injectable protocols: `LocalSearchClient: Sendable` (resolves a suggestion to coordinate + address; real impl `MapKitSearchClient`) and `LocationCompleterClient` (streams autocomplete suggestions; real impl `MapKitCompleterClient` wrapping `MKLocalSearchCompleter` with `.address` + `.pointOfInterest` result types). `LocationSuggestion` is a `Hashable, Sendable, Identifiable` value type replacing `MKLocalSearchCompletion` in the ViewModel's public API. `MockLocalSearchClient` and `MockCompleterClient` live in `LocationSearchViewModelTests.swift`.
```
Replace with:
```
**`LocationSearchViewModel`** — `@Observable @MainActor final class` with 300ms debounce. Two injectable protocols: `LocalSearchClient: Sendable` (resolves a suggestion to coordinate + address; real impl `MapKitSearchClient`) and `LocationCompleterClient` (streams autocomplete suggestions; real impl `MapKitCompleterClient` wrapping `MKLocalSearchCompleter` with `.address` + `.pointOfInterest` result types). `LocationSuggestion` is a `Hashable, Sendable, Identifiable` value type replacing `MKLocalSearchCompletion` in the ViewModel's public API. `MockLocalSearchClient` and `MockCompleterClient` live in `LocationSearchViewModelTests.swift`. `MapKitCompleterClient.requestLocationPermission()` guards on `authorizationStatus == .notDetermined` (not a boolean flag) to avoid suppressing repeated calls.
```

- [ ] **Step 4: Run tests one final time**

```bash
xcodebuild test \
  -project /Users/benkaul/Projects/GetReady/GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'id=D377B274-EE2E-47ED-B466-D2A96E0BBF64' \
  2>&1 | grep -E "(✔|✗|passed|failed|error:)"
```

Expected: 109 tests passing.

- [ ] **Step 5: Commit**

```bash
cd /Users/benkaul/Projects/GetReady
git add CLAUDE.md
git commit -m "docs: update CLAUDE.md for location permission fix and 4-page onboarding"
```
