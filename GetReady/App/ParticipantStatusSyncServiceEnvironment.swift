import SwiftData
import SwiftUI

extension EnvironmentValues {
    @Entry var participantStatusSyncService: any ParticipantStatusSyncing = UnavailableParticipantStatusSyncService()
}

struct UnavailableParticipantStatusSyncService: ParticipantStatusSyncing {
    @MainActor
    func syncParticipantState(for sharedEventID: UUID, in modelContext: ModelContext) async throws {
        throw URLError(.unsupportedURL)
    }

    @MainActor
    func syncLocalParticipantStates(in modelContext: ModelContext) async throws {
        throw URLError(.unsupportedURL)
    }
}
