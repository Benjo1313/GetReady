import SwiftData

protocol SharedEventSyncing {
    @MainActor
    func syncVisibleSharedEvents(in modelContext: ModelContext) async throws
}

struct SharedEventSyncService: SharedEventSyncing {
    private let databaseClient: any SupabaseDatabaseClient
    private let localStore: SharedEventLocalStore

    init(
        databaseClient: any SupabaseDatabaseClient,
        localStore: SharedEventLocalStore = SharedEventLocalStore()
    ) {
        self.databaseClient = databaseClient
        self.localStore = localStore
    }

    @MainActor
    func syncVisibleSharedEvents(in modelContext: ModelContext) async throws {
        let snapshots = try await databaseClient.fetchSharedEventSnapshots()
        try localStore.replaceSharedEventSnapshots(snapshots, in: modelContext)
    }
}
