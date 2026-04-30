import XCTest

class GetReadyUITestCase: XCTestCase {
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
}
