import ActivityKit
import Foundation

// MARK: - Protocol (enables test injection)

protocol LiveActivityClient: Sendable {
    func start(attributes: GetReadyAttributes, state: GetReadyAttributes.ContentState) async throws
    func update(state: GetReadyAttributes.ContentState) async
    func end() async
}

// MARK: - Errors

enum LiveActivityError: Error, LocalizedError, Equatable {
    case tooEarlyToStart

    var errorDescription: String? {
        switch self {
        case .tooEarlyToStart: "Live Activity can't start more than 7 hours before arrival."
        }
    }
}

// MARK: - Service

actor LiveActivityManager {
    private let client: any LiveActivityClient
    private(set) var isActive = false

    /// Maximum seconds before arrival that a Live Activity may start (7 hours).
    static let maxLeadTimeSeconds: TimeInterval = 7 * 3600

    init(client: any LiveActivityClient = SystemLiveActivityClient()) {
        self.client = client
    }

    func start(eventName: String, arrivalTime: Date, initialState: GetReadyAttributes.ContentState) async throws {
        let leadTime = arrivalTime.timeIntervalSinceNow
        if leadTime > Self.maxLeadTimeSeconds {
            throw LiveActivityError.tooEarlyToStart
        }

        let attributes = GetReadyAttributes(eventName: eventName, arrivalTime: arrivalTime)
        try await client.start(attributes: attributes, state: initialState)
        isActive = true
    }

    func update(state: GetReadyAttributes.ContentState) async {
        guard isActive else { return }
        await client.update(state: state)
    }

    func end() async {
        guard isActive else { return }
        await client.end()
        isActive = false
    }
}

// MARK: - Real ActivityKit implementation

final class SystemLiveActivityClient: LiveActivityClient, @unchecked Sendable {
    private var currentActivity: Activity<GetReadyAttributes>?

    func start(attributes: GetReadyAttributes, state: GetReadyAttributes.ContentState) async throws {
        let staleDate = state.currentCheckpointStart.addingTimeInterval(
            TimeInterval(state.currentCheckpointDurationMinutes * 60)
        )
        let content = ActivityContent(state: state, staleDate: staleDate)
        let activity = try Activity.request(attributes: attributes, content: content, pushType: nil)
        currentActivity = activity
    }

    func update(state: GetReadyAttributes.ContentState) async {
        guard let activity = currentActivity else { return }
        let staleDate = state.currentCheckpointStart.addingTimeInterval(
            TimeInterval(state.currentCheckpointDurationMinutes * 60)
        )
        let content = ActivityContent(state: state, staleDate: staleDate)
        await activity.update(content)
    }

    func end() async {
        guard let activity = currentActivity else { return }
        await activity.end(nil, dismissalPolicy: .immediate)
        currentActivity = nil
    }
}
