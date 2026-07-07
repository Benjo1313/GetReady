import Testing
@testable import GetReady

@Suite("UITestLaunchOptions")
struct UITestLaunchOptionsTests {
    @Test("parses smoke-test flags from launch arguments")
    func parsesFlags() {
        let options = UITestLaunchOptions(arguments: [
            "GetReady",
            "UITests.BypassOnboarding=1",
            "UITests.ResetData=1",
            "UITests.SeedShortEvent=1",
            "UITests.MockSharedEventCreation=1",
            "UITests.MockInviteAcceptance=1",
            "UITests.InviteURL=https://getready.app/invite/raw-token",
        ])

        #expect(options.bypassOnboarding == true)
        #expect(options.resetData == true)
        #expect(options.seedShortEvent == true)
        #expect(options.mockSharedEventCreation == true)
        #expect(options.mockInviteAcceptance == true)
        #expect(options.inviteURL?.absoluteString == "https://getready.app/invite/raw-token")
        #expect(options.isEnabled == true)
    }

    @Test("defaults to disabled when no UI-test flags are present")
    func defaultsToDisabled() {
        let options = UITestLaunchOptions(arguments: ["GetReady"])

        #expect(options.bypassOnboarding == false)
        #expect(options.resetData == false)
        #expect(options.seedShortEvent == false)
        #expect(options.mockSharedEventCreation == false)
        #expect(options.mockInviteAcceptance == false)
        #expect(options.inviteURL == nil)
        #expect(options.isEnabled == false)
    }
}
