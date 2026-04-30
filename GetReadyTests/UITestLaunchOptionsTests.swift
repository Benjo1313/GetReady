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
        ])

        #expect(options.bypassOnboarding == true)
        #expect(options.resetData == true)
        #expect(options.seedShortEvent == true)
        #expect(options.isEnabled == true)
    }

    @Test("defaults to disabled when no UI-test flags are present")
    func defaultsToDisabled() {
        let options = UITestLaunchOptions(arguments: ["GetReady"])

        #expect(options.bypassOnboarding == false)
        #expect(options.resetData == false)
        #expect(options.seedShortEvent == false)
        #expect(options.isEnabled == false)
    }
}
