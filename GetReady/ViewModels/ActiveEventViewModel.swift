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

    func startLiveActivity(manager: LiveActivityManager) async throws {
        guard let current = nextCheckpoint else { return }
        let sorted = sortedCheckpoints
        let currentIndex = sorted.firstIndex(where: { $0.id == current.id })
        let next = currentIndex.flatMap { idx in
            let nextIdx = sorted.index(after: idx)
            return nextIdx < sorted.endIndex ? sorted[nextIdx] : nil
        }

        let state = GetReadyAttributes.ContentState(
            currentCheckpointName: current.name,
            currentCheckpointStart: current.startTime,
            currentCheckpointDurationMinutes: current.durationMinutes,
            nextCheckpointName: next?.name
        )
        try await manager.start(eventName: event.name, arrivalTime: event.arrivalTime, initialState: state)
    }

    func toggleAndUpdate(_ checkpoint: Checkpoint, manager: LiveActivityManager) async {
        toggle(checkpoint)

        if isComplete {
            await manager.end()
            return
        }

        guard let current = nextCheckpoint else {
            await manager.end()
            return
        }

        let sorted = sortedCheckpoints
        let currentIndex = sorted.firstIndex(where: { $0.id == current.id })
        let next = currentIndex.flatMap { idx in
            let nextIdx = sorted.index(after: idx)
            return nextIdx < sorted.endIndex ? sorted[nextIdx] : nil
        }

        let state = GetReadyAttributes.ContentState(
            currentCheckpointName: current.name,
            currentCheckpointStart: current.startTime,
            currentCheckpointDurationMinutes: current.durationMinutes,
            nextCheckpointName: next?.name
        )
        await manager.update(state: state)
    }
}
