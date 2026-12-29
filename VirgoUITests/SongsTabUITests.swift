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
        app.useEnglishUSLocale()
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
        app.useEnglishUSLocale()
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

        // Opening the card presents the song sheet; Close returns to the grid.
        app.buttons["Play Thunder Beat"].click()
        try waitForSongSheet(in: app, timeout: 5)
        try closeSongSheet(in: app, timeout: 5)

        // Only the bundled Soukyuu fixture has a clip.
        searchSongs("Suno")
        let preview = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Preview ")).firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 30))
        XCTAssertTrue(preview.isEnabled)
    }

    @MainActor
    func testSongSheetOpensAndCloses() throws {
        try tapStartButton()

        XCTAssertTrue(switchToDownloadedTab(app: app))

        searchSongs("Thunder Beat")
        try openSongSheet(containing: "Thunder Beat", in: app, timeout: 10)

        // The sheet is open: Close, its own title, and an Easy and a Medium row.
        XCTAssertTrue(app.buttons["songSheetCloseButton"].exists)
        let sheetTitle = app.staticTexts["songSheetTitle"]
        XCTAssertTrue(
            sheetTitle.waitForExistence(timeout: 5),
            "the sheet's own title element should exist"
        )
        XCTAssertEqual(sheetTitle.label, "Thunder Beat")
        _ = try requireDifficultyButton(named: "Easy", in: app, timeout: 5)
        _ = try requireDifficultyButton(named: "Medium", in: app, timeout: 5)
        attachScreenshot(named: "song-sheet-open")

        try closeSongSheet(in: app, timeout: 5)
        // The grid is back.
        XCTAssertTrue(downloadedSongCardOpenButton(containing: "Thunder Beat", in: app).waitForExistence(timeout: 5),
                      "the song's card should be back after the sheet closes")
    }

    @MainActor
    func testSongSheetScoresShowSeededAttempts() throws {
        try tapStartButton()

        XCTAssertTrue(switchToDownloadedTab(app: app))

        searchSongs("Thunder Beat")
        try openSongSheet(containing: "Thunder Beat", in: app, timeout: 10)

        // Easy holds the seeded full-speed best (grouped); Medium is slowed-only:
        // a dash on the chip ("No full-speed score yet"). Assert the drawn chip
        // text, not only the controls' accessibility labels.
        let easyChip = app.buttons["chartScoresEasy"]
        XCTAssertTrue(easyChip.waitForExistence(timeout: 5))
        XCTAssertEqual(easyChip.label, "Best score 204,310. Show scores for Easy.")
        XCTAssertTrue(
            easyChip.staticTexts["204,310"].waitForExistence(timeout: 5),
            "the Easy chip should draw the grouped score 204,310"
        )
        let mediumChip = app.buttons["chartScoresMedium"]
        XCTAssertTrue(mediumChip.waitForExistence(timeout: 5))
        XCTAssertEqual(mediumChip.label, "No full-speed score yet. Show scores for Medium.")
        XCTAssertTrue(
            mediumChip.staticTexts["–"].waitForExistence(timeout: 5),
            "the Medium chip should draw the slowed-only dash"
        )

        try tapScoresButton(named: "Easy", in: app, timeout: 5)
        // The best-score header and one attempt row, paired: exactly one row
        // containing both the seeded score's text and its speed's text.
        try requireStaticText(containing: "204,310", in: app, timeout: 5)
        try requireStaticText(containing: "100% speed", in: app, timeout: 5)
        // The header ALSO carries the seeded score, separate from the row:
        // at least two static texts carry it once the covered song sheet's
        // trophy chips are excluded — header + attempt row, whether or not
        // iOS exposes the covered sheet's content. A header-only change
        // leaves one and fails here.
        XCTAssertGreaterThanOrEqual(
            scoreTexts("204,310", outsideCoveredChipsIn: app), 2,
            "the seeded score must be drawn by the scores header and its attempt row beyond the covered chips"
        )
        XCTAssertEqual(
            attemptRows(score: "204,310", speed: "100% speed", in: app).count,
            1,
            "exactly one attempt row should pair the Easy score with its speed"
        )
        attachScreenshot(named: "scores-easy")
        try closeChartScoresWithDone(in: app, timeout: 5)
        _ = try waitForSongSheet(in: app, timeout: 5)

        try tapScoresButton(named: "Medium", in: app, timeout: 5)
        try requireStaticText(containing: "96,420", in: app, timeout: 5)
        try requireStaticText(containing: "75% speed", in: app, timeout: 5)
        XCTAssertEqual(
            attemptRows(score: "96,420", speed: "75% speed", in: app).count,
            1,
            "exactly one attempt row should pair the Medium score with its speed"
        )
        attachScreenshot(named: "scores-medium")
        try closeChartScoresWithDone(in: app, timeout: 5)
    }

    /// Whole-app static texts labelled `text`, minus those inside the
    /// covered song sheet's trophy chips (`chartScoresEasy`/`Medium`):
    /// whether or not iOS exposes the covered sheet's content to the tree,
    /// the remainder is the presented scores sheet's own header plus its
    /// attempt rows.
    @MainActor
    private func scoreTexts(_ text: String, outsideCoveredChipsIn app: XCUIApplication) -> Int {
        let labeled = NSPredicate(format: "label == %@", text)
        let covered = app.buttons["chartScoresEasy"].staticTexts.matching(labeled).count
            + app.buttons["chartScoresMedium"].staticTexts.matching(labeled).count
        return app.staticTexts.matching(labeled).count - covered
    }

    /// The List rows (attempt rows) containing both the score's text and the
    /// speed's text in the same row. The row cell itself has no combined
    /// label — SwiftUI keeps its four texts as separate static texts — so
    /// the pairing is checked against the row's subtree, which independent
    /// whole-app queries cannot prove.
    @MainActor
    private func attemptRows(score: String, speed: String, in app: XCUIApplication) -> [XCUIElement] {
        app.cells.allElementsBoundByIndex.filter { row in
            row.staticTexts[score].exists && row.staticTexts[speed].exists
        }
    }

    @MainActor
    func testSongSheetDeleteWithConfirm() throws {
        try tapStartButton()

        XCTAssertTrue(switchToDownloadedTab(app: app))
        XCTAssertEqual(app.buttons["songsSource.downloaded"].label, "Downloaded 8")

        // A downloaded song other than Thunder Beat (whose scores the other
        // tests assert on).
        try openSongSheet(containing: "Jazz Groove", in: app, timeout: 10)

        let deleteButton = app.buttons["songSheetDeleteButton"]
        XCTAssertTrue(deleteButton.waitForExistence(timeout: 5))
        deleteButton.click()

        // The confirm carries the spec's exact message (typographic apostrophe).
        let cancel = app.buttons["songSheetDeleteCancelButton"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        try requireStaticText(
            containing:
                "This removes the song’s charts and audio from this device and permanently deletes its scores.",
            in: app,
            timeout: 5
        )
        attachScreenshot(named: "delete-confirm")

        // Cancel keeps the sheet and the song.
        cancel.click()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 5), "the confirm should dismiss on Cancel")
        XCTAssertTrue(app.buttons["songSheetCloseButton"].exists,
                      "the song sheet should stay open after cancelling the confirm")
        XCTAssertTrue(
            downloadedSongCardOpenButton(containing: "Jazz Groove", in: app).exists,
            "the song's card should still exist after cancelling the confirm"
        )

        // Confirming deletes the song, closes the sheet and drops the count.
        deleteButton.click()
        let confirm = app.buttons["songSheetDeleteConfirmButton"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.click()
        XCTAssertTrue(app.buttons["songSheetCloseButton"].waitForNonExistence(timeout: 10),
                      "the song sheet should close after a successful delete")
        XCTAssertTrue(
            downloadedSongCardOpenButton(containing: "Jazz Groove", in: app).waitForNonExistence(timeout: 10),
            "the deleted song's card should be gone from the grid"
        )
        XCTAssertEqual(app.buttons["songsSource.downloaded"].label, "Downloaded 7")
    }

    /// macOS only (runs in CI): Escape cancels the confirm first and closes
    /// the sheet second, without ever deleting.
    #if os(macOS)
    @MainActor
    func testEscapeCancelsConfirmThenClosesSheet() throws {
        try tapStartButton()

        XCTAssertTrue(switchToDownloadedTab(app: app))

        try openSongSheet(containing: "Jazz Groove", in: app, timeout: 10)

        let deleteButton = app.buttons["songSheetDeleteButton"]
        XCTAssertTrue(deleteButton.waitForExistence(timeout: 5))
        deleteButton.click()

        let cancel = app.buttons["songSheetDeleteCancelButton"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])

        // First Escape: only the confirm closes — the sheet stays and no
        // delete happened.
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 5), "Escape should dismiss the confirm")
        XCTAssertTrue(
            app.buttons["songSheetCloseButton"].exists,
            "the song sheet must stay open after Escape dismissed the confirm"
        )
        XCTAssertTrue(
            downloadedSongCardOpenButton(containing: "Jazz Groove", in: app).exists,
            "Escape on the confirm must not delete the song"
        )
        attachScreenshot(named: "escape-cancelled-confirm")

        // Second Escape: the sheet itself closes.
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(
            app.buttons["songSheetCloseButton"].waitForNonExistence(timeout: 5),
            "Escape should close the song sheet once no confirm is presented"
        )
    }
    #endif
}
