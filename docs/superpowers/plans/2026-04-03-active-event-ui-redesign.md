# Active Event UI Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Redesign `ActiveEventView` so the active checkpoint is presented in a dedicated "In Progress" card, while the "All Tasks" section becomes a simpler checklist.

**Architecture:** Keep all schedule math in `CheckpointProgress` and keep all presentation changes inside `ActiveEventView`. Do not change `ActiveEventViewModel`; the current `effectiveStartTime(for:)` behavior already supports early-start cascades. Interpret the grey "Next up" waiting state as the pre-start state before the first checkpoint begins, because once a previous checkpoint is completed early the next checkpoint becomes active immediately under the current model.

**Tech Stack:** Swift 6, SwiftUI, SwiftData, Swift Testing

---

## File Map

- `GetReady/ViewModels/CheckpointProgress.swift`
  Centralize scheduled-end helpers for the redesign: progress fraction, `"X min left"`, and `"Due h:mm a"`.
- `GetReady/Views/ActiveEventView.swift`
  Move progress/timer UI into the top card, switch the section header styling based on active state, and simplify `CheckpointRow`.
- `GetReadyTests/CheckpointProgressTests.swift`
  Lock in the new scheduled-end math and text output so the UI logic can be refactored safely.

## Constraints And Assumptions

- `ActiveEventViewModel` stays unchanged.
- `CheckpointProgress.isActive` stays unchanged.
- The top card keeps the existing "Done — move to next" action only for active checkpoints; pre-start continues to rely on the existing `startEarlySection`.
- The checklist row shows only the checkpoint time, not an inline elapsed/remaining label.
- The only automated tests changed in this plan are `CheckpointProgressTests`; UI validation for `ActiveEventView` is build + simulator verification.

### Task 1: Update `CheckpointProgress` API Around Scheduled End Time

**Files:**
- Modify: `GetReadyTests/CheckpointProgressTests.swift`
- Modify: `GetReady/ViewModels/CheckpointProgress.swift`

- [ ] **Step 1: Write the failing tests for the new helper API**

In `GetReadyTests/CheckpointProgressTests.swift`, replace the old `timeLabel` coverage with these tests and update the effective-start fraction expectations:

```swift
import Testing
import Foundation
import SwiftData
@testable import GetReady

@Suite("CheckpointProgress")
struct CheckpointProgressTests {

    private func makeCheckpoint(startTime: Date, durationMinutes: Int) -> Checkpoint {
        Checkpoint(name: "Test", startTime: startTime, durationMinutes: durationMinutes)
    }

    @Test("fraction with effectiveStart uses scheduled end as the denominator")
    func fractionEffectiveStartUsesScheduledEndWindow() {
        let scheduledStart = Date(timeIntervalSince1970: 3_600)
        let effectiveStart = scheduledStart.addingTimeInterval(-5 * 60)
        let checkpoint = makeCheckpoint(startTime: scheduledStart, durationMinutes: 10)
        let now = effectiveStart.addingTimeInterval(5 * 60)

        #expect(abs(CheckpointProgress.fraction(for: checkpoint, effectiveStart: effectiveStart, at: now) - (1.0 / 3.0)) < 0.001)
    }

    @Test("fraction with effectiveStart reaches 1.0 at scheduled end")
    func fractionEffectiveStartEndsAtScheduledDeadline() {
        let scheduledStart = Date(timeIntervalSince1970: 3_600)
        let effectiveStart = scheduledStart.addingTimeInterval(-5 * 60)
        let checkpoint = makeCheckpoint(startTime: scheduledStart, durationMinutes: 10)
        let scheduledEnd = scheduledStart.addingTimeInterval(10 * 60)

        #expect(CheckpointProgress.fraction(for: checkpoint, effectiveStart: effectiveStart, at: scheduledEnd) == 1.0)
    }

    @Test("remaining returns whole minutes left before the scheduled end")
    func remainingShowsMinutesLeft() {
        let start = Date(timeIntervalSince1970: 3_600)
        let checkpoint = makeCheckpoint(startTime: start, durationMinutes: 30)
        let now = start.addingTimeInterval(60)

        #expect(CheckpointProgress.remaining(for: checkpoint, at: now) == "29 min left")
    }

    @Test("remaining returns under one minute copy near the deadline")
    func remainingShowsLessThanOneMinute() {
        let start = Date(timeIntervalSince1970: 3_600)
        let checkpoint = makeCheckpoint(startTime: start, durationMinutes: 30)
        let now = start.addingTimeInterval((30 * 60) - 30)

        #expect(CheckpointProgress.remaining(for: checkpoint, at: now) == "< 1 min left")
    }

    @Test("remaining returns an empty string once the checkpoint is past due")
    func remainingIsEmptyWhenPastDue() {
        let start = Date(timeIntervalSince1970: 3_600)
        let checkpoint = makeCheckpoint(startTime: start, durationMinutes: 30)
        let now = start.addingTimeInterval((30 * 60) + 1)

        #expect(CheckpointProgress.remaining(for: checkpoint, at: now) == "")
    }

    @Test("dueTime uses the scheduled end time")
    func dueTimeUsesScheduledEnd() {
        let start = Date(timeIntervalSince1970: 3_600)
        let checkpoint = makeCheckpoint(startTime: start, durationMinutes: 30)
        let scheduledEnd = start.addingTimeInterval(30 * 60)

        #expect(CheckpointProgress.dueTime(for: checkpoint) == "Due \(scheduledEnd.formatted(date: .omitted, time: .shortened))")
    }
}
```

- [ ] **Step 2: Run the focused tests to verify they fail**

Run:

```bash
cd /Users/benkaul/projects/GetReady && xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:GetReadyTests/CheckpointProgressTests
```

Expected:
- compile errors for missing `remaining(for:at:)` and `dueTime(for:)`
- at least one failing assertion for the old effective-start denominator

- [ ] **Step 3: Implement the new helper behavior in `CheckpointProgress.swift`**

Replace the contents of `GetReady/ViewModels/CheckpointProgress.swift` with:

```swift
import Foundation

/// Pure functions for computing progress through a checkpoint's time window.
/// No SwiftUI dependency — all functions are deterministic given a `now` date.
enum CheckpointProgress {

    private static func scheduledEnd(for checkpoint: Checkpoint) -> Date {
        checkpoint.startTime.addingTimeInterval(Double(checkpoint.durationMinutes) * 60)
    }

    /// Progress fraction in [0.0, 1.0].
    /// - Returns 0.0 if `now` is before `startTime`.
    /// - Returns 1.0 if `now` is at or after `startTime + durationMinutes`.
    static func fraction(for checkpoint: Checkpoint, at now: Date) -> Double {
        let total = scheduledEnd(for: checkpoint).timeIntervalSince(checkpoint.startTime)
        guard total > 0 else { return 1.0 }
        let elapsed = now.timeIntervalSince(checkpoint.startTime)
        return max(0.0, min(1.0, elapsed / total))
    }

    /// True when `now` is within `[startTime, startTime + durationMinutes)`.
    static func isActive(_ checkpoint: Checkpoint, at now: Date) -> Bool {
        let end = scheduledEnd(for: checkpoint)
        return now >= checkpoint.startTime && now < end
    }

    /// Formats total seconds as `"M:SS"` (e.g. 155 → `"2:35"`).
    static func formatSeconds(_ totalSeconds: Int) -> String {
        let clamped = max(0, totalSeconds)
        let minutes = clamped / 60
        let seconds = clamped % 60
        return "\(minutes):\(String(format: "%02d", seconds))"
    }

    /// Human-readable label: `"29 min left"`, `"< 1 min left"`, or `""` when past due.
    static func remaining(for checkpoint: Checkpoint, at now: Date) -> String {
        let remainingSeconds = Int(scheduledEnd(for: checkpoint).timeIntervalSince(now))
        guard remainingSeconds > 0 else { return "" }
        if remainingSeconds < 60 { return "< 1 min left" }
        return "\(remainingSeconds / 60) min left"
    }

    /// Human-readable due-time label using the scheduled end.
    static func dueTime(for checkpoint: Checkpoint) -> String {
        "Due \(scheduledEnd(for: checkpoint).formatted(date: .omitted, time: .shortened))"
    }

    // MARK: - Effective-start overloads (for early completion cascade)

    /// Progress fraction using an overridden effective start time.
    static func fraction(for checkpoint: Checkpoint, effectiveStart: Date, at now: Date) -> Double {
        let total = scheduledEnd(for: checkpoint).timeIntervalSince(effectiveStart)
        guard total > 0 else { return 1.0 }
        let elapsed = now.timeIntervalSince(effectiveStart)
        return max(0.0, min(1.0, elapsed / total))
    }

    /// True when `now` is within `[effectiveStart, effectiveStart + durationMinutes)`.
    static func isActive(_ checkpoint: Checkpoint, effectiveStart: Date, at now: Date) -> Bool {
        let end = effectiveStart.addingTimeInterval(Double(checkpoint.durationMinutes) * 60)
        return now >= effectiveStart && now < end
    }
}
```

- [ ] **Step 4: Re-run the focused tests to verify they pass**

Run:

```bash
cd /Users/benkaul/projects/GetReady && xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:GetReadyTests/CheckpointProgressTests
```

Expected:
- `CheckpointProgressTests` passes with no compile errors

- [ ] **Step 5: Commit**

```bash
cd /Users/benkaul/projects/GetReady && git add GetReady/ViewModels/CheckpointProgress.swift GetReadyTests/CheckpointProgressTests.swift
git commit -m "feat: update active event progress timing helpers"
```

---

### Task 2: Refactor The Top Card Into An "In Progress" Presentation

**Files:**
- Modify: `GetReady/Views/ActiveEventView.swift`

- [ ] **Step 1: Replace `nextUpSection` with a card that switches between "Next up" and "In Progress"**

In `GetReady/Views/ActiveEventView.swift`, replace the existing `nextUpSection` computed property with:

```swift
private var inProgressSection: some View {
    Section {
        if let next = vm.nextCheckpoint {
            let effectiveStart = vm.effectiveStartTime(for: next)
            let hasStarted = effectiveStart <= now

            VStack(alignment: .leading, spacing: 12) {
                Text(next.name)
                    .font(.title3.weight(.semibold))

                if hasStarted {
                    let fraction = CheckpointProgress.fraction(for: next, effectiveStart: effectiveStart, at: now)
                    let remaining = CheckpointProgress.remaining(for: next, at: now)
                    let dueTime = CheckpointProgress.dueTime(for: next)

                    HStack(spacing: 8) {
                        Text("Started \(effectiveStart.formatted(date: .omitted, time: .shortened))")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Label("Running", systemImage: "circle.fill")
                            .labelStyle(.titleAndIcon)
                            .foregroundStyle(.green)
                    }
                    .font(.subheadline)

                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color(.systemGray5))
                            Capsule()
                                .fill(Color.green)
                                .frame(width: geometry.size.width * fraction)
                        }
                    }
                    .frame(height: 6)

                    HStack {
                        Text(remaining)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(dueTime)
                            .foregroundStyle(.orange)
                    }
                    .font(.subheadline)
                    
                    Button("Done — move to next") {
                        Task {
                            await vm.completeCurrentTask(alarmService: alarmService, manager: liveActivityManager)
                        }
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    }
                    .foregroundStyle(.blue)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Label(effectiveStart.formatted(date: .omitted, time: .shortened), systemImage: "clock")
                            Spacer()
                            Text(effectiveStart, style: .relative)
                                .foregroundStyle(.secondary)
                        }
                        .font(.subheadline)

                        Text("This checkpoint becomes active at its scheduled start.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.vertical, 4)
        }
    } header: {
        if let next = vm.nextCheckpoint {
            let effectiveStart = vm.effectiveStartTime(for: next)
            let hasStarted = effectiveStart <= now

            Text(hasStarted ? "In Progress" : "Next up")
                .foregroundStyle(hasStarted ? .green : .secondary)
        }
    }
}
```

- [ ] **Step 2: Update the list body and simplify `CheckpointRow`**

In the `body`, change the non-complete branch from:

```swift
nextUpSection
```

to:

```swift
inProgressSection
```

In `checkpointsSection`, replace the `CheckpointRow` call with:

```swift
CheckpointRow(
    checkpoint: checkpoint,
    isActive: activeID == checkpoint.id,
    effectiveStart: effectiveStart
) {
    Task {
        await vm.toggleAndUpdate(checkpoint, manager: liveActivityManager)
    }
    UIImpactFeedbackGenerator(style: .light).impactOccurred()
}
```

Then replace the full `CheckpointRow` definition with:

```swift
private struct CheckpointRow: View {
    let checkpoint: Checkpoint
    let isActive: Bool
    let effectiveStart: Date
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 12) {
                icon
                    .font(.title3)
                    .symbolEffect(.bounce, value: checkpoint.isCompleted)
                    .animation(.spring(response: 0.35, dampingFraction: 0.6), value: checkpoint.isCompleted)

                VStack(alignment: .leading, spacing: 2) {
                    Text(checkpoint.name)
                        .strikethrough(checkpoint.isCompleted)
                        .foregroundStyle(checkpoint.isCompleted ? .secondary : .primary)

                    Text(effectiveStart.formatted(date: .omitted, time: .shortened))
                        .font(.caption)
                        .foregroundStyle(isActive ? .green : .secondary)
                }

                Spacer()
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isActive ? Color.green.opacity(0.10) : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }

    private var icon: some View {
        Group {
            if checkpoint.isCompleted {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else if isActive {
                Image(systemName: "circle.fill")
                    .foregroundStyle(.green)
            } else {
                Image(systemName: "circle")
                    .foregroundStyle(.secondary)
            }
        }
    }
}
```

- [ ] **Step 3: Build the app to catch any SwiftUI regressions**

Run:

```bash
cd /Users/benkaul/projects/GetReady && xcodebuild build \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

Expected:
- build completes without compile errors

- [ ] **Step 4: Run the focused progress tests again after the view refactor**

Run:

```bash
cd /Users/benkaul/projects/GetReady && xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:GetReadyTests/CheckpointProgressTests
```

Expected:
- `CheckpointProgressTests` still passes after wiring the new UI

- [ ] **Step 5: Commit**

```bash
cd /Users/benkaul/projects/GetReady && git add GetReady/Views/ActiveEventView.swift
git commit -m "feat: redesign active event in-progress card"
```

---

### Task 3: Verify The Full Redesign End-To-End

**Files:**
- Modify: `GetReady/Views/ActiveEventView.swift` if simulator review reveals spacing/accessibility issues

- [ ] **Step 1: Run the full test suite**

Run:

```bash
cd /Users/benkaul/projects/GetReady && xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

Expected:
- full test suite passes

- [ ] **Step 2: Manually verify the three UI states in the simulator**

Check these states in `ActiveEventView`:
- pre-start: grey `Next up` header, scheduled time, relative countdown
- active checkpoint: green `In Progress` header, running badge, progress bar, remaining copy, orange due time
- checklist rows: no inline progress bar, green tint on active row, strikethrough on completed row

If spacing or color hierarchy is off, make only the minimal SwiftUI tweaks needed inside `GetReady/Views/ActiveEventView.swift`.

- [ ] **Step 3: Re-run build or tests if Step 2 changed code**

Run one of:

```bash
cd /Users/benkaul/projects/GetReady && xcodebuild build \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

or:

```bash
cd /Users/benkaul/projects/GetReady && xcodebuild test \
  -project GetReady.xcodeproj \
  -scheme GetReady \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:GetReadyTests/CheckpointProgressTests
```

Expected:
- the command used exits cleanly

- [ ] **Step 4: Commit the final polish if any code changed**

```bash
cd /Users/benkaul/projects/GetReady && git add GetReady/Views/ActiveEventView.swift
git commit -m "chore: polish active event redesign"
```

---

## Spec Coverage Check

- Section label swap and card layout: covered by Task 2.
- Scheduled-end progress math, remaining copy, and due-time copy: covered by Task 1.
- Checklist row simplification and active-row styling: covered by Task 2.
- No `ActiveEventViewModel` changes: preserved by architecture and file map.
- Required test updates for `CheckpointProgressTests`: covered by Task 1.

## Placeholder Scan

- No `TODO`, `TBD`, or deferred implementation notes remain.
- Every code-changing step includes concrete code or an exact command.
- The only manual-only step is the simulator verification in Task 3, which does not introduce undefined behavior.
