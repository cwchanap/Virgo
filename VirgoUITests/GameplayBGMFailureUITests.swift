//
//  GameplayBGMFailureUITests.swift
//  VirgoUITests
//

import XCTest

final class GameplayBGMFailureUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        installSystemDialogHandlers()
        dismissSetupAssistantIfPresent()

        app = XCUIApplication()
        app.launchArguments.append("-UITesting")
        app.launchArguments.append("-ResetState")
        app.launchArguments.append("-UITestingBGMFailure")
        app.launch()
        activateLaunchedAppWindow(in: app)
        dismissSetupAssistantIfPresent(returningTo: app)
    }

    override func tearDownWithError() throws {
        app?.terminate()
    }

    @MainActor
    func testGameplayPresentsBGMFailureAlert() throws {
        // BEFORE starting: the shell and dock exist, with Songs selected.
        try openSongsView(in: app)
        _ = try requireDock(in: app)
        requireExactlyOneSelectedDock("dock.songs", in: app)

        try openGameplay(in: app)

        let alertBar = app.descendants(matching: .any)["gameplayBGMAlertBar"].firstMatch
        XCTAssertTrue(
            alertBar.waitForExistence(timeout: 10),
            "Expected the inline BGM failure alert bar. Snapshot: \(app.debugDescription)"
        )
        XCTAssertFalse(
            app.alerts.firstMatch.exists,
            "BGM failure must be shown inline, not as a system alert"
        )

        assertAccessibleText(
            containing: "Background music unavailable.",
            in: alertBar,
            failureMessage: "The BGM failure alert bar title should be visible"
        )
        assertAccessibleText(
            containing: "UI test injected failure",
            in: alertBar,
            failureMessage: "The injected BGM failure should be visible in the alert bar"
        )
        assertAccessibleText(
            containing: "Playing with the metronome only.",
            in: alertBar,
            failureMessage: "The metronome-only fallback should be visible in the alert bar"
        )

        let dismissButton = alertBar.buttons
            .matching(NSPredicate(format: "label == %@", "Dismiss"))
            .firstMatch
        XCTAssertTrue(
            dismissButton.waitForExistence(timeout: 5),
            "The BGM failure alert bar should expose a Dismiss button"
        )
        dismissButton.click()
        XCTAssertTrue(
            alertBar.waitForNonExistence(timeout: 5),
            "The BGM failure alert bar should disappear after tapping Dismiss"
        )

        try verifyFailurePathThroughResults()
    }

    /// After the BGM-failure alert bar: gameplay stays mounted in exactly one
    /// window with NO shell/dock (counted directly, never inferred from a
    /// missing system tab bar), playback reaches session results through
    /// the existing completion path, shortcuts stay inert throughout, and
    /// dismissing results returns exactly one shell.
    private func verifyFailurePathThroughResults() throws {
        #if os(macOS)
        let gameplayWindows = app.windows.containing(.any, identifier: "gameplayRoot")
        XCTAssertEqual(
            gameplayWindows.count,
            1,
            "Gameplay should be mounted in exactly one Virgo window on macOS after dismissing the BGM alert bar"
        )
        let gameplayRoot = gameplayWindows.firstMatch.descendants(matching: .any)["gameplayRoot"]
        XCTAssertTrue(
            gameplayRoot.waitForExistence(timeout: 5),
            "Gameplay should remain mounted after dismissing the BGM alert bar"
        )
        #else
        XCTAssertTrue(
            app.descendants(matching: .any)["gameplayRoot"].waitForExistence(timeout: 5),
            "Gameplay should remain mounted after dismissing the BGM alert bar"
        )
        #endif
        requireNoShellOrDock(in: app, timeout: 5)

        // Require an OBSERVED playing state first (startGameplayPlayback
        // asserts the Pause label), and prove absence + shortcut
        // inertness during active playback BEFORE results can appear.
        // No Done-presence branch: skipping the playing check when
        // results happen to be present would let this pass without any
        // during-playback assertion.
        _ = try startGameplayPlayback(in: app)
        requireSingleGameplayWindow(in: app)
        requireNoShellOrDock(in: app, timeout: 5)
        #if os(macOS)
        pressShortcutAndRequireStillInGameplay(in: app)
        #endif
        // Race guard: the short chart may have completed during the
        // checks above — prove playback still active + results absent
        // before proceeding to the results wait.
        requirePlayingAndResultsAbsent(in: app)

        let doneButton = try requireSessionResultsDoneButton(in: app)
        requireNoShellOrDock(in: app, timeout: 5)
        #if os(macOS)
        pressShortcutAndRequireStillInGameplay(in: app)
        #endif
        XCTAssertTrue(
            doneButton.waitForExistence(timeout: 3),
            "Session results must survive the shortcut attempt"
        )
        doneButton.click()

        _ = try requireSongsContent(in: app, timeout: 10)
        XCTAssertTrue(
            waitForSingleShell(in: app, timeout: 5),
            "Exactly one shell should return after gameplay dismissal"
        )
        _ = try requireDock(in: app, timeout: 5)
    }

    private func assertAccessibleText(
        containing substring: String,
        in container: XCUIElement,
        failureMessage: String
    ) {
        let predicate = NSPredicate(
            format: "label CONTAINS[c] %@ OR value CONTAINS[c] %@",
            substring,
            substring
        )
        // Search strictly beneath the validated alert bar. An app-wide
        // fallback could find matching text elsewhere and produce a false
        // positive when another sheet or element is also present.
        let scopedText = container.descendants(matching: .any).matching(predicate).firstMatch
        XCTAssertTrue(scopedText.waitForExistence(timeout: 5), failureMessage)
    }
}
