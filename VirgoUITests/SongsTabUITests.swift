//
//  SongsTabUITests.swift
//  VirgoUITests
//
//  Created by Chan Wai Chan on 29/6/2025.
//

import XCTest

final class SongsTabUITests: XCTestCase {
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
        dismissSetupAssistantIfPresent(returningTo: app)
    }

    /// Launches the app with -SkipSeed flag for tests that need empty state
    private func launchAppSkippingSeed() {
        app.terminate()
        app = XCUIApplication()
        app.launchArguments.append("-UITesting")
        app.launchArguments.append("-ResetState")
        app.launchArguments.append("-SkipSeed")
        app.launch()
        dismissSetupAssistantIfPresent(returningTo: app)
    }

    override func tearDownWithError() throws {
        app.terminate()
    }

    // MARK: - Helper Methods

    /// Waits for the Start button to appear and taps it.
    /// Use this instead of directly calling app.buttons["Start"].tap() to avoid flakiness.
    @MainActor
    private func tapStartButton() throws {
        try openSongsView(in: app)
    }

    /// Scrolls the downloaded-songs grid up from a visible card so footer
    /// buttons (Play/Delete) below the viewport fold become tappable.
    /// No-op in rows layout (no card open button) or when the grid
    /// already fits (iPad): the swipe simply does not move content.
    @MainActor
    private func scrollDownloadedGridUpIfPresent() {
        let openButton = firstDownloadedSongCardOpenButton(in: app)
        if openButton.waitForExistence(timeout: 2) {
            openButton.swipeUp()
        }
    }

    // MARK: - Songs Tab Tests
    
    @MainActor
    func testSongsTabNavigation() throws {
        // Wait for Start button to appear before tapping to avoid flakiness
        try tapStartButton()

        // Songs destination content (search field), not dock text
        _ = try requireSongsContent(in: app, timeout: 10)
        
        // Verify sub-tab picker exists
        let downloadedTab = try requireControl(named: "Downloaded", in: app, timeout: 5)
        let serverTab = try requireControl(named: "Server", in: app, timeout: 5)
        
        // Test switching between sub-tabs
        serverTab.tap()
        XCTAssertTrue(switchToServerTab(app: app))

        downloadedTab.tap()
        XCTAssertTrue(switchToDownloadedTab(app: app))
    }
    
    @MainActor
    func testDownloadedSongsEmpty() throws {
        // This test needs empty state, so relaunch with -SkipSeed flag
        launchAppSkippingSeed()

        try tapStartButton()

        // Ensure we're on Downloaded tab (default)
        XCTAssertTrue(switchToDownloadedTab(app: app))

        // Verify empty state is shown
        XCTAssertTrue(waitForStaticText(containing: "No Downloaded Songs", in: app, timeout: 5))
        XCTAssertTrue(
            waitForStaticText(containing: "Download songs from the Server tab to see them here", in: app, timeout: 5)
        )
    }
    
    @MainActor
    func testDownloadedSongsWithData() throws {
        try tapStartButton()
        
        // Ensure we're on Downloaded tab
        XCTAssertTrue(switchToDownloadedTab(app: app))
        
        // Check if there are downloaded songs (DTX Import genre)
        // This test will pass if there are downloaded songs, or skip verification if empty
        let songCount = app.staticTexts.matching(textContainsPredicate("songs available")).firstMatch
        if songCount.waitForExistence(timeout: 5) {
            let countText = elementText(songCount)
            if !countText.hasPrefix("0 ") {
                // Verify downloaded songs list elements exist
                try requireControl(named: "Play", in: app, timeout: 5)
                let bookmarkPredicate = NSPredicate(
                    format: "identifier BEGINSWITH %@ OR label == %@ OR label == %@",
                    "downloadedSongBookmarkButton",
                    "Save song",
                    "Remove bookmark"
                )
                let bookmarkButton = app.buttons.matching(bookmarkPredicate).firstMatch
                XCTAssertTrue(bookmarkButton.waitForExistence(timeout: 5))
            }
        }
    }

    /// Regression guard for the stable downloaded-row accessibility identifier.
    /// `DownloadedSongsView.rowViewID(for:)` produces a canonical
    /// "downloaded-song-row-<stableID>" identifier that UI automation and
    /// accessibility clients use to locate a specific row. The identifier must
    /// actually be attached to the row container in the accessibility tree.
    @MainActor
    func testDownloadedSongsExposeStableRowAccessibilityIdentifier() throws {
        try tapStartButton()

        XCTAssertTrue(switchToDownloadedTab(app: app))

        // Skip when the seeded library has no downloaded songs; the assertion is
        // only meaningful when rows are actually rendered.
        guard hasDownloadedSongs(app: app) else {
            return
        }

        // Any row whose accessibility identifier begins with the canonical
        // prefix proves the rowViewID helper is attached to the row container.
        let rowIdentifierPredicate = NSPredicate(
            format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@",
            "downloaded-song-row-",
            "downloadedSongCard-"
        )
        let matchingRows = app.descendants(matching: .any).matching(rowIdentifierPredicate)
        XCTAssertTrue(
            matchingRows.firstMatch.waitForExistence(timeout: 5),
            "Downloaded songs must expose their stable accessibility identifier "
                + "(prefix 'downloaded-song-row-' for rows or 'downloadedSongCard-' for grid cards)"
        )
    }

    @MainActor
    func testDownloadedSongsPlayback() throws {
        try tapStartButton()
        
        // Ensure we're on Downloaded tab
        XCTAssertTrue(switchToDownloadedTab(app: app))
        
        // Find first play button if songs exist
        let playButton = app.buttons.matching(NSPredicate(format: "label == %@", "Play")).firstMatch
        if playButton.waitForExistence(timeout: 5) {
            // The card footer (Play/Delete) can start below the grid
            // ScrollView's viewport fold on a short macOS window, where a
            // synthesized tap never reaches the button (CI 2026-12-15).
            // Swipe the grid content up from a visible card first (no-op
            // when everything already fits), then tap the re-found button.
            scrollDownloadedGridUpIfPresent()
            let visiblePlayButton = app.buttons.matching(NSPredicate(format: "label == %@", "Play")).firstMatch
            XCTAssertTrue(visiblePlayButton.waitForExistence(timeout: 5))

            // Test play functionality. Tap at the footer's lower-left
            // (where the play icon sits): on macOS the card container's
            // identifier merges into this element, and a center tap can
            // land on the card's info area instead of the footer button
            // (CI 2026-12-15 rounds 0-1: tap synthesized, Pause never
            // appeared). The offset is inside the button's own frame
            // when the element is just the button (iPad), and inside the
            // footer when it is the whole card (macOS).
            let footerPlayOffset = CGVector(dx: 0.15, dy: 0.85)
            visiblePlayButton.coordinate(withNormalizedOffset: footerPlayOffset).tap()

            // Verify play button changes to pause (may take a moment for audio to start)
            let pauseButton = app.buttons.matching(NSPredicate(format: "label == %@", "Pause")).firstMatch
            if !pauseButton.waitForExistence(timeout: 10) {
                // The tap may not have landed on the loaded runner:
                // retry once while the control still reads Play, then
                // hold the same Pause assertion with a longer window.
                let retryPlayButton = app.buttons.matching(
                    NSPredicate(format: "label == %@", "Play")
                ).firstMatch
                if retryPlayButton.waitForExistence(timeout: 3) {
                    retryPlayButton.coordinate(withNormalizedOffset: footerPlayOffset).tap()
                }
            }
            XCTAssertTrue(pauseButton.waitForExistence(timeout: 30))

            // Test pause functionality
            pauseButton.coordinate(withNormalizedOffset: footerPlayOffset).tap()
            XCTAssertTrue(playButton.waitForExistence(timeout: 30))
        }
    }
    
    @MainActor
    func testDownloadedSongExpansion() throws {
        try tapStartButton()

        XCTAssertTrue(switchToDownloadedTab(app: app))

        guard hasDownloadedSongs(app: app) else { return }

        // Once songs exist, the seeded Thunder Beat fixture must be expandable.
        // This goes through the shared layout-aware helper so grid cards and
        // list rows are both opened through title-scoped selectors.
        let searchField = app.textFields["searchField"]
        if searchField.waitForExistence(timeout: 3) {
            searchField.clearAndEnterText("Thunder Beat")
            app.typeKey("\u{1B}", modifierFlags: [])
        }
        try expandSongRow(containing: "Thunder Beat", in: app, timeout: 10)

        // The difficulty selector appears (same DifficultyExpansionView in both).
        XCTAssertTrue(waitForStaticText(containing: "Select Difficulty", in: app, timeout: 5))
        let difficultyButton = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "chartDifficulty")
        ).firstMatch
        XCTAssertTrue(difficultyButton.waitForExistence(timeout: 3))

        // Dismiss the picker sheet if present (grid path); harmless if absent.
        let done = app.buttons["difficultyPickerDoneButton"]
        if done.waitForExistence(timeout: 2) {
            done.tap()
            XCTAssertTrue(done.waitForNonExistence(timeout: 3), "Picker sheet should dismiss on Done")
        }
    }
    
    @MainActor
    func testDownloadedSongDeletion() throws {
        try tapStartButton()
        
        // Ensure we're on Downloaded tab
        XCTAssertTrue(switchToDownloadedTab(app: app))
        
        // Find delete button if songs exist
        let deleteButton = app.buttons.matching(NSPredicate(format: "label == %@", "Delete")).firstMatch
        if deleteButton.waitForExistence(timeout: 5) {
            // Count songs before deletion
            let songCountBefore = app.staticTexts.matching(textContainsPredicate("songs available")).firstMatch
            let beforeText = elementText(songCountBefore)
            
            // The card footer can start below the grid ScrollView fold on
            // a short macOS window (Delete reported "Not hittable" there,
            // CI 2026-12-15): scroll the grid up first, then tap the
            // re-found button. The deletion assertions are unchanged.
            scrollDownloadedGridUpIfPresent()
            let visibleDeleteButton = app.buttons.matching(NSPredicate(format: "label == %@", "Delete")).firstMatch
            XCTAssertTrue(visibleDeleteButton.waitForExistence(timeout: 5))
            // Footer-relative tap (lower-right, where Delete sits): same
            // macOS card-identifier merge as Play above — a center tap can
            // land on the card info area and never reach Delete.
            visibleDeleteButton
                .coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.85))
                .tap()
            
            // Verify deletion progress indicator appears
            let deletingText = app.staticTexts["Deleting..."]
            if deletingText.waitForExistence(timeout: 2) {
                // Wait for deletion to complete
                XCTAssertTrue(deletingText.waitForNonExistence(timeout: 10))
            }
            
            // Wait for the song count text to actually change (or empty state to appear).
            // `waitForExistence` alone is insufficient because the count element already
            // exists before deletion — it returns immediately without waiting for the
            // count value to update.
            let songCountAfter = app.staticTexts.matching(textContainsPredicate("songs available")).firstMatch
            let emptyState = app.staticTexts.matching(textContainsPredicate("No Downloaded Songs")).firstMatch

            let countChangedPredicate = NSPredicate { _, _ in
                if emptyState.exists { return true }
                guard songCountAfter.exists else { return false }
                return self.elementText(songCountAfter) != beforeText
            }
            let countChangedExpectation = expectation(
                for: countChangedPredicate,
                evaluatedWith: songCountAfter,
                handler: nil
            )
            var result = XCTWaiter.wait(for: [countChangedExpectation], timeout: 10)
            if result != .completed {
                // The tap may not have landed on the loaded runner:
                // retry once at the footer-relative point while a Delete
                // control remains, then hold the same count-change
                // assertion (a landed first tap already removed its row,
                // so the retry can only delete a remaining song).
                let retryDeleteButton = app.buttons.matching(
                    NSPredicate(format: "label == %@", "Delete")
                ).firstMatch
                if retryDeleteButton.waitForExistence(timeout: 3) {
                    retryDeleteButton
                        .coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.85))
                        .tap()
                }
                let retryExpectation = expectation(
                    for: countChangedPredicate,
                    evaluatedWith: songCountAfter,
                    handler: nil
                )
                result = XCTWaiter.wait(for: [retryExpectation], timeout: 30)
            }
            XCTAssertTrue(
                result == .completed,
                "Song count should change or empty state should appear after deletion"
            )

            // Gate on the same conditions the predicate used, so the assertion
            // matches the path that actually satisfied the waiter. Checking
            // `songCountAfter.exists` first would misroute cases where the
            // empty state appeared but the stale count label still exists.
            if emptyState.exists {
                XCTAssertTrue(emptyState.exists, "Empty state should be visible after all songs deleted")
            } else {
                XCTAssertTrue(songCountAfter.exists, "Song count element should exist when empty state is absent")
                let afterText = elementText(songCountAfter)
                XCTAssertNotEqual(beforeText, afterText, "Song count should change after deletion")
            }
        }
    }

    @MainActor
    func testDifficultyScoresButtonOpensScoresSheet() throws {
        try tapStartButton()

        XCTAssertTrue(switchToDownloadedTab(app: app))

        let searchField = app.textFields["searchField"]
        if searchField.waitForExistence(timeout: 3) {
            searchField.clearAndEnterText("Thunder Beat")
        }

        // Scope the expand button to the Thunder Beat row so we reveal the
        // correct song's charts (which include Easy difficulty).
        try expandSongRow(containing: "Thunder Beat", in: app, timeout: 10)

        _ = try requireDifficultyButton(named: "Easy", in: app, timeout: 5)
        try tapScoresButton(named: "Easy", in: app, timeout: 5)

        try requireStaticText(containing: "Scores", in: app, timeout: 5)
        try requireStaticText(containing: "BEST SCORE", in: app, timeout: 5)
        try requireStaticText(containing: "No attempts yet", in: app, timeout: 5)
    }

    @MainActor
    func testLibraryDeleteButtonRemovesDownloadedSong() throws {
        try tapStartButton()

        // Scores (dock.scores) opens the Downloaded Songs library.
        try tapDock("dock.scores", in: app, timeout: 5)
        try requireStaticText(containing: "Downloaded Songs", in: app, timeout: 5)
        try requireElement(containing: "Thunder Beat", in: app, timeout: 5)
        // The count includes the 7 seeded sample songs plus the bundled Soukyuu
        // DTX fixture (also server-imported), so expect 8 before deletion.
        try requireStaticText(containing: "8 songs downloaded", in: app, timeout: 5)

        let deleteButton = try requireButton(containing: "Delete Thunder Beat", in: app, timeout: 5)
        deleteButton.tap()

        if !waitForStaticText(containing: "7 songs downloaded", in: app, timeout: 10) {
            // The tap may not have landed (or the optimistic removal was
            // rolled back after a failed async delete) on the loaded
            // runner: retry once while Thunder Beat's Delete control is
            // still present, then hold the same count assertion. A
            // landed first tap already removed the row, so the retry
            // cannot double-delete.
            let retryDeleteButton = app.buttons.matching(
                NSPredicate(format: "label == %@", "Delete Thunder Beat")
            ).firstMatch
            if retryDeleteButton.waitForExistence(timeout: 3) {
                retryDeleteButton.tap()
            }
        }
        XCTAssertTrue(
            waitForStaticText(containing: "7 songs downloaded", in: app, timeout: 30),
            "Library should update its downloaded-song count after deleting one fixture song"
        )
        XCTAssertTrue(
            waitForNoElement(containing: "Thunder Beat", in: app, timeout: 5),
            "Deleted song should no longer be listed in Library"
        )
    }
    
}
