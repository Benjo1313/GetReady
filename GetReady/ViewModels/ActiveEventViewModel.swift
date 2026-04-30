import Foundation

@Observable
@MainActor
final class ActiveEventViewModel {
    let event: Event
    private(set) var startedAt: Date?
    private(set) var completedAt: [UUID: Date] = [:]

    init(event: Event) {
        self.event = event
    }

    var sortedCheckpoints: [Checkpoint] {
        event.checkpoints.sorted { $0.startTime < $1.startTime }
    }

    var nextCheckpoint: Checkpoint? {
        sortedCheckpoints.first { !$0.isCompleted }
    }

    var isComplete: Bool {
        sortedCheckpoints.allSatisfy(\.isCompleted)
    }

    func toggle(_ checkpoint: Checkpoint) {
        checkpoint.isCompleted.toggle()
    }

    /// Returns the first non-completed checkpoint whose effective time window contains `now`.
    func activeCheckpoint(at now: Date) -> Checkpoint? {
        sortedCheckpoints.first { checkpoint in
            !checkpoint.isCompleted &&
            CheckpointProgress.isActive(checkpoint, effectiveStart: effectiveStartTime(for: checkpoint), at: now)
        }
    }

    /// Effective start time for a checkpoint.
    /// - For the first checkpoint: `startedAt` if the user started early, otherwise `startTime`.
    /// - For subsequent checkpoints: the previous checkpoint's completion time if completed early,
    ///   otherwise `startTime`.
    func effectiveStartTime(for checkpoint: Checkpoint) -> Date {
        let sorted = sortedCheckpoints
        guard let idx = sorted.firstIndex(where: { $0.id == checkpoint.id }) else {
            return checkpoint.startTime
        }
        if idx == 0 {
            if let started = startedAt, started < checkpoint.startTime {
                return started
            }
            return checkpoint.startTime
        }
        let prev = sorted[idx - 1]
        if let prevDone = completedAt[prev.id], prevDone < checkpoint.startTime {
            return prevDone
        }
        return checkpoint.startTime
    }

    // MARK: - Live Activity

    @MainActor func startLiveActivity(manager: LiveActivityManager, at startDate: Date = Date()) async throws {
        startedAt = startDate
        let sorted = sortedCheckpoints
        guard let current = sorted.first(where: { !$0.isCompleted }) else { return }
        let next = checkpoint(after: current, in: sorted)

        let state = GetReadyAttributes.ContentState(
            currentCheckpointName: current.name,
            currentCheckpointStart: current.startTime,
            currentCheckpointDurationMinutes: current.durationMinutes,
            nextCheckpointName: next?.name
        )
        try await manager.start(eventName: event.name, arrivalTime: event.arrivalTime, initialState: state)
    }

    @MainActor func toggleAndUpdate(_ checkpoint: Checkpoint, manager: LiveActivityManager) async {
        toggle(checkpoint)

        guard !isComplete else {
            await manager.end()
            return
        }

        let sorted = sortedCheckpoints
        // nextCheckpoint is guaranteed non-nil when isComplete is false
        let current = nextCheckpoint!
        let next = self.checkpoint(after: current, in: sorted)

        let state = GetReadyAttributes.ContentState(
            currentCheckpointName: current.name,
            currentCheckpointStart: current.startTime,
            currentCheckpointDurationMinutes: current.durationMinutes,
            nextCheckpointName: next?.name
        )
        await manager.update(state: state)
    }

    @MainActor func completeCurrentTask(
        alarmService: AlarmService,
        manager: LiveActivityManager,
        at completionDate: Date = Date()
    ) async {
        await completeCurrentTask(
            alarmService: alarmService,
            expirationScheduler: TaskExpirationScheduler(
                alarmService: alarmService,
                nativeAlarmService: UnavailableNativeAlarmService()
            ),
            manager: manager,
            at: completionDate
        )
    }

    @MainActor func completeCurrentTask(
        alarmService: AlarmService,
        expirationScheduler: TaskExpirationScheduler,
        manager: LiveActivityManager,
        at completionDate: Date = Date()
    ) async {
        guard let current = nextCheckpoint else { return }
        let index = sortedCheckpoints.firstIndex(where: { $0.id == current.id }) ?? 0
        completedAt[current.id] = completionDate
        await alarmService.cancelAlarm(forEventId: event.id, checkpointIndex: index)
        await expirationScheduler.cancelAlerts(forEventId: event.id, checkpointIndex: index)
        await toggleAndUpdate(current, manager: manager)
    }

    @MainActor func autoAdvanceExpiredTasks(
        alarmService: AlarmService,
        expirationScheduler: TaskExpirationScheduler,
        manager: LiveActivityManager,
        at now: Date = Date()
    ) async {
        while let current = nextCheckpoint {
            let scheduledEnd = current.startTime.addingTimeInterval(Double(current.durationMinutes) * 60)
            guard now >= scheduledEnd else { return }

            await completeCurrentTask(
                alarmService: alarmService,
                expirationScheduler: expirationScheduler,
                manager: manager,
                at: scheduledEnd
            )
        }
    }

    // MARK: - Private Helpers

    private func checkpoint(after checkpoint: Checkpoint, in sorted: [Checkpoint]) -> Checkpoint? {
        guard let idx = sorted.firstIndex(where: { $0.id == checkpoint.id }) else { return nil }
        let nextIdx = sorted.index(after: idx)
        return nextIdx < sorted.endIndex ? sorted[nextIdx] : nil
    }
}
