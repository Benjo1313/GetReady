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
}
