import Foundation

struct UITestLaunchOptions: Equatable, Sendable {
    let bypassOnboarding: Bool
    let resetData: Bool
    let seedShortEvent: Bool
    let mockSharedEventCreation: Bool
    let mockInviteAcceptance: Bool
    let inviteURL: URL?

    init(arguments: [String] = ProcessInfo.processInfo.arguments) {
        bypassOnboarding = arguments.contains("UITests.BypassOnboarding=1")
        resetData = arguments.contains("UITests.ResetData=1")
        seedShortEvent = arguments.contains("UITests.SeedShortEvent=1")
        mockSharedEventCreation = arguments.contains("UITests.MockSharedEventCreation=1")
        mockInviteAcceptance = arguments.contains("UITests.MockInviteAcceptance=1")
        inviteURL = arguments
            .first { $0.hasPrefix("UITests.InviteURL=") }
            .flatMap { URL(string: String($0.dropFirst("UITests.InviteURL=".count))) }
    }

    var isEnabled: Bool {
        bypassOnboarding || resetData || seedShortEvent || mockSharedEventCreation || mockInviteAcceptance || inviteURL != nil
    }
}
