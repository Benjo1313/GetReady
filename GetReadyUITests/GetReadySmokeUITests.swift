import XCTest

final class GetReadySmokeUITests: GetReadyUITestCase {
    func test_personalOnlyOnboardingHidesGroupPlanSignIn() {
        let app = launchOnboardingSmokeTestApp()

        XCTAssertTrue(app.staticTexts["Be ready, right on time."].waitForExistence(timeout: 5))
        app.buttons["Let's go"].tap()

        XCTAssertFalse(app.buttons["onboarding.googleSignInButton"].exists)
        XCTAssertFalse(app.buttons["onboarding.continueAsGuestButton"].exists)

        XCTAssertTrue(app.buttons["Not now"].waitForExistence(timeout: 5))
        app.buttons["Not now"].tap()

        XCTAssertTrue(app.buttons["Not now"].waitForExistence(timeout: 5))
        app.buttons["Not now"].tap()

        XCTAssertTrue(app.navigationBars["GetReady"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Ready when you are"].exists)
    }

    func test_seededEventAppearsOnHomeScreen() {
        let app = launchSmokeTestApp()

        XCTAssertTrue(app.staticTexts["Ready when you are"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["UI Test Event"].waitForExistence(timeout: 5))
    }

    func test_settingsShowsNativeAlarmsAndDiagnostics() {
        let app = launchSmokeTestApp()

        let settingsButton = app.buttons["home.settingsButton"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
        settingsButton.tap()

        let settingsNavigationBar = app.navigationBars["Settings"]
        XCTAssertTrue(settingsNavigationBar.waitForExistence(timeout: 5))
        let settingsScrollView = app.scrollViews.firstMatch
        XCTAssertTrue(settingsScrollView.waitForExistence(timeout: 5))

        let nativeAlarmsSection = app.staticTexts["Native Alarms"]
        XCTAssertTrue(findElement(nativeAlarmsSection, in: settingsScrollView))

        let alarmDiagnosticsSection = app.staticTexts["Alarm Diagnostics"]
        XCTAssertTrue(findElement(alarmDiagnosticsSection, in: settingsScrollView))
    }

    func test_addButtonOpensPersonalEventFlowWithoutGroupPlanChoice() {
        let app = launchSmokeTestApp()

        let addButton = app.buttons["home.addButton"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 5))
        addButton.tap()

        XCTAssertTrue(app.staticTexts["Choose your starting point"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["createEvent.template.Going Out"].exists)
        XCTAssertTrue(app.buttons["createEvent.startFromScratchButton"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Shared Event"].exists)
    }

    func test_seededEventOpensBrandedActiveTimeline() {
        let app = launchSmokeTestApp()

        let event = app.staticTexts["UI Test Event"]
        XCTAssertTrue(event.waitForExistence(timeout: 5))
        event.tap()

        XCTAssertTrue(app.otherElements["activeEvent.currentCard"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Up next"].exists)
    }

    func test_customTemplateEditorUsesBrandedTaskCards() {
        let app = launchSmokeTestApp()

        app.buttons["home.addButton"].tap()
        let createTemplate = app.buttons["createEvent.createCustomTemplateButton"]
        XCTAssertTrue(createTemplate.waitForExistence(timeout: 5))
        createTemplate.tap()

        XCTAssertTrue(app.navigationBars["Custom Template"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.scrollViews.firstMatch.exists)
        XCTAssertTrue(app.otherElements["templateEditor.designCard"].exists)
    }

    func test_templateQuestionnaireAdvancesToBrandedTaskReview() {
        let app = launchSmokeTestApp()

        app.buttons["home.addButton"].tap()
        app.buttons["createEvent.template.Going Out"].tap()

        XCTAssertTrue(app.staticTexts["Plan your arrival"].waitForExistence(timeout: 5))
        app.buttons["createEvent.detailsNextButton"].tap()

        XCTAssertTrue(app.staticTexts["A few quick details"].waitForExistence(timeout: 5))
        let questionnaire = app.scrollViews.firstMatch
        tap(app.buttons["Yes, full shower"], in: questionnaire)
        tap(app.buttons["Styled"], in: questionnaire)
        tap(app.buttons["Light / natural"], in: questionnaire)
        tap(app.buttons["Driving"], in: questionnaire)

        let buildSchedule = app.buttons["Build My Schedule"]
        XCTAssertEqual(buildSchedule.value as? String, "4 of 4 answered")
        XCTAssertTrue(buildSchedule.isEnabled)
        buildSchedule.tap()

        XCTAssertTrue(app.navigationBars["Review Tasks"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Create Event"].exists)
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

    private func tap(_ element: XCUIElement, in scrollView: XCUIElement, maxSwipes: Int = 6) {
        for _ in 0..<maxSwipes where !element.isHittable {
            scrollView.swipeUp()
        }
        XCTAssertTrue(element.isHittable)
        element.tap()
    }
}
