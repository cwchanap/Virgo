//
//  SongSheetWalkthroughUITests.swift
//  VirgoUITests
//
//  VIRGO-39 final fix wave (dispatch B): UI coverage for the live-walkthrough
//  items no other suite covered — Play leaving the sheet (plan D.3), a preview
//  started in the sheet surviving its close (D.4), deleting a song whose
//  scores are open behind (D.5/D.6), and the macOS-only Escape cancel of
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

    // MARK: - D.5/D.6 Delete with the song open in Scores behind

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

    @MainActor
    func testDeletingASongWhoseScoresAreOpenBehindSurvivesScoresAndRelaunch() throws {
        #if !os(macOS)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        #endif
        try openSongsView(in: app)
        XCTAssertTrue(switchToDownloadedTab(app: app))
        XCTAssertEqual(app.buttons["songsSource.downloaded"].label, "Downloaded 8")

        // Leave Thunder Beat open in Scores. A narrow Mac window starts on the list, so open it there.
        let songTitle = "Thunder Beat"
        try tapDock("dock.scores", in: app)
        _ = try requireScoresContent(in: app, timeout: 10)
        app.buttons["scores-song-row-\(songTitle)"].click()
        requireScores(of: songTitle, on: "Easy", in: app)
        XCTAssertTrue(
            scoresAttempts(startingWith: "Best score 204,310, combo", in: app).firstMatch.waitForExistence(timeout: 5)
        )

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

        // D.6 — Scores survives. No other seeded song has attempts, so the empty state is left.
        try tapDock("dock.scores", in: app)
        requireExactlyOneSelectedDock("dock.scores", in: app, timeout: 10)
        let pickBeat = app.buttons["scoresPickBeatButton"]
        XCTAssertTrue(pickBeat.waitForExistence(timeout: 10), "Scores should have nothing left to show")
        XCTAssertFalse(app.buttons["scoresPlayButton"].exists, "the deleted song must not keep inviting play")
        XCTAssertFalse(scoresAttempts(startingWith: "Best score 204,310", in: app).firstMatch.exists)
        XCTAssertEqual(
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Delete ")).count,
            0,
            "no Delete button may exist anywhere after a delete"
        )
        pickBeat.click()
        _ = try requireSongsContent(in: app, timeout: 10)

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
