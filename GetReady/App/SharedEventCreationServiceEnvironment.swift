import SwiftUI

extension EnvironmentValues {
    @Entry var sharedEventCreationService: any SharedEventCreating = UnavailableSharedEventCreator()
}

struct UnavailableSharedEventCreator: SharedEventCreating {
    func createSharedEvent(_ request: SharedEventCreationRequest) async throws -> SharedEventCreationResult {
        throw URLError(.unsupportedURL)
    }
}
