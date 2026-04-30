import XCTest

final class GetReadySmokeUITests: GetReadyUITestCase {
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
