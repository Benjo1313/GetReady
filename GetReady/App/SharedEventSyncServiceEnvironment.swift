import SwiftData
import SwiftUI

extension EnvironmentValues {
    @Entry var sharedEventSyncService: any SharedEventSyncing = UnavailableSharedEventSyncService()
}

struct UnavailableSharedEventSyncService: SharedEventSyncing {
    @MainActor
    func syncVisibleSharedEvents(in modelContext: ModelContext) async throws {
        throw URLError(.unsupportedURL)
    }
}
