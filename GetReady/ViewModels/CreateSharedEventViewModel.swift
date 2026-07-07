import Foundation
import Observation

enum GroupPlanInviteLinkError: Error, Equatable, LocalizedError {
    case blankToken

    var errorDescription: String? {
        switch self {
        case .blankToken:
            "The invite link could not be created. Try again."
        }
    }
}

protocol GroupPlanInviteLinkBuilding: Sendable {
    func makeInviteURL(token: String) throws -> URL
}

struct GroupPlanInviteLinkBuilder: GroupPlanInviteLinkBuilding {
    let baseURL: URL

    init(baseURL: URL = URL(string: "https://getready.app")!) {
        self.baseURL = baseURL
    }

    func makeInviteURL(token: String) throws -> URL {
        let trimmedToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedToken.isEmpty else {
            throw GroupPlanInviteLinkError.blankToken
        }

        return baseURL
            .appendingPathComponent("invite", isDirectory: true)
            .appendingPathComponent(trimmedToken, isDirectory: false)
    }
}

@Observable
@MainActor
final class CreateSharedEventViewModel {
    struct CheckpointDraft: Identifiable, Equatable {
        let id: UUID
        var name: String
        var startTime: Date

        init(id: UUID = UUID(), name: String = "", startTime: Date) {
            self.id = id
            self.name = name
            self.startTime = startTime
        }
    }

    var eventName: String = ""
    var hostDisplayName: String = ""
    var arrivalTime: Date
    var location: String = ""
    var latitude: Double?
    var longitude: Double?
    var checkpoints: [CheckpointDraft]
    var isSaving: Bool = false
    var errorMessage: String?
    private(set) var createdEventID: UUID?
    private(set) var inviteToken: String?
    private(set) var shareURL: URL?
    private(set) var creationResult: SharedEventCreationResult?

    @ObservationIgnored private let creationService: any SharedEventCreating
    @ObservationIgnored private let inviteLinkBuilder: any GroupPlanInviteLinkBuilding

    init(
        creationService: any SharedEventCreating = UnavailableSharedEventCreator(),
        inviteLinkBuilder: any GroupPlanInviteLinkBuilding = GroupPlanInviteLinkBuilder(),
        now: () -> Date = Date.init
    ) {
        let initialDate = now()
        self.creationService = creationService
        self.inviteLinkBuilder = inviteLinkBuilder
        self.arrivalTime = initialDate.addingTimeInterval(2 * 60 * 60)
        self.checkpoints = [
            CheckpointDraft(startTime: initialDate.addingTimeInterval(90 * 60))
        ]
    }

    var canRemoveCheckpoints: Bool {
        checkpoints.count > 1
    }

    func addCheckpoint() {
        let lastStartTime = checkpoints.last?.startTime ?? arrivalTime.addingTimeInterval(-30 * 60)
        let nextStartTime = min(lastStartTime.addingTimeInterval(15 * 60), arrivalTime)
        checkpoints.append(CheckpointDraft(startTime: nextStartTime))
    }

    func updateCheckpoint(id: UUID, name: String) {
        guard let index = checkpoints.firstIndex(where: { $0.id == id }) else { return }
        checkpoints[index].name = name
    }

    func updateCheckpoint(id: UUID, startTime: Date) {
        guard let index = checkpoints.firstIndex(where: { $0.id == id }) else { return }
        checkpoints[index].startTime = startTime
    }

    func removeCheckpoint(id: UUID) {
        guard checkpoints.count > 1 else { return }
        checkpoints.removeAll { $0.id == id }
    }

    func moveCheckpoint(fromOffsets offsets: IndexSet, toOffset destination: Int) {
        guard !offsets.isEmpty else { return }

        let sortedOffsets = offsets.sorted()
        let movingItems = sortedOffsets.map { checkpoints[$0] }
        var remainingItems = checkpoints.enumerated()
            .filter { !offsets.contains($0.offset) }
            .map(\.element)
        let priorMovedItemCount = sortedOffsets.filter { $0 < destination }.count
        let adjustedDestination = max(0, min(destination - priorMovedItemCount, remainingItems.count))
        remainingItems.insert(contentsOf: movingItems, at: adjustedDestination)
        checkpoints = remainingItems
    }

    @discardableResult
    func submit() async -> SharedEventCreationResult? {
        guard !isSaving else { return nil }

        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        do {
            let result = try await creationService.createSharedEvent(makeRequest())
            createdEventID = result.event.id
            inviteToken = result.inviteToken
            creationResult = result
            shareURL = try inviteLinkBuilder.makeInviteURL(token: result.inviteToken)
            return result
        } catch let error as SharedEventCreationError {
            errorMessage = error.errorDescription
            shareURL = nil
        } catch let error as GroupPlanInviteLinkError {
            errorMessage = error.errorDescription
            shareURL = nil
        } catch {
            errorMessage = "Couldn't create the shared event. Check your connection and try again."
            shareURL = nil
        }

        return nil
    }
}

private extension CreateSharedEventViewModel {
    func makeRequest() -> SharedEventCreationRequest {
        let trimmedLocation = location.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasLocation = !trimmedLocation.isEmpty
        return SharedEventCreationRequest(
            name: eventName,
            hostDisplayName: hostDisplayName,
            arrivalTime: arrivalTime,
            location: hasLocation ? location : nil,
            latitude: hasLocation ? latitude : nil,
            longitude: hasLocation ? longitude : nil,
            checkpoints: checkpoints.map {
                SharedEventCheckpointInput(name: $0.name, startTime: $0.startTime)
            }
        )
    }
}
