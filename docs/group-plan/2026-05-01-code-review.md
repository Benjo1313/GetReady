# Group Plan Code Review

Date: 2026-05-01

Current status: this review covers preserved future group-plan code. The feature is currently disabled in the main app via `AppFeatureFlags.groupPlansEnabled = false`, so shared-event UI, invite deep links, group sync/realtime/push behavior, and host auth are not active user-facing paths. The findings remain relevant before re-enabling group plans.

## Scope

Reviewed the recent shared-event and group-plan implementation across:

- app wiring and deep links
- shared-event creation and acceptance flows
- local sync and realtime integration
- push registration behavior
- unit and UI test coverage

Build validation passed with:

```sh
xcodebuild build -scheme GetReady -project GetReady.xcodeproj -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
```

## Findings

### 1. Shared event creation is not transactional

File: [GetReady/Services/SharedEventCreationService.swift](/Users/Benjo/Projects/GetReady/GetReady/Services/SharedEventCreationService.swift:115)

Severity: High

`createSharedEvent(_:)` performs four separate remote writes in order:

1. create shared event
2. create checkpoints
3. create host participant
4. create invite

If any later step fails, earlier writes are already committed, but the UI still reports the operation as failed. That can leave orphaned or partial server state and makes retries unsafe because the user may create duplicate server records without realizing it.

Recommended fix:

- move the full host-creation flow behind one server-side RPC/transaction, or
- add explicit compensating cleanup for earlier writes when a later step fails

### 2. Custom-scheme deep-link support does not match app registration

Files:

- [GetReady/App/AppDeepLink.swift](/Users/Benjo/Projects/GetReady/GetReady/App/AppDeepLink.swift:24)
- [GetReady/Info.plist](/Users/Benjo/Projects/GetReady/GetReady/Info.plist:19)

Severity: Medium

The deep-link parser accepts `getready://invite/...`, but the app only registers `com.benkaul.GetReady` as a URL scheme. That means the custom-scheme invite path described by the parser and tests will not actually launch the app unless the registered scheme is updated to match.

Recommended fix:

- either register `getready` as a URL scheme, or
- stop claiming support for `getready://...` and standardize on universal links plus the registered callback scheme

### 3. Push-token registration can be skipped until a later app foreground

Files:

- [GetReady/Views/HomeView.swift](/Users/Benjo/Projects/GetReady/GetReady/Views/HomeView.swift:108)
- [GetReady/Services/GroupPlanPushRegistrationService.swift](/Users/Benjo/Projects/GetReady/GetReady/Services/GroupPlanPushRegistrationService.swift:31)

Severity: Medium

Push upload depends on an APNs token callback or an app-active transition. If the device token arrives before the user has an authenticated session, `registerDeviceToken(_:)` exits early and the token is not retried immediately when auth later becomes available. In practice, that can delay registration for newly joined or newly signed-in users.

Recommended fix:

- cache the latest device token locally and retry when auth state changes, or
- trigger registration immediately after sign-in / invite acceptance when a token is already known

## Notes

- The app target builds successfully.
- I was initially unable to inspect CoreSimulator from the sandbox because CoreSimulatorService was not reachable there.
- After rerunning `simctl` outside the sandbox, the booted device was visible as `iPhone 17 Pro (49C34962-AD2A-42BB-A3B2-DAB5D4DC3A73)`.
