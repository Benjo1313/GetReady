import Foundation
import SwiftUI

extension EnvironmentValues {
    @Entry var sharedEventRealtimeClient: any SupabaseRealtimeClient = UnavailableSupabaseRealtimeClient()
}

struct UnavailableSupabaseRealtimeClient: SupabaseRealtimeClient {
    func subscribeToSharedEvent(
        id sharedEventID: UUID,
        onChange: @Sendable @escaping (GroupPlanRealtimeEvent) async -> Void
    ) async throws -> any GroupPlanRealtimeSubscription {
        throw URLError(.unsupportedURL)
    }
}
