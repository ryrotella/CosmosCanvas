import XCTest

final class CanvasAiUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
    }

    override func tearDownWithError() throws {
        app = nil
    }

    // MARK: - Snapshot Helper

    /// Takes a named screenshot and attaches it to the test report with `keepAlways` lifetime.
    /// Visible in Xcode > Report Navigator > Test Results as inline thumbnails.
    func snapshot(_ name: String) {
        let screenshot = app.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // MARK: - Tests

    func testLaunchAndEmptyState() {
        let emptyCard = app.otherElements["emptyStateCard"]
        XCTAssertTrue(emptyCard.waitForExistence(timeout: 5), "Empty state card should be visible on launch")
        snapshot("Launch - Empty State")
    }

    func testOnboardingDismissal() {
        let onboarding = app.otherElements["onboardingView"]
        XCTAssertTrue(onboarding.waitForExistence(timeout: 5), "Onboarding should appear on first launch")
        snapshot("Onboarding - Visible")

        let gotIt = app.buttons["gotItButton"]
        XCTAssertTrue(gotIt.exists, "Got it button should be visible")
        gotIt.click()

        XCTAssertTrue(onboarding.waitForNonExistence(timeout: 3), "Onboarding should disappear after tapping Got it")
        snapshot("Onboarding - Dismissed")
    }

    func testPromptBarExpandsAndCollapses() {
        let promptCircle = app.otherElements["promptCircle"]
        XCTAssertTrue(promptCircle.waitForExistence(timeout: 5), "Prompt circle should be visible")

        promptCircle.click()

        let textField = app.textFields["promptTextField"]
        XCTAssertTrue(textField.waitForExistence(timeout: 3), "Text field should appear after expanding prompt bar")
        snapshot("Prompt Bar - Expanded")

        // Press Escape to collapse
        app.typeKey(XCUIKeyboardKey.escape, modifierFlags: [])

        XCTAssertTrue(textField.waitForNonExistence(timeout: 3), "Text field should disappear after pressing Escape")
        snapshot("Prompt Bar - Collapsed")
    }

    func testZoomIndicatorVisible() {
        let zoom = app.staticTexts["zoomIndicator"]
        XCTAssertTrue(zoom.waitForExistence(timeout: 5), "Zoom indicator should be visible")
        XCTAssertEqual(zoom.label, "100%", "Zoom should start at 100%")
        snapshot("Zoom Indicator - 100%")
    }
}
