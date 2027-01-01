//
//  UITestHelpers+SongRow.swift
//  VirgoUITests
//
//  Title-scoped song navigation, so a global `firstMatch` cannot open the
//  wrong song while the search filter is still applying. Also the song-sheet
//  wait/close helpers (VIRGO-39).
//

import XCTest

extension XCTestCase {
    /// Attaches a full-screen screenshot to the test's result, kept always so
    /// failures and passes both carry the visual state.
    func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Opens the song sheet for the song matching `songTitle` and waits for
    /// it: the card's title button in the wide grid, or the whole row in
    /// the narrow list.
    func openSongSheet(
        containing songTitle: String,
        in app: XCUIApplication,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let control = downloadedSongOpenButton(containing: songTitle, in: app)
        guard control.waitForExistence(timeout: timeout) else {
            XCTFail("Expected a card or row for song \"\(songTitle)\"", file: file, line: line)
            throw UITestFailure.elementNotFound("card or row for \(songTitle)")
        }
        control.click()

        try waitForSongSheet(in: app, timeout: timeout, file: file, line: line)
    }

    /// Waits for the song sheet to be open — its Close button exists — and
    /// returns that button.
    @discardableResult
    func waitForSongSheet(
        in app: XCUIApplication,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> XCUIElement {
        let close = app.buttons["songSheetCloseButton"]
        guard close.waitForExistence(timeout: timeout) else {
            XCTFail(
                "Expected the song sheet's Close button (songSheetCloseButton) to exist",
                file: file,
                line: line
            )
            throw UITestFailure.elementNotFound("songSheetCloseButton")
        }
        return close
    }

    /// Closes the song sheet with its Close button and waits until it is gone.
    func closeSongSheet(in app: XCUIApplication, timeout: TimeInterval = 5) throws {
        let close = try waitForSongSheet(in: app, timeout: timeout)
        close.click()
        XCTAssertTrue(
            close.waitForNonExistence(timeout: timeout),
            "the song sheet should dismiss on Close"
        )
    }

    /// Waits until Scores shows `title` open on `difficulty`, with its chart's Play enabled.
    func requireScores(
        of title: String,
        on difficulty: String,
        in app: XCUIApplication,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let play = app.buttons.matching(NSPredicate(
            format: "identifier == %@ AND label BEGINSWITH %@ AND enabled == true",
            "scoresPlayButton", "Play \(title), \(difficulty), level "
        )).firstMatch
        XCTAssertTrue(
            play.waitForExistence(timeout: timeout),
            "Scores should show \(title) on \(difficulty)",
            file: file,
            line: line
        )
    }

    /// The attempts listed in Scores whose VoiceOver sentence starts with `text`.
    func scoresAttempts(startingWith text: String, in app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", text))
    }

    /// The song-sheet trophy chip's drawn text: on macOS the chip is one
    /// button carrying its text only in the label (no child static texts,
    /// per the real-macOS-ui-tests axtree-5 dump), so the label must contain
    /// the fragment; on iPad the drawn static text must exist.
    @MainActor
    func requireChipDrawsText(
        _ chip: XCUIElement,
        macOSLabelFragment: String,
        iPadDrawnText: String
    ) {
        #if os(macOS)
        XCTAssertTrue(
            chip.label.contains(macOSLabelFragment),
            "the chip's label should carry \(macOSLabelFragment)"
        )
        #else
        XCTAssertTrue(
            chip.staticTexts[iPadDrawnText].waitForExistence(timeout: 5),
            "the chip should draw \(iPadDrawnText)"
        )
        #endif
    }
}
