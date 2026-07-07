import XCTest

final class GetReadySmokeUITests: GetReadyUITestCase {
    func test_personalOnlyOnboardingHidesGroupPlanSignIn() {
        let app = launchOnboardingSmokeTestApp()

        XCTAssertTrue(app.staticTexts["Welcome to GetReady"].waitForExistence(timeout: 5))
        app.buttons["Next"].tap()

        XCTAssertFalse(app.buttons["onboarding.googleSignInButton"].exists)
        XCTAssertFalse(app.buttons["onboarding.continueAsGuestButton"].exists)

        XCTAssertTrue(app.buttons["Skip for Now"].waitForExistence(timeout: 5))
        app.buttons["Skip for Now"].tap()

        XCTAssertTrue(app.buttons["Skip for Now"].waitForExistence(timeout: 5))
        app.buttons["Skip for Now"].tap()

        XCTAssertTrue(app.buttons["Get Started"].waitForExistence(timeout: 5))
        app.buttons["Get Started"].tap()

        XCTAssertTrue(app.navigationBars["GetReady"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["No Events"].exists)
    }

    func test_seededEventAppearsOnHomeScreen() {
        let app = launchSmokeTestApp()

        XCTAssertTrue(app.staticTexts["UI Test Event"].waitForExistence(timeout: 5))
    }

    func test_settingsShowsNativeAlarmsAndDiagnostics() {
        let app = launchSmokeTestApp()

        let settingsButton = app.buttons["home.settingsButton"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
        settingsButton.tap()

        let settingsNavigationBar = app.navigationBars["Settings"]
        XCTAssertTrue(settingsNavigationBar.waitForExistence(timeout: 5))
        let settingsCollectionView = app.collectionViews.firstMatch
        XCTAssertTrue(settingsCollectionView.waitForExistence(timeout: 5))

        let nativeAlarmsSection = app.staticTexts["Native Alarms"]
        XCTAssertTrue(findElement(nativeAlarmsSection, in: settingsCollectionView))

        let alarmDiagnosticsSection = app.staticTexts["Alarm Diagnostics"]
        XCTAssertTrue(findElement(alarmDiagnosticsSection, in: settingsCollectionView))
    }

    func test_addButtonOpensPersonalEventFlowWithoutGroupPlanChoice() {
        let app = launchSmokeTestApp()

        let addButton = app.buttons["home.addButton"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 5))
        addButton.tap()

        XCTAssertTrue(app.buttons["createEvent.startFromScratchButton"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Shared Event"].exists)
    }

    func test_groupInviteLaunchURLDoesNotPresentInviteUIWhenGroupPlansDisabled() {
        let app = launchGroupInviteSmokeTestApp()

        XCTAssertTrue(app.navigationBars["GetReady"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["inviteAccept.preview"].exists)
        XCTAssertFalse(app.staticTexts["Invite Dinner"].exists)
    }

    private func findElement(_ element: XCUIElement, in scrollView: XCUIElement, maxSwipes: Int = 4) -> Bool {
        if element.exists {
            return true
        }

        for _ in 0..<maxSwipes {
            scrollView.swipeUp()
            if element.exists {
                return true
            }
        }

        return false
    }
}
