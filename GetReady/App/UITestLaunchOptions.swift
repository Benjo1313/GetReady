import Foundation

struct UITestLaunchOptions: Equatable, Sendable {
    let bypassOnboarding: Bool
    let resetData: Bool
    let seedShortEvent: Bool

    init(arguments: [String] = ProcessInfo.processInfo.arguments) {
        bypassOnboarding = arguments.contains("UITests.BypassOnboarding=1")
        resetData = arguments.contains("UITests.ResetData=1")
        seedShortEvent = arguments.contains("UITests.SeedShortEvent=1")
    }

    var isEnabled: Bool {
        bypassOnboarding || resetData || seedShortEvent
    }
}
