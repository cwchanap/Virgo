//
//  UITestHelpers+SongRow.swift
//  VirgoUITests
//
//  Title-scoped song navigation, so a global `firstMatch` cannot open the
//  wrong song while the search filter is still applying.
//

import XCTest

extension XCTestCase {
    /// Opens the difficulty picker for the song matching `songTitle` and waits
    /// for it: the card's title button in the wide grid, or the whole row in
    /// the narrow list.
    func expandSongRow(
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

        XCTAssertTrue(
            waitForStaticText(containing: "Select Difficulty", in: app, timeout: timeout),
            "Difficulty selector should appear after opening \(songTitle)",
            file: file, line: line
        )
    }
}
