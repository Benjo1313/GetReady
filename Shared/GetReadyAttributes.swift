import ActivityKit
import Foundation

struct GetReadyAttributes: ActivityAttributes {
    /// Static data — set once when the activity starts.
    let eventName: String
    let arrivalTime: Date

    /// Dynamic data — updated as checkpoints progress.
    struct ContentState: Codable, Hashable {
        let currentCheckpointName: String
        let currentCheckpointStart: Date
        let currentCheckpointDurationMinutes: Int
        let nextCheckpointName: String?
    }
}
