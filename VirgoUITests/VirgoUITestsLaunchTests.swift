//
//  VirgoUITestsLaunchTests.swift
//  VirgoUITests
//
//  Created by Chan Wai Chan on 29/6/2025.
//

import XCTest

final class VirgoUITestsLaunchTests: XCTestCase {

    private var app: XCUIApplication!

    override class var runsForEachTargetApplicationUIConfiguration: Bool {
        true
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
        installSystemDialogHandlers()
        dismissSetupAssistantIfPresent()

        // Add custom launch argument to distinguish UI tests from unit tests
        // ContentView.isUITesting checks for this argument
        app = XCUIApplication()
        app.launchArguments.append("-UITesting")
    }

    @MainActor
    func testLaunch() throws {
        app.launch()
        dismissSetupAssistantIfPresent(returningTo: app)

        // Wait for app to fully launch. The hero wordmark sticker combines
        // its children into ONE accessibility element (label "VIRGO",
        // identifier "logoText"): it surfaces as a StaticText on iPad but
        // NOT on macOS (CI 2026-12-15), so query the preserved `logoText`
        // identifier across element types (same pattern as
        // testMainMenuNavigation) with the static text as a fallback.
        XCTAssertNotNil(
            waitForFirstExisting(
                [
                    app.descendants(matching: .any)["logoText"],
                    app.staticTexts["VIRGO"]
                ],
                timeout: 10
            ),
            "Launch should reach the VIRGO wordmark"
        )

        // Insert steps here to perform after app launch but before taking a screenshot,
        // such as logging into a test account or navigating somewhere in the app

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Launch Screen"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
