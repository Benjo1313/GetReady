import Foundation

@Observable
@MainActor
final class ActiveEventViewModel {
    let event: Event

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

    // MARK: - Live Activity

    @MainActor func startLiveActivity(manager: LiveActivityManager) async throws {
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

    @MainActor func completeCurrentTask(alarmService: AlarmService, manager: LiveActivityManager) async {
        guard let current = nextCheckpoint else { return }
        let index = sortedCheckpoints.firstIndex(where: { $0.id == current.id }) ?? 0
        await alarmService.cancelAlarm(forEventId: event.id, checkpointIndex: index)
        await toggleAndUpdate(current, manager: manager)
    }

    // MARK: - Private Helpers

    private func checkpoint(after checkpoint: Checkpoint, in sorted: [Checkpoint]) -> Checkpoint? {
        guard let idx = sorted.firstIndex(where: { $0.id == checkpoint.id }) else { return nil }
        let nextIdx = sorted.index(after: idx)
        return nextIdx < sorted.endIndex ? sorted[nextIdx] : nil
    }
}
