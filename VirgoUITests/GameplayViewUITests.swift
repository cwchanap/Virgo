//
//  GameplayViewUITests.swift
//  VirgoUITests
//
//  Created by Chan Wai Chan on 20/8/2025.
//

import XCTest

final class GameplayViewUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        installSystemDialogHandlers()
        dismissSetupAssistantIfPresent()

        // Add custom launch argument to distinguish UI tests from unit tests
        // ContentView.isUITesting checks for this argument
        app = XCUIApplication()
        app.launchArguments.append("-UITesting")
        app.launchArguments.append("-ResetState")
        app.launch()
        activateLaunchedAppWindow(in: app)
        dismissSetupAssistantIfPresent(returningTo: app)
    }

    override func tearDownWithError() throws {
        // Safely terminate app only if it was successfully initialized in setUpWithError
        app?.terminate()
    }

    @discardableResult
    private func requirePlaybackButton(timeout: TimeInterval = 3) throws -> XCUIElement {
        try requireGameplayPlayPauseControl(in: app, timeout: timeout)
    }

    @MainActor
    func testGameplayViewNavigation() throws {
        try openGameplay(in: app)

        // Test back navigation
        try tapBackFromGameplay(in: app)

        // Verify we're back on the songs list (Songs content, one shell)
        _ = try requireSongsContent(in: app, timeout: 10)
        XCTAssertTrue(
            waitForSingleShell(in: app, timeout: 5),
            "Exactly one shell should return after gameplay dismissal"
        )
    }

    @MainActor
    func testPlayAgainStartsANewRunFromResults() throws {
        try openSongsView(in: app)
        try openGameplay(in: app)
        _ = try startGameplayPlayback(in: app)
        _ = try requireSessionResultsDoneButton(in: app)
        // iPad UI tests still list hidden controls, but as disabled ones.
        let playPause = app.buttons["gameplayMainPlayPauseButton"]
        XCTAssertFalse(playPause.exists && playPause.isEnabled, "Gameplay must be out of reach under results")

        app.buttons["Play again"].click()

        _ = try requireControl(named: "Pause", in: app, timeout: 5)
        requirePlayingAndResultsAbsent(in: app)
        requireSingleGameplayWindow(in: app)
    }

    @MainActor
    func testGameplayOpensImportedSoukyuuFixture() throws {
        try openGameplay(
            in: app,
            songTitle: "蒼穹への翔歌",
            artist: "hapadona feat. Suno AI",
            difficulty: "Easy",
            timeout: 15
        )
    }

    @MainActor
    func testGameplayDoesNotRenderTabShellSimultaneously() throws {
        // BEFORE starting: the shell and dock exist, with Songs selected.
        try openSongsView(in: app)
        _ = try requireDock(in: app)
        requireExactlyOneSelectedDock("dock.songs", in: app)

        try openGameplay(in: app)
        requireSingleGameplayWindow(in: app)
        _ = try requireGameplayPlayPauseControl(in: app, timeout: 3)

        // START playback, then prove absence DURING active playback.
        _ = try startGameplayPlayback(in: app)
        requireSingleGameplayWindow(in: app)
        requireNoShellOrDock(in: app, timeout: 5)
        #if os(macOS)
        pressShortcutAndRequireStillInGameplay(in: app)
        #endif
        // Race guard: prove playback still active + results absent
        // before the results wait (short chart, slow host).
        requirePlayingAndResultsAbsent(in: app)

        // Deterministic completion: Thunder Beat Easy is 4 measures
        // (~7s at 140 BPM), so the existing completion path presents
        // session results without any gameplay-logic change. Prove
        // absence THROUGH results, with shortcuts still inert.
        let doneButton = try requireSessionResultsDoneButton(in: app)
        requireNoShellOrDock(in: app, timeout: 5)
        #if os(macOS)
        pressShortcutAndRequireStillInGameplay(in: app)
        #endif
        XCTAssertTrue(
            doneButton.waitForExistence(timeout: 3),
            "Session results must survive the shortcut attempt"
        )

        // Dismissing results (Done -> dismissGameplay) returns exactly
        // one shell — never two, never zero.
        doneButton.click()
        _ = try requireSongsContent(in: app, timeout: 10)
        XCTAssertTrue(
            waitForSingleShell(in: app, timeout: 5),
            "Exactly one shell should return after gameplay dismissal"
        )
        _ = try requireDock(in: app, timeout: 5)
    }

    @MainActor
    func testGameplayViewPlaybackControls() throws {
        try openGameplay(in: app)

        // 1. Tap Play on the hittable play/pause control.
        let playButton = try requirePlaybackButton()
        XCTAssertTrue(playButton.isHittable, "The play/pause control should be hittable while the session is paused")
        playButton.click()

        // 2. Verify the session is playing: the control exposes its Pause label.
        try requireControl(named: "Pause", in: app, timeout: 3)

        // 3. Restart the PLAYING session: restartPlayback re-starts when
        // playing, so the control must expose its Pause label again — a
        // restart of an already-paused session is a control-state no-op
        // and proves nothing.
        let restartButton = try requireGameplayRestartControl(in: app)
        XCTAssertTrue(restartButton.isHittable)
        restartButton.click()
        let resumedControl = try requireControl(named: "Pause", in: app, timeout: 3)
        XCTAssertTrue(resumedControl.isHittable, "Play should restart and keep playing after restart")

        // 4. Pause the restarted session and verify the paused state.
        try tapControl(named: "Pause", in: app, timeout: 3)
        let pausedControl = try requireControl(named: "Play", in: app, timeout: 3)
        XCTAssertTrue(pausedControl.isHittable, "The play/pause control should remain hittable after pausing")
    }
}
