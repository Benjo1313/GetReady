import Foundation
import Testing
@testable import GetReady

@MainActor
@Suite("CreateSharedEventViewModel")
struct CreateSharedEventViewModelTests {
    @Test("initial state starts with one editable checkpoint before arrival")
    func initialState() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let vm = CreateSharedEventViewModel(now: { now })

        #expect(vm.eventName == "")
        #expect(vm.hostDisplayName == "")
        #expect(vm.location == "")
        #expect(vm.arrivalTime == now.addingTimeInterval(2 * 60 * 60))
        #expect(vm.checkpoints.count == 1)
        #expect(vm.checkpoints[0].name == "")
        #expect(vm.checkpoints[0].startTime == now.addingTimeInterval(90 * 60))
        #expect(vm.canRemoveCheckpoints == false)
        #expect(vm.shareURL == nil)
        #expect(vm.errorMessage == nil)
    }

    @Test("checkpoint editor supports add update delete and move")
    func checkpointEditing() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let vm = CreateSharedEventViewModel(now: { now })

        vm.updateCheckpoint(id: vm.checkpoints[0].id, name: "Shoes")
        vm.addCheckpoint()
        let secondID = vm.checkpoints[1].id
        vm.updateCheckpoint(id: secondID, name: "Leave")
        vm.updateCheckpoint(id: secondID, startTime: now.addingTimeInterval(115 * 60))

        #expect(vm.canRemoveCheckpoints == true)
        #expect(vm.checkpoints.map(\.name) == ["Shoes", "Leave"])
        #expect(vm.checkpoints[1].startTime == now.addingTimeInterval(115 * 60))

        vm.moveCheckpoint(fromOffsets: IndexSet(integer: 1), toOffset: 0)
        #expect(vm.checkpoints.map(\.name) == ["Leave", "Shoes"])

        vm.removeCheckpoint(id: secondID)
        #expect(vm.checkpoints.count == 1)
        #expect(vm.checkpoints[0].name == "Shoes")

        vm.removeCheckpoint(id: vm.checkpoints[0].id)
        #expect(vm.checkpoints.count == 1)
    }

    @Test("submit maps state into creation request and exposes share link")
    func submitCreatesSharedEventAndShareLink() async {
        let eventID = UUID()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let service = MockSharedEventCreator(
            result: .fixture(sharedEventID: eventID, inviteToken: "raw-token")
        )
        let vm = CreateSharedEventViewModel(
            creationService: service,
            inviteLinkBuilder: GroupPlanInviteLinkBuilder(baseURL: URL(string: "https://example.com")!),
            now: { now }
        )
        vm.eventName = "  Dinner  "
        vm.hostDisplayName = "  Ben  "
        vm.arrivalTime = now.addingTimeInterval(2 * 60 * 60)
        vm.location = "  123 Main  "
        vm.latitude = 12.5
        vm.longitude = -30.25
        vm.updateCheckpoint(id: vm.checkpoints[0].id, name: "Get dressed")
        vm.updateCheckpoint(id: vm.checkpoints[0].id, startTime: now.addingTimeInterval(70 * 60))
        vm.addCheckpoint()
        vm.updateCheckpoint(id: vm.checkpoints[1].id, name: "Leave")
        vm.updateCheckpoint(id: vm.checkpoints[1].id, startTime: now.addingTimeInterval(100 * 60))

        await vm.submit()

        #expect(vm.isSaving == false)
        #expect(vm.errorMessage == nil)
        #expect(vm.createdEventID == eventID)
        #expect(vm.inviteToken == "raw-token")
        #expect(vm.shareURL?.absoluteString == "https://example.com/invite/raw-token")
        #expect(vm.creationResult?.event.id == eventID)

        let request = await service.requests.first
        #expect(request?.name == "  Dinner  ")
        #expect(request?.hostDisplayName == "  Ben  ")
        #expect(request?.arrivalTime == now.addingTimeInterval(2 * 60 * 60))
        #expect(request?.location == "  123 Main  ")
        #expect(request?.latitude == 12.5)
        #expect(request?.longitude == -30.25)
        #expect(request?.checkpoints == [
            SharedEventCheckpointInput(name: "Get dressed", startTime: now.addingTimeInterval(70 * 60)),
            SharedEventCheckpointInput(name: "Leave", startTime: now.addingTimeInterval(100 * 60)),
        ])
    }

    @Test("blank optional location is sent as nil")
    func blankLocationMapsToNil() async {
        let service = MockSharedEventCreator()
        let vm = CreateSharedEventViewModel(creationService: service)
        vm.eventName = "Dinner"
        vm.hostDisplayName = "Ben"
        vm.location = "   "
        vm.updateCheckpoint(id: vm.checkpoints[0].id, name: "Leave")

        await vm.submit()

        #expect(await service.requests.first?.location == nil)
    }

    @Test("creation validation errors become user facing messages")
    func validationErrorsBecomeMessages() async {
        let service = MockSharedEventCreator(error: SharedEventCreationError.blankEventName)
        let vm = CreateSharedEventViewModel(creationService: service)
        vm.eventName = ""
        vm.hostDisplayName = "Ben"
        vm.updateCheckpoint(id: vm.checkpoints[0].id, name: "Leave")

        await vm.submit()

        #expect(vm.isSaving == false)
        #expect(vm.shareURL == nil)
        #expect(vm.errorMessage == "Event name is required.")
    }

    @Test("unknown creation errors become retry message")
    func unknownErrorsBecomeRetryMessage() async {
        let service = MockSharedEventCreator(error: URLError(.notConnectedToInternet))
        let vm = CreateSharedEventViewModel(creationService: service)
        vm.eventName = "Dinner"
        vm.hostDisplayName = "Ben"
        vm.updateCheckpoint(id: vm.checkpoints[0].id, name: "Leave")

        await vm.submit()

        #expect(vm.errorMessage == "Couldn't create the shared event. Check your connection and try again.")
    }

    @Test("invite link failures are surfaced without losing token")
    func inviteLinkFailure() async {
        let service = MockSharedEventCreator(result: .fixture(inviteToken: "   "))
        let vm = CreateSharedEventViewModel(
            creationService: service,
            inviteLinkBuilder: GroupPlanInviteLinkBuilder(baseURL: URL(string: "https://example.com")!)
        )
        vm.eventName = "Dinner"
        vm.hostDisplayName = "Ben"
        vm.updateCheckpoint(id: vm.checkpoints[0].id, name: "Leave")

        await vm.submit()

        #expect(vm.inviteToken == "   ")
        #expect(vm.shareURL == nil)
        #expect(vm.errorMessage == "The invite link could not be created. Try again.")
    }

    @Test("second submit is ignored while save is already running")
    func duplicateSubmitIgnored() async {
        let service = BlockingSharedEventCreator()
        let vm = CreateSharedEventViewModel(creationService: service)
        vm.eventName = "Dinner"
        vm.hostDisplayName = "Ben"
        vm.updateCheckpoint(id: vm.checkpoints[0].id, name: "Leave")

        async let first: SharedEventCreationResult? = vm.submit()
        while await service.requests.isEmpty {
            await Task.yield()
        }
        await vm.submit()
        await service.finish(with: .fixture())
        _ = await first

        #expect(await service.requests.count == 1)
        #expect(vm.shareURL?.absoluteString == "https://getready.app/invite/invite-token")
    }
}

private actor MockSharedEventCreator: SharedEventCreating {
    private let result: SharedEventCreationResult
    private let error: (any Error)?
    private(set) var requests: [SharedEventCreationRequest] = []

    init(
        result: SharedEventCreationResult = .fixture(),
        error: (any Error)? = nil
    ) {
        self.result = result
        self.error = error
    }

    func createSharedEvent(_ request: SharedEventCreationRequest) async throws -> SharedEventCreationResult {
        requests.append(request)
        if let error {
            throw error
        }
        return result
    }
}

private actor BlockingSharedEventCreator: SharedEventCreating {
    private(set) var requests: [SharedEventCreationRequest] = []
    private var continuation: CheckedContinuation<SharedEventCreationResult, Never>?

    func createSharedEvent(_ request: SharedEventCreationRequest) async -> SharedEventCreationResult {
        requests.append(request)
        return await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
    }

    func finish(with result: SharedEventCreationResult) {
        continuation?.resume(returning: result)
        continuation = nil
    }
}

private extension SharedEventCreationResult {
    static func fixture(
        sharedEventID: UUID = UUID(),
        inviteToken: String = "invite-token"
    ) -> SharedEventCreationResult {
        SharedEventCreationResult(
            event: CreatedSharedEvent(
                id: sharedEventID,
                hostUserID: "host-user",
                name: "Dinner",
                arrivalTime: Date(timeIntervalSince1970: 1_800_000_000),
                location: "123 Main",
                latitude: nil,
                longitude: nil,
                timelineRevision: 1
            ),
            checkpoints: [
                CreatedSharedCheckpoint(
                    id: UUID(),
                    sharedEventID: sharedEventID,
                    name: "Leave",
                    startTime: Date(timeIntervalSince1970: 1_800_000_000 - 900),
                    position: 0
                )
            ],
            hostParticipant: GroupPlanParticipant(
                id: UUID(),
                sharedEventID: sharedEventID,
                userID: "host-user",
                displayName: "Ben",
                role: .host,
                sharingTier: .full,
                status: .notStarted,
                etaArrivalTime: nil,
                etaUpdatedAt: nil,
                lastSeenTimelineRevision: nil,
                lastSeenAt: nil,
                joinedAt: Date(timeIntervalSince1970: 1_800_000_000 - 1_800)
            ),
            inviteID: UUID(),
            inviteToken: inviteToken
        )
    }
}
