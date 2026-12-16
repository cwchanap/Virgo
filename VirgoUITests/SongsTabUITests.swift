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

    /// Screen frame of the visible (hittable) ScrollView — the grid /
    /// list viewport. Retained hidden destinations' scroll views are
    /// not hittable, so the first hittable one is the active viewport.
    @MainActor
    private func gridViewportFrame() -> CGRect? {
        for index in 0..<app.scrollViews.count {
            let scrollView = app.scrollViews.element(boundBy: index)
            if scrollView.isHittable { return scrollView.frame }
        }
        return nil
    }

    /// First element of `query` whose CENTER lies inside the viewport
    /// frame, polling until `timeout`. `isHittable` alone is not
    /// enough on macOS: it only checks window bounds, so a footer
    /// button clipped just below the ScrollView fold (frame y507-535
    /// vs viewport y383-505, round-3 artifact) still reports hittable
    /// and a center tap lands on the shell background under the
    /// viewport. Center-in-viewport is the condition a tap can reach.
    @MainActor
    private func firstVisibleInViewport(
        _ query: XCUIElementQuery,
        timeout: TimeInterval
    ) -> XCUIElement? {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if let viewport = gridViewportFrame() {
                for index in 0..<query.count {
                    let element = query.element(boundBy: index)
                    let frame = element.frame
                    guard !frame.isEmpty else { continue }
                    let center = CGPoint(x: frame.midX, y: frame.midY)
                    if viewport.contains(center) { return element }
                }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        } while Date() < deadline
        return nil
    }

    /// Swipes the grid up from inside the viewport (the hittable
    /// ScrollView itself), falling back to the card-open-button swipe.
    @MainActor
    private func swipeGridUpFromViewport() {
        for index in 0..<app.scrollViews.count {
            let scrollView = app.scrollViews.element(boundBy: index)
            if scrollView.isHittable {
                scrollView.swipeUp()
                return
            }
        }
        scrollDownloadedGridUpIfPresent()
    }

    /// Finds a footer button labeled `label` whose center is inside
    /// the grid viewport, swiping up between polls when every match
    /// starts clipped outside the fold (above after an overshooting
    /// swipe, or below at scroll offset 0). Bounded: 3 swipes.
    @MainActor
    private func hittableFooterButton(label: String) -> XCUIElement? {
        let query = app.buttons.matching(NSPredicate(format: "label == %@", label))
        if let button = firstVisibleInViewport(query, timeout: 2) { return button }
        for _ in 0..<3 {
            swipeGridUpFromViewport()
            if let button = firstVisibleInViewport(query, timeout: 3) { return button }
        }
        return nil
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
            // Tap a HITTABLE Play button with a plain tap. Round-2
            // artifact proof: footer buttons are distinct Buttons with
            // correct frames/labels on macOS (the container identifier
            // propagates to every child, but frames stay per-button),
            // while the AX-first card's Play sits clipped above the
            // grid viewport after swiping — taps synthesized at its
            // clipped coordinates into the header and never activated.
            // Seeded sample songs carry no previewFilePath, so Play
            // routes to PlaybackService: a landed tap must flip Pause.
            guard let visiblePlayButton = hittableFooterButton(label: "Play") else {
                XCTFail("Expected a hittable Play button in the downloaded-songs grid")
                return
            }
            visiblePlayButton.tap()

            // Verify play button changes to pause (may take a moment for audio to start)
            let pauseButton = app.buttons.matching(NSPredicate(format: "label == %@", "Pause")).firstMatch
            if !pauseButton.waitForExistence(timeout: 10) {
                // The tap may not have landed on the loaded runner:
                // retry once while a hittable Play remains, then hold
                // the same Pause assertion with a longer window.
                if let retryPlayButton = hittableFooterButton(label: "Play") {
                    retryPlayButton.tap()
                }
            }
            XCTAssertTrue(pauseButton.waitForExistence(timeout: 30))

            // Test pause functionality (same viewport-button rule).
            guard let hittablePause = hittableFooterButton(label: "Pause") else {
                XCTFail("Expected a hittable Pause button after playback started")
                return
            }
            hittablePause.tap()
            XCTAssertTrue(
                hittableFooterButton(label: "Play") != nil,
                "Pause tap should return the control to a hittable Play button"
            )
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
            
            // Tap a HITTABLE Delete button with a plain tap (same
            // clipped-frame mechanism as Play above: round-2 artifact
            // shows the AX-first Delete at y275.5 vs viewport y383-505,
            // click synthesized at (327.25, 295.05) into the header).
            // The deletion assertions are unchanged.
            guard let visibleDeleteButton = hittableFooterButton(label: "Delete") else {
                XCTFail("Expected a hittable Delete button in the downloaded-songs grid")
                return
            }
            visibleDeleteButton.tap()
            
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
                if let retryDeleteButton = hittableFooterButton(label: "Delete") {
                    retryDeleteButton.tap()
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
        // The count includes the 7 seeded sample songs plus the bundled Soukyuu
        // DTX fixture (also server-imported), so expect 8 before deletion.
        try requireStaticText(containing: "8 songs downloaded", in: app, timeout: 5)

        // Seeded order is unspecified; delete whichever row is visible in the
        // list viewport (rows below the fold are clipped and not tappable).
        guard let deleteButton = firstVisibleDeleteButton(in: app) else {
            XCTFail("Expected a visible Delete button in the Library list")
            return
        }
        let deletedTitle = String(deleteButton.label.dropFirst("Delete ".count))
        deleteButton.tap()

        if !waitForStaticText(containing: "7 songs downloaded", in: app, timeout: 10) {
            // The tap may not have landed (or the optimistic removal was
            // rolled back after a failed async delete) on the loaded
            // runner: retry once while that song's Delete control is
            // still present, then hold the same count assertion. A
            // landed first tap already removed the row, so the retry
            // cannot double-delete.
            let retryDeleteButton = app.buttons.matching(
                NSPredicate(format: "label == %@", "Delete \(deletedTitle)")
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
            waitForNoElement(containing: deletedTitle, in: app, timeout: 5),
            "Deleted song should no longer be listed in Library"
        )
    }
    
}

/// First Button labelled "Delete <song>" whose center is inside the active
/// ScrollView viewport. Library's List ScrollView reports not-hittable on
/// macOS, so viewport geometry is the reachability gate.
@MainActor
private func firstVisibleDeleteButton(in app: XCUIApplication, timeout: TimeInterval = 5) -> XCUIElement? {
    let deadline = Date().addingTimeInterval(timeout)
    let scrollView = app.scrollViews.firstMatch
    guard scrollView.waitForExistence(timeout: timeout) else { return nil }
    repeat {
        let viewport = scrollView.frame
        if !viewport.isEmpty {
            let buttons = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Delete "))
            for index in 0..<buttons.count {
                let button = buttons.element(boundBy: index)
                let frame = button.frame
                let center = CGPoint(x: frame.midX, y: frame.midY)
                if !frame.isEmpty, viewport.contains(center) { return button }
            }
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.15))
    } while Date() < deadline
    return nil
}
