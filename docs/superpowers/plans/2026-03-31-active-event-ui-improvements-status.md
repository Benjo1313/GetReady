# Implementation Status: Active Event UI Improvements

**Plan file:** `docs/superpowers/plans/2026-03-31-active-event-ui-improvements.md`
**Branch:** `feat/active-event-ui-improvements`

---

## Tasks

| # | Task | Status |
|---|------|--------|
| 1 | Add `cancelAllAlarms(forEventId:checkpointCount:)` and `cancelAlarm(forEventId:checkpointIndex:)` to `AlarmService` | ✅ Done |
| 2 | Add `hasStarted: Bool` to `Event` model | ✅ Done |
| 3 | Persist live activity started state in `ActiveEventView` | ✅ Done |
| 4 | Add `completeCurrentTask(alarmService:manager:)` to `ActiveEventViewModel` | ✅ Done |
| 5 | Add "Done — move to next" button to `ActiveEventView` | ✅ Done |
| 6 | Add swipe-to-delete to `HomeView` | ✅ Done |

---

## Current Status

**Working on Task 2:** Added `var hasStarted: Bool` and `self.hasStarted = false` to `GetReady/Models/Event.swift`. Have not yet verified the build.

---

## Next Steps

1. Verify the `Event.swift` change builds cleanly
2. Commit Task 2
3. **Task 3** — Update `ActiveEventView.swift`:
   - In `.task`, if `event.hasStarted && !vm.isComplete`, set `liveActivityStarted = true` and call `scheduleArrivalTimeEnd()` instead of running `autoStartLiveActivityIfNeeded()`
   - In `startLiveActivity()`, set `event.hasStarted = true` before setting `liveActivityStarted = true`
4. **Task 4** — Add `completeCurrentTask` to `ActiveEventViewModel` (TDD: tests first in `ActiveEventViewModelTests.swift`, then implementation)
5. **Task 5** — Inject `alarmService` into `ActiveEventView` and add button to `nextUpSection`
6. **Task 6** — Rewrite `HomeView` with swipe-to-delete, `deleteEvent(_ event:)` helper that cancels alarms + conditionally ends live activity + deletes from SwiftData
