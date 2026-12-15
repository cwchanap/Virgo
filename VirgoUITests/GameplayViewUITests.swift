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

        #if os(macOS)
        XCTAssertEqual(
            app.windows.containing(.any, identifier: "gameplayRoot").count,
            1,
            "Gameplay should be mounted in exactly one Virgo window on macOS"
        )
        #endif
        XCTAssertTrue(
            waitForFirstExisting([
                app.buttons["gameplayMainPlayPauseButton"],
                app.buttons["gameplayHeaderPlayPauseButton"],
                app.buttons["gameplayPlayPauseButton"]
            ], timeout: 3) != nil,
            "Gameplay controls should be present after chart selection"
        )
        // While playing: NO shell container and NO dock controls anywhere.
        // (Session results are a sheet presented by GameplayView inside
        // this same branch, so this absence covers results too; playing a
        // full chart to its end in UI-test time is recorded as a manual
        // gate in the Task 4 report.)
        XCTAssertTrue(
            waitForNoShellOrDock(in: app, timeout: 5),
            "Shell and dock must be fully unmounted while gameplay is active"
        )

        #if os(macOS)
        // The dock shortcuts die with the shell: Cmd-2 must not switch.
        pressDockShortcut(2, in: app)
        XCTAssertTrue(
            app.descendants(matching: .any)["gameplayRoot"].waitForExistence(timeout: 3),
            "Cmd-2 during gameplay must not navigate away from gameplay"
        )
        XCTAssertTrue(
            waitForNoShellOrDock(in: app, timeout: 5),
            "Cmd-2 during gameplay must not recreate the shell or dock"
        )
        #endif

        // After dismissal exactly one shell returns (never two, never zero).
        try tapBackFromGameplay(in: app)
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
        playButton.tap()

        // 2. Verify the session is playing: the control exposes its Pause label.
        try requireControl(named: "Pause", in: app, timeout: 3)

        // 3. Restart the PLAYING session: restartPlayback re-starts when
        // playing, so the control must expose its Pause label again — a
        // restart of an already-paused session is a control-state no-op
        // and proves nothing.
        let restartButton = try requireGameplayRestartControl(in: app)
        XCTAssertTrue(restartButton.isHittable)
        restartButton.tap()
        let resumedControl = try requireControl(named: "Pause", in: app, timeout: 3)
        XCTAssertTrue(resumedControl.isHittable, "Play should restart and keep playing after restart")

        // 4. Pause the restarted session and verify the paused state.
        try tapControl(named: "Pause", in: app, timeout: 3)
        let pausedControl = try requireControl(named: "Play", in: app, timeout: 3)
        XCTAssertTrue(pausedControl.isHittable, "The play/pause control should remain hittable after pausing")
    }
}
