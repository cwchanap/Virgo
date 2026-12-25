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
        app.useUnreachableCatalog()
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
        app.useUnreachableCatalog()
        app.launch()
        dismissSetupAssistantIfPresent(returningTo: app)
    }

    override func tearDownWithError() throws {
        app.terminate()
    }

    // MARK: - Helper Methods

    /// Waits for the Start button to appear and taps it.
    /// Use this instead of directly calling app.buttons["Start"].click() to avoid flakiness.
    @MainActor
    private func tapStartButton() throws {
        try openSongsView(in: app)
    }

    @MainActor
    private func searchSongs(_ text: String) {
        let searchField = app.textFields["searchField"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.clearAndEnterText(text)
        app.typeKey("\u{1B}", modifierFlags: [])
    }

    // MARK: - Songs Tab Tests
    
    @MainActor
    func testSongsTabNavigation() throws {
        // Wait for Start button to appear before tapping to avoid flakiness
        try tapStartButton()

        // Songs destination content (search field), not dock text
        _ = try requireSongsContent(in: app, timeout: 10)

        XCTAssertTrue(switchToServerTab(app: app))
        XCTAssertTrue(switchToDownloadedTab(app: app))
    }

    @MainActor
    func testDownloadedSongsEmpty() throws {
        // This test needs empty state, so relaunch with -SkipSeed flag
        launchAppSkippingSeed()

        try tapStartButton()

        // Ensure we're on Downloaded tab (default)
        XCTAssertTrue(switchToDownloadedTab(app: app))

        XCTAssertTrue(verifyDownloadedSongsEmptyState(app: app))
        XCTAssertEqual(app.buttons["songsSource.downloaded"].label, "Downloaded 0")
    }

    @MainActor
    func testBrowseServerFromFirstRunShowsTheServerList() throws {
        launchAppSkippingSeed()
        try tapStartButton()
        XCTAssertTrue(verifyDownloadedSongsEmptyState(app: app))

        app.buttons["Browse server"].click()

        XCTAssertTrue(app.buttons["refreshServerSongsButton"].waitForExistence(timeout: 5))
        XCTAssertTrue(controlIsSelected(app.buttons["songsSource.server"]))
        XCTAssertTrue(waitForServerContent(in: app, timeout: 10))
        XCTAssertTrue(waitForNoElement(containing: "No songs yet", in: app, timeout: 5))
    }

    /// Real clicks and typing: a synthetic click in a unit test's window does not move
    /// the focus on a headless CI runner.
    @MainActor
    func testClickOutsideTheSearchTextFocusesTheField() throws {
        try tapStartButton()

        let searchField = app.textFields["searchField"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        #if os(macOS)
        // macOS reports only the text line, which starts after the magnifier.
        let magnifierX: CGFloat = -19
        #else
        // iPadOS reports the whole pill. If that changes, 26 is no longer the magnifier.
        XCTAssertGreaterThanOrEqual(searchField.frame.height, 44)
        let magnifierX: CGFloat = 26
        #endif

        // Over the magnifier, 22pt above the middle: beside and above the text, and
        // inside the pill only while it stays at least 44pt tall.
        searchField.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
            .withOffset(CGVector(dx: magnifierX, dy: -22))
            .click()
        app.typeText("Thunder")

        XCTAssertEqual(searchField.value as? String, "Thunder")
    }

    @MainActor
    func testClearSearchOnNoMatchesBringsTheSongsBack() throws {
        try tapStartButton()
        XCTAssertTrue(switchToDownloadedTab(app: app))

        searchSongs("polka")
        XCTAssertTrue(waitForStaticText(containing: "No songs match", in: app, timeout: 5))

        app.buttons["noMatchesClearSearchButton"].click()

        XCTAssertTrue(waitForNoElement(containing: "No songs match", in: app, timeout: 5))
        XCTAssertTrue(firstDownloadedSongCardOpenButton(in: app).waitForExistence(timeout: 10))
    }

    @MainActor
    func testDownloadedSongsWithData() throws {
        try tapStartButton()

        XCTAssertTrue(switchToDownloadedTab(app: app))
        // 7 seeded sample songs plus the bundled Soukyuu fixture.
        XCTAssertEqual(app.buttons["songsSource.downloaded"].label, "Downloaded 8")

        searchSongs("Thunder Beat")

        XCTAssertTrue(app.buttons["Play Thunder Beat"].waitForExistence(timeout: 30))
        // The count is the total: a search does not change it.
        XCTAssertEqual(app.buttons["songsSource.downloaded"].label, "Downloaded 8")
    }

    #if os(iOS)
    /// iPad only: Songs sits in a NavigationStack, which ignores a safe-area inset
    /// added outside it. The shell must still end the list above the dock.
    @MainActor
    func testLastSongCardScrollsClearOfTheDock() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        try tapStartButton()
        let cards = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "downloadedSongCard-"))
        XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: 30))

        app.swipeUp(velocity: .fast)
        app.swipeUp(velocity: .fast)

        let lastCardBottom = cards.allElementsBoundByIndex.map(\.frame.maxY).max() ?? .infinity
        let dockCard = app.descendants(matching: .any)["dockCard"]
        XCTAssertTrue(dockCard.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(lastCardBottom, dockCard.frame.minY)
    }
    #endif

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
    func testPreviewAndPlayAreSeparate() throws {
        try tapStartButton()
        XCTAssertTrue(switchToDownloadedTab(app: app))

        // The seeded sample songs carry no clip: Preview is off, Play still works.
        searchSongs("Thunder Beat")
        let noPreview = app.buttons["No preview for Thunder Beat"]
        XCTAssertTrue(noPreview.waitForExistence(timeout: 30))
        XCTAssertFalse(noPreview.isEnabled)

        app.buttons["Play Thunder Beat"].click()
        XCTAssertTrue(waitForStaticText(containing: "Select Difficulty", in: app, timeout: 5))
        let done = app.buttons["difficultyPickerDoneButton"]
        XCTAssertTrue(done.waitForExistence(timeout: 3))
        done.click()
        XCTAssertTrue(done.waitForNonExistence(timeout: 3))

        // Only the bundled Soukyuu fixture has a clip.
        searchSongs("Suno")
        let preview = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Preview ")).firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 30))
        XCTAssertTrue(preview.isEnabled)
    }

    @MainActor
    func testDownloadedSongOpensDifficultyPicker() throws {
        try tapStartButton()

        XCTAssertTrue(switchToDownloadedTab(app: app))

        guard hasDownloadedSongs(app: app) else { return }

        // Grid cards and list rows both open the picker, found by song title.
        let searchField = app.textFields["searchField"]
        if searchField.waitForExistence(timeout: 3) {
            searchField.clearAndEnterText("Thunder Beat")
            app.typeKey("\u{1B}", modifierFlags: [])
        }
        try expandSongRow(containing: "Thunder Beat", in: app, timeout: 10)

        // The difficulty selector appears.
        XCTAssertTrue(waitForStaticText(containing: "Select Difficulty", in: app, timeout: 5))
        let difficultyButton = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "chartDifficulty")
        ).firstMatch
        XCTAssertTrue(difficultyButton.waitForExistence(timeout: 3))

        let done = app.buttons["difficultyPickerDoneButton"]
        XCTAssertTrue(done.waitForExistence(timeout: 2))
        done.click()
        XCTAssertTrue(done.waitForNonExistence(timeout: 3), "Picker sheet should dismiss on Done")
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
        deleteButton.click()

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
                retryDeleteButton.click()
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
