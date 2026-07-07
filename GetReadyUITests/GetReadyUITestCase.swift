import XCTest

@MainActor
class GetReadyUITestCase: XCTestCase {
    func launchOnboardingSmokeTestApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "UITests.ResetData=1",
        ]
        app.launch()
        return app
    }

    func launchSmokeTestApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "UITests.BypassOnboarding=1",
            "UITests.ResetData=1",
            "UITests.SeedShortEvent=1",
        ]
        app.launch()
        return app
    }

    func launchGroupPlanSmokeTestApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "UITests.BypassOnboarding=1",
            "UITests.ResetData=1",
            "UITests.MockSharedEventCreation=1",
        ]
        app.launch()
        return app
    }

    func launchGroupInviteSmokeTestApp(inviteURL: String = "https://getready.app/invite/ui-test-invite-token") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "UITests.BypassOnboarding=1",
            "UITests.ResetData=1",
            "UITests.MockInviteAcceptance=1",
            "UITests.InviteURL=\(inviteURL)",
        ]
        app.launch()
        return app
    }
}
