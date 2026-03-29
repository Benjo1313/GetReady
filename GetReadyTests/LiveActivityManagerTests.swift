import Testing
import Foundation
@testable import GetReady

// MARK: - Mock

final class MockLiveActivityClient: LiveActivityClient, @unchecked Sendable {
    private(set) var startCalls: [(eventName: String, arrivalTime: Date, state: GetReadyAttributes.ContentState)] = []
    private(set) var updateCalls: [GetReadyAttributes.ContentState] = []
    private(set) var endCalls: Int = 0
    private(set) var isRunning = false

    func start(attributes: GetReadyAttributes, state: GetReadyAttributes.ContentState) async throws {
        startCalls.append((attributes.eventName, attributes.arrivalTime, state))
        isRunning = true
    }

    func update(state: GetReadyAttributes.ContentState) async {
        updateCalls.append(state)
    }

    func end() async {
        endCalls += 1
        isRunning = false
    }
}

// MARK: - Tests

@Suite("LiveActivityManager")
struct LiveActivityManagerTests {

    private func makeState(
        name: String = "Get Dressed",
        start: Date = Date(),
        duration: Int = 15,
        next: String? = "Do Hair"
    ) -> GetReadyAttributes.ContentState {
        GetReadyAttributes.ContentState(
            currentCheckpointName: name,
            currentCheckpointStart: start,
            currentCheckpointDurationMinutes: duration,
            nextCheckpointName: next
        )
    }

    @Test("start creates a live activity with correct attributes")
    func startCreatesActivity() async throws {
        let mock = MockLiveActivityClient()
        let manager = LiveActivityManager(client: mock)
        let arrivalTime = Date().addingTimeInterval(3600)
        let state = makeState()

        try await manager.start(eventName: "Dinner", arrivalTime: arrivalTime, initialState: state)

        #expect(mock.startCalls.count == 1)
        #expect(mock.startCalls[0].eventName == "Dinner")
        #expect(mock.startCalls[0].arrivalTime == arrivalTime)
    }

    @Test("update forwards content state to client")
    func updateForwardsState() async throws {
        let mock = MockLiveActivityClient()
        let manager = LiveActivityManager(client: mock)
        let state = makeState(name: "Do Hair", next: "Makeup")

        try await manager.start(eventName: "Dinner", arrivalTime: Date(), initialState: makeState())
        await manager.update(state: state)

        #expect(mock.updateCalls.count == 1)
        #expect(mock.updateCalls[0].currentCheckpointName == "Do Hair")
        #expect(mock.updateCalls[0].nextCheckpointName == "Makeup")
    }

    @Test("end tears down the activity")
    func endTearsDown() async throws {
        let mock = MockLiveActivityClient()
        let manager = LiveActivityManager(client: mock)

        try await manager.start(eventName: "Dinner", arrivalTime: Date(), initialState: makeState())
        await manager.end()

        #expect(mock.endCalls == 1)
    }

    @Test("update without start is a no-op")
    func updateWithoutStartIsNoOp() async {
        let mock = MockLiveActivityClient()
        let manager = LiveActivityManager(client: mock)

        await manager.update(state: makeState())

        #expect(mock.updateCalls.isEmpty)
    }

    @Test("end without start is a no-op")
    func endWithoutStartIsNoOp() async {
        let mock = MockLiveActivityClient()
        let manager = LiveActivityManager(client: mock)

        await manager.end()

        #expect(mock.endCalls == 0)
    }

    @Test("isActive is true after start and false after end")
    func isActiveTracksLifecycle() async throws {
        let mock = MockLiveActivityClient()
        let manager = LiveActivityManager(client: mock)

        #expect(await manager.isActive == false)

        try await manager.start(eventName: "Dinner", arrivalTime: Date(), initialState: makeState())
        #expect(await manager.isActive == true)

        await manager.end()
        #expect(await manager.isActive == false)
    }

    @Test("start refuses if arrival time is more than 7 hours away")
    func startRefusesIfTooFarOut() async throws {
        let mock = MockLiveActivityClient()
        let manager = LiveActivityManager(client: mock)
        let farAway = Date().addingTimeInterval(8 * 3600) // 8 hours out

        do {
            try await manager.start(eventName: "Dinner", arrivalTime: farAway, initialState: makeState())
            Issue.record("Expected LiveActivityError.tooEarlyToStart")
        } catch let error as LiveActivityError {
            #expect(error == .tooEarlyToStart)
        }

        #expect(mock.startCalls.isEmpty)
    }

    @Test("start succeeds if arrival time is exactly 7 hours away")
    func startSucceedsAtSevenHours() async throws {
        let mock = MockLiveActivityClient()
        let manager = LiveActivityManager(client: mock)
        let sevenHours = Date().addingTimeInterval(7 * 3600)

        try await manager.start(eventName: "Dinner", arrivalTime: sevenHours, initialState: makeState())

        #expect(mock.startCalls.count == 1)
    }
}
