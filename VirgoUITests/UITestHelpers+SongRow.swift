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
        let card = downloadedSongCardOpenButton(containing: songTitle, in: app)
        let row = app.buttons.matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@ AND label CONTAINS[c] %@",
                "downloaded-song-row-",
                songTitle
            )
        ).firstMatch

        guard let control = waitForFirstExisting([card, row], timeout: timeout) else {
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

    /// Waits for the scores sheet's Done button (`chartScoresDoneButton`),
    /// taps it, and waits until it is gone (back inside the song sheet).
    func closeChartScoresWithDone(in app: XCUIApplication, timeout: TimeInterval = 5) throws {
        let done = app.buttons["chartScoresDoneButton"]
        XCTAssertTrue(
            done.waitForExistence(timeout: timeout),
            "the scores sheet should present a Done button (chartScoresDoneButton)"
        )
        done.click()
        XCTAssertTrue(
            done.waitForNonExistence(timeout: timeout),
            "Done should close the scores sheet"
        )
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

    /// Whole-app static texts reading `text` (label or value — macOS
    /// exposes Text strings as value), minus those inside the covered song
    /// sheet's trophy chips (`chartScoresEasy`/`Medium`; on macOS those
    /// chips carry their text only in the button label, so they are
    /// matched by `app.staticTexts` never): the remainder is the presented
    /// scores sheet's own header plus its attempt rows.
    @MainActor
    func scoreTexts(_ text: String, outsideCoveredChipsIn app: XCUIApplication) -> Int {
        let labeled = NSPredicate(format: "label == %@ OR value == %@", text, text)
        let covered = app.buttons["chartScoresEasy"].staticTexts.matching(labeled).count
            + app.buttons["chartScoresMedium"].staticTexts.matching(labeled).count
        return app.staticTexts.matching(labeled).count - covered
    }

    /// The List rows (attempt rows) containing both the score's text and the
    /// speed's text in the same row. The row cell itself has no combined
    /// label — SwiftUI keeps its four texts as separate static texts — so
    /// the pairing is checked against the row's subtree, which independent
    /// whole-app queries cannot prove. Label-or-value matching: macOS
    /// exposes the row texts as value.
    @MainActor
    func attemptRows(score: String, speed: String, in app: XCUIApplication) -> [XCUIElement] {
        app.cells.allElementsBoundByIndex.filter { row in
            row.staticTexts.matching(textContainsPredicate(score)).firstMatch.exists
                && row.staticTexts.matching(textContainsPredicate(speed)).firstMatch.exists
        }
    }
}
