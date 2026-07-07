import SwiftUI

extension EnvironmentValues {
    @Entry var groupPlanPushRegistrationService: any GroupPlanPushRegistering = UnavailableGroupPlanPushRegistrationService()
}

struct UnavailableGroupPlanPushRegistrationService: GroupPlanPushRegistering {
    func registerDeviceToken(_ deviceToken: Data) async throws {
        throw URLError(.unsupportedURL)
    }
}
