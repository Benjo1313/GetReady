# ActiveEventView UI Redesign

**Date:** 2026-04-03  
**Status:** Approved  

---

## Overview

Redesign the `ActiveEventView` to surface the active task more prominently, move the progress bar and timer into the "In Progress" card, and simplify the "All Tasks" list into a clean checklist.

---

## UI Changes

### 1. Section Label: "Next up" → "In Progress"

When `effectiveStart <= now`, the section header changes from the grey "NEXT UP" to a green "IN PROGRESS" label. While waiting for the next task (e.g. user completed previous task early and the next task hasn't started yet), it reverts to the grey "NEXT UP" with countdown and "Start Early" button — same as before.

### 2. In Progress Card Layout

```
IN PROGRESS                          ← green section label

Wake Up & Coffee                     ← task name (title3, semibold)

Started 6:45 AM          ● Running   ← effective start (grey) · running indicator (green)
[████░░░░░░░░░░░░░░░░░░░░░░░]        ← 6px progress bar, green fill
29 min left              Due 7:15 AM ← remaining (grey, left) · scheduled end (amber, right)

[     Done — move to next     ]      ← action button
```

**Timer logic — anchored to scheduled end time:**
- `scheduledEnd = checkpoint.startTime + durationMinutes * 60`
- `totalWindow = scheduledEnd - effectiveStart`
- `fraction = (now - effectiveStart) / totalWindow` (clamped 0–1)
- `remaining = max(0, scheduledEnd - now)` displayed as "X min left"
- `dueTime = scheduledEnd` displayed as "Due 7:15 AM"

Starting early gives the user extra time on the current task; the bar and countdown always aim at the same hard deadline. Other tasks are unaffected.

### 3. All Tasks List — Clean Checklist

Progress bar removed from `CheckpointRow`. The active task is distinguished by:
- Green `●` icon
- Green time label (effective start time)
- Subtle green background tint

| State | Icon | Name style | Time label |
|---|---|---|---|
| Active | `●` green | Normal | Effective start, **green** |
| Completed | `✓` green | Strikethrough, secondary | Effective start, grey |
| Future | `○` grey | Normal | Scheduled start, grey |

No progress bar anywhere in the list — that lives exclusively in the "In Progress" card above.

---

## Data Flow

### `CheckpointProgress` changes

Replace the existing `timeLabel(for:effectiveStart:at:)` with two new static methods:

```swift
static func remaining(for checkpoint: Checkpoint, at now: Date) -> String
// "29 min left", "< 1 min left", or "" when past due

static func dueTime(for checkpoint: Checkpoint) -> String
// "Due 7:15 AM"
```

Update `fraction(for:effectiveStart:at:)` to use `scheduledEnd` as the denominator:

```swift
// Before: fraction = elapsed / (durationMinutes * 60)
// After:  fraction = elapsed / (scheduledEnd - effectiveStart)
```

where `scheduledEnd = checkpoint.startTime + TimeInterval(checkpoint.durationMinutes * 60)`.

### `CheckpointRow` changes

- Remove `progress: Double` and `timeLabel: String` parameters
- Add `effectiveStart: Date` parameter (used to display the correct time in green)
- Remove `progressBar` private view
- Time label: `effectiveStart.formatted(date: .omitted, time: .shortened)` coloured green when active, grey otherwise

### `nextUpSection` (the "In Progress" card) changes

- Rename to `inProgressSection` when active
- Section header: `"In Progress"` (green) vs `"Next up"` (grey)
- Replace the clock label + countdown with the new card layout above
- Compute `scheduledEnd`, `fraction`, `remaining`, `dueTime` inline from `checkpoint` and `vm.effectiveStartTime(for:)`

---

## What Is NOT Changing

- `ActiveEventViewModel` — no changes needed; `effectiveStartTime(for:)` already exists and is correct
- `CheckpointProgress.isActive` — unchanged
- `CheckpointProgress.fraction` signature — same parameters, denominator changes internally
- Start Early / waiting state — unchanged behaviour
- Live Activity / alarms — untouched

---

## Tests to Update

- `CheckpointProgressTests` — update `fraction` tests to use scheduled-end denominator; add tests for `remaining(for:at:)` and `dueTime(for:)`, remove or update `timeLabel` tests
- No `ActiveEventViewModelTests` changes needed
