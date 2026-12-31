//
//  SongSheetWalkthroughUITests.swift
//  VirgoUITests
//
//  VIRGO-39 final fix wave (dispatch B): UI coverage for the live-walkthrough
//  items no other suite covered — Play leaving the sheet (plan D.3), a preview
//  started in the sheet surviving its close (D.4), deleting a song whose
//  Scores list is open behind (D.5/D.6), and the macOS-only Escape cancel of
//  the Clear Database confirm.
//

import XCTest

final class SongSheetWalkthroughUITests: XCTestCase {
    /// The bundled Soukyuu fixture song: the only seeded song with a clip.
    private let soukyuuTitle = "蒼穹への翔歌"
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        installSystemDialogHandlers()
        dismissSetupAssistantIfPresent()

        app = XCUIApplication()
        app.launchArguments.append("-UITesting")
        app.launchArguments.append("-ResetState")
        app.useUnreachableCatalog()
        app.useEnglishUSLocale()
        app.launch()
        dismissSetupAssistantIfPresent(returningTo: app)
    }

    override func tearDownWithError() throws {
        app?.terminate()
    }

    // MARK: - Helpers

    /// Narrows the grid to the songs matching `text` and drops keyboard focus.
    @MainActor
    private func searchSongs(_ text: String) {
        let searchField = app.textFields["searchField"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.clearAndEnterText(text)
        app.typeKey("\u{1B}", modifierFlags: [])
    }

    /// Relaunches KEEPING persisted data: `-UITesting` and `-SkipSeed`, never
    /// `-ResetState` (which would wipe what the test just deleted).
    @MainActor
    private func relaunchKeepingData() {
        app.terminate()
        app = XCUIApplication()
        app.launchArguments.append("-UITesting")
        app.launchArguments.append("-SkipSeed")
        app.useUnreachableCatalog()
        app.useEnglishUSLocale()
        app.launch()
        dismissSetupAssistantIfPresent(returningTo: app)
    }

    /// Clicks a possibly-offscreen list row, scrolling boundedly until it is
    /// hittable — every pass is a real gesture or a poll, never a fixed wait.
    @MainActor
    private func tapRowWhenHittable(
        _ row: XCUIElement,
        in app: XCUIApplication,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !row.isHittable, Date() < deadline {
            #if os(macOS)
            // XCTest's positive vertical wheel delta reveals content below the
            // viewport. AX frames use bottom-left screen coordinates, so a row
            // above the visible area has the larger mid-Y and needs the reverse.
            let scrollView = app.scrollViews.firstMatch
            if scrollView.exists {
                // A lazy row may not be realized yet; reading its frame then
                // fails the test instead of scrolling it into existence.
                var revealsBelow = true
                if row.exists {
                    revealsBelow = row.frame.midY < scrollView.frame.midY
                }
                scrollView.scroll(byDeltaX: 0, deltaY: revealsBelow ? 180 : -180)
            }
            #else
            app.swipeUp()
            #endif
        }
        guard row.isHittable else {
            XCTFail("Expected the row to become hittable", file: file, line: line)
            throw UITestFailure.elementNotFound("hittable row")
        }
        row.click()
    }

    /// The song card's preview badge carrying the exact label.
    @MainActor
    private func cardPreviewButton(labeled label: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label == %@",
            "downloadedSongPreviewButton-", label
        )).firstMatch
    }

    /// Taps the presented sheet's preview ring ONCE (the same-labeled button
    /// with NO accessibility identifier — the covered card's badge behind
    /// keeps its `downloadedSongPreviewButton-…` identifier). First waits up
    /// to 10 s for a ring reading `previewLabel` to exist and become
    /// hittable, then taps once — retapping starts a new load and
    /// invalidates the previous one (the audio service's generation guard),
    /// so a consistently slow load could never finish — and finally waits
    /// for the pause label. The generous `pauseLabel` wait covers the settle
    /// animation and a slow first load.
    @MainActor
    private func tapRingUntilItReads(
        _ pauseLabel: String,
        orStartsAs previewLabel: String,
        in app: XCUIApplication,
        timeout: TimeInterval = 20,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let noIdentifier = NSPredicate(format: "identifier == '' OR identifier == nil")
        let pausingRing = app.buttons
            .matching(NSPredicate(format: "label == %@", pauseLabel))
            .matching(noIdentifier)
        if pausingRing.firstMatch.exists { return }

        let previewRing = app.buttons
            .matching(NSPredicate(format: "label == %@", previewLabel))
            .matching(noIdentifier)
        let ring = previewRing.firstMatch
        guard ring.waitForExistenceAndHittable(on: self, timeout: 10) else {
            XCTFail("Expected a hittable preview ring reading \(previewLabel)", file: file, line: line)
            throw UITestFailure.elementNotFound("hittable preview ring")
        }

        ring.click()
        XCTAssertTrue(
            pausingRing.firstMatch.waitForExistence(timeout: timeout),
            "the sheet's preview ring should read \(pauseLabel) while the clip plays",
            file: file,
            line: line
        )
    }

    // MARK: - D.3 Play, then leave gameplay

    @MainActor
    func testSongSheetPlayOpensThatChartAndLeavingGameplayShowsTheGridWithoutSheet() throws {
        try openSongsView(in: app)
        XCTAssertTrue(switchToDownloadedTab(app: app))
        searchSongs("Thunder Beat")

        try openSongSheet(containing: "Thunder Beat", in: app, timeout: 10)
        let medium = try requireDifficultyButton(named: "Medium", in: app, timeout: 5)
        medium.click()

        // Gameplay opens FOR THE MEDIUM CHART: the header's difficulty chip
        // names it ("Medium 50" — the seeded default level for Medium).
        try requireGameplayRoot(in: app, timeout: 15)
        try requireStaticText(containing: "Medium 50", in: app, timeout: 10)
        try requireGameplayPlayPauseControl(in: app, timeout: 15)

        // Leave gameplay the way the existing gameplay UI tests do.
        try tapBackFromGameplay(in: app)

        // The Songs grid is back and NO sheet is presented (Play closed the
        // sheet before navigating; leaving gameplay must not restore it).
        _ = try requireSongsContent(in: app, timeout: 10)
        XCTAssertTrue(
            app.buttons["songSheetCloseButton"].waitForNonExistence(timeout: 5),
            "no song sheet may still be presented after leaving gameplay"
        )
        XCTAssertTrue(
            downloadedSongOpenButton(containing: "Thunder Beat", in: app).waitForExistence(timeout: 10),
            "the Songs grid should be back after leaving gameplay"
        )
    }

    // MARK: - D.4 Preview across the sheet boundary

    @MainActor
    func testPreviewStartedInTheSheetKeepsPlayingInTheGridAfterClose() throws {
        #if !os(macOS)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        #endif
        try openSongsView(in: app)
        XCTAssertTrue(switchToDownloadedTab(app: app))
        searchSongs("Suno")

        let preview = "Preview \(soukyuuTitle)"
        let pausing = "Pause preview of \(soukyuuTitle)"

        // The sheet's ring starts the clip: one tap once it is hittable,
        // then one generous wait for the badge's flip to the pause wording —
        // retapping would start a new load and invalidate the first one.
        try openSongSheet(containing: soukyuuTitle, in: app, timeout: 10)
        try tapRingUntilItReads(pausing, orStartsAs: preview, in: app)
        attachScreenshot(named: "sheet-preview-playing")

        // Closing the sheet must not stop the clip: the card's badge still
        // reads pause — the grid counts as the badge now.
        try closeSongSheet(in: app, timeout: 5)
        let cardPause = cardPreviewButton(labeled: pausing, in: app)
        XCTAssertTrue(
            cardPause.waitForExistence(timeout: 10),
            "the card's preview badge should still read pause after the sheet closed"
        )
        attachScreenshot(named: "grid-preview-still-playing")

        // Tapping it pauses: the badge reads Preview again.
        cardPause.click()
        let cardPreview = cardPreviewButton(labeled: preview, in: app)
        XCTAssertTrue(
            cardPreview.waitForExistence(timeout: 10),
            "the card's badge should read Preview again after pausing"
        )
    }

    // MARK: - D.5/D.6 Delete with the Scores list open behind

    /// Pushes a song's score list open on the Scores tab and waits for its
    /// title (the row is a `library-song-row-` NavigationLink; scoping to
    /// that identifier keeps the retained Songs grid's same-titled card
    /// behind the slot from matching instead).
    @MainActor
    private func openScoresSongList(named songTitle: String) throws {
        try tapDock("dock.scores", in: app)
        _ = try requireScoresContent(in: app, timeout: 10)

        let row = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS[c] %@",
            "library-song-row-", songTitle
        )).firstMatch
        try tapRowWhenHittable(row, in: app, timeout: 10)
        // The pushed list's title rides the window toolbar on macOS as a
        // value-only static text; the navigation bar carries it on iPad.
        let titled = NSPredicate(format: "label == %@ OR value == %@", songTitle, songTitle)
        XCTAssertNotNil(
            waitForFirstExisting([
                app.navigationBars.matching(titled).firstMatch,
                app.staticTexts.matching(titled).firstMatch
            ], timeout: 10),
            "the pushed score list should be titled with the song"
        )
    }

    /// Opens Thunder Beat's Easy chart detail — one level deeper than its
    /// song list — and proves the seeded full-speed attempt is visible first.
    @MainActor
    private func openThunderBeatEasyChartDetail() throws -> String {
        let songTitle = "Thunder Beat"
        try openScoresSongList(named: songTitle)

        let best = "Best 204,310"
        let rowPredicate = NSPredicate(
            format: "label CONTAINS[c] %@ OR value CONTAINS[c] %@",
            best,
            best
        )
        guard let chartRow = waitForFirstExisting([
            app.links.matching(rowPredicate).firstMatch,
            app.buttons.matching(rowPredicate).firstMatch,
            app.cells.matching(rowPredicate).firstMatch,
            app.descendants(matching: .any).matching(rowPredicate).firstMatch
        ], timeout: 10) else {
            XCTFail("Thunder Beat's Easy score row should exist")
            throw UITestFailure.elementNotFound("Thunder Beat Easy score row")
        }
        try tapRowWhenHittable(chartRow, in: app, timeout: 10)
        try requireStaticText(containing: "204,310", in: app, timeout: 10)
        try requireStaticText(containing: "100% speed", in: app, timeout: 10)
        return songTitle
    }

    /// Cancels the song sheet's delete confirm: the confirm dismisses and the
    /// sheet stays open with the song still in the grid.
    @MainActor
    private func cancelDeleteConfirm(forSong songTitle: String, deleting deleteButton: XCUIElement) throws {
        deleteButton.click()
        let cancel = app.buttons["songSheetDeleteCancelButton"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        attachScreenshot(named: "delete-confirm-landscape")
        cancel.click()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 5), "the confirm should dismiss on Cancel")
        XCTAssertTrue(app.buttons["songSheetCloseButton"].exists, "the sheet should stay open after Cancel")
        XCTAssertTrue(
            downloadedSongOpenButton(containing: songTitle, in: app).exists,
            "the song should still be in the grid after cancelling the confirm"
        )
    }

    /// Confirms the delete: the sheet closes and the Downloaded count drops.
    @MainActor
    private func confirmDelete(deleting deleteButton: XCUIElement, expectingCount count: String) throws {
        deleteButton.click()
        let confirm = app.buttons["songSheetDeleteConfirmButton"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.click()
        XCTAssertTrue(
            app.buttons["songSheetCloseButton"].waitForNonExistence(timeout: 10),
            "the sheet should close after a successful delete"
        )
        let countButton = app.buttons["songsSource.downloaded"]
        let countExpectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", count),
            object: countButton
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [countExpectation], timeout: 10),
            .completed,
            "the Downloaded count should become \(count); saw \(countButton.label)"
        )
    }

    /// Clicks the navigation Back control shared by both Scores detail levels.
    @MainActor
    private func clickScoresBack() throws {
        #if os(macOS)
        // Back rides the window toolbar on macOS (CI axtree-9: identifier
        // 'chevron.backward', label 'Back') — not a navigation-bar button like
        // on iPadOS.
        let back = waitForFirstExisting(
            [app.toolbars.buttons["chevron.backward"], app.toolbars.buttons["Back"]], timeout: 10)
        #else
        let back = waitForFirstExisting([
            app.navigationBars.buttons.matching(NSPredicate(format: "label == %@", "Back")).firstMatch,
            app.navigationBars.buttons.firstMatch
        ], timeout: 10)
        #endif
        XCTAssertNotNil(back, "the pushed score detail should offer a Back control")
        back?.click()
    }

    /// Returns from the pushed score list to the Scores root list: the pushed
    /// detail covers the root list, which is stripped from the AX tree, so
    /// only there is a "not in the list" check meaningful.
    @MainActor
    private func popBackToScoresList() throws {
        try clickScoresBack()
        #if os(macOS)
        // The root list must be repopulated before the D.6 absence assertions.
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "library-song-row-")).firstMatch.waitForExistence(timeout: 10),
            "the Scores root list should be back")
        #endif
        _ = try requireScoresContent(in: app, timeout: 10)
    }

    @MainActor
    func testDeletingASongWhoseScoresAreOpenBehindSurvivesScoresAndRelaunch() throws {
        #if !os(macOS)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        #endif
        try openSongsView(in: app)
        XCTAssertTrue(switchToDownloadedTab(app: app))
        XCTAssertEqual(app.buttons["songsSource.downloaded"].label, "Downloaded 8")

        // Leave Thunder Beat's Easy chart detail OPEN on the Scores tab —
        // one level deeper than its song list — with its seeded attempt visible.
        let songTitle = try openThunderBeatEasyChartDetail()

        // Back to Songs; open the same song's sheet.
        try tapDock("dock.songs", in: app)
        _ = try requireSongsContent(in: app, timeout: 10)
        try openSongSheet(containing: songTitle, in: app, timeout: 10)

        let deleteButton = app.buttons["songSheetDeleteButton"]
        XCTAssertTrue(deleteButton.waitForExistence(timeout: 5))

        // Cancel first: the confirm closes, the sheet and the song stay.
        try cancelDeleteConfirm(forSong: songTitle, deleting: deleteButton)

        // Delete for real: the sheet closes and the count drops by one.
        try confirmDelete(deleting: deleteButton, expectingCount: "Downloaded 7")

        // D.6 — Scores survives. The still-pushed chart detail must invalidate
        // itself before any Back press: no stale best score or attempt row.
        try tapDock("dock.scores", in: app)
        requireExactlyOneSelectedDock("dock.scores", in: app, timeout: 10)
        XCTAssertTrue(
            waitForStaticText(containing: "This chart is no longer available", in: app, timeout: 10),
            "the deleted chart's detail should reach its deleted state"
        )
        XCTAssertTrue(
            waitForNoElement(containing: "Play this chart to record a score", in: app, timeout: 5),
            "the deleted chart must not keep inviting play"
        )
        XCTAssertTrue(
            waitForNoElement(containing: "100% speed", in: app, timeout: 5),
            "the deleted chart's attempt must not stay visible"
        )
        XCTAssertTrue(
            waitForNoElement(containing: "204,310", in: app, timeout: 5),
            "the deleted chart's best score must not stay visible"
        )

        // Pop the chart detail to the deleted song's (now empty) list, then
        // pop that list and assert against the root list.
        try clickScoresBack()
        try requireStaticText(containing: "No charts available", in: app, timeout: 10)
        try popBackToScoresList()
        let deletedListRows = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS[c] %@",
            "library-song-row-", songTitle
        ))
        XCTAssertTrue(
            deletedListRows.firstMatch.waitForNonExistence(timeout: 10),
            "the deleted song must be gone from the Scores list"
        )
        XCTAssertEqual(
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Delete ")).count,
            0,
            "no Delete button may exist anywhere after a delete"
        )

        // Relaunch KEEPING data (-SkipSeed, no -ResetState): still gone, count unchanged.
        relaunchKeepingData()
        try openSongsView(in: app)
        XCTAssertTrue(switchToDownloadedTab(app: app))
        XCTAssertEqual(
            app.buttons["songsSource.downloaded"].label,
            "Downloaded 7",
            "the count must survive the relaunch unchanged"
        )
        XCTAssertTrue(
            downloadedSongOpenButton(containing: songTitle, in: app)
                .waitForNonExistence(timeout: 10),
            "the deleted song must stay deleted after the relaunch"
        )
    }

    // MARK: - macOS only: Clear Database Escape (runs in CI, not on this host)

    #if os(macOS)
    /// The existing Clear Database confirm still cancels on Escape without
    /// clearing: the confirm closes, and the Songs grid still lists the
    /// seeded Thunder Beat.
    @MainActor
    func testEscapeCancelsClearDatabaseConfirmWithoutClearing() throws {
        XCTAssertTrue(activateLaunchedAppWindow(in: app), "the launched app must have a window")
        let clearButton = app.buttons["Clear database (debug)"]
        XCTAssertTrue(clearButton.waitForExistence(timeout: 15))
        app.activate()
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        clearButton.click()

        let cancel = app.buttons["Cancel"]
        XCTAssertTrue(
            cancel.waitForExistenceAndHittable(on: self, timeout: 10),
            "the confirm must present a Cancel button"
        )
        XCTAssertTrue(app.buttons["Clear"].exists, "the confirm must present a Clear button")

        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 5), "Escape should dismiss the confirm")
        XCTAssertFalse(app.buttons["Clear"].exists, "the confirm must be fully gone after Escape")

        // Nothing was cleared: the Songs grid still lists Thunder Beat.
        try openSongsView(in: app)
        XCTAssertTrue(switchToDownloadedTab(app: app))
        XCTAssertTrue(
            app.buttons["Play Thunder Beat"].waitForExistence(timeout: 30),
            "Thunder Beat must still be listed after Escape cancelled the clear"
        )
    }
    #endif
}
