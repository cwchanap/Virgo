//
//  VirgoUITests.swift
//  VirgoUITests
//
//  Created by Chan Wai Chan on 29/6/2025.
//

import XCTest

final class VirgoUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.

        // In UI tests it is usually best to stop immediately when a failure occurs.
        continueAfterFailure = false
        installSystemDialogHandlers()
        dismissSetupAssistantIfPresent()

        // Add custom launch argument to distinguish UI tests from unit tests
        // ContentView.isUITesting checks for this argument
        app = XCUIApplication()
        app.launchArguments.append("-UITesting")
        app.launchArguments.append("-ResetState")

        // In UI tests it's important to set the initial state - such as interface orientation - required for your tests before they run. The setUp method is a good place to do this.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    @MainActor
    func testMainMenuNavigation() throws {
        app.launch()
        dismissSetupAssistantIfPresent(returningTo: app)

        // The launch must reach a visible main window (rapid launch/terminate
        // cycles in this suite would otherwise leave the app windowless).
        XCTAssertTrue(activateLaunchedAppWindow(in: app, timeout: 10))

        // Verify main menu elements are present. The hero sticker combines its
        // children into one accessibility element, so query the preserved
        // `logoText` identifier rather than a VIRGO static text.
        XCTAssertTrue(app.descendants(matching: .any)["logoText"].waitForExistence(timeout: 10))
        XCTAssertTrue(waitForStaticText(containing: "Read the notes. Hit the drums. Get a score.", in: app))
        let startControl = waitForFirstExisting(
            [app.buttons["startButton"], app.buttons["Start"]],
            timeout: 5
        )
        XCTAssertNotNil(startControl)

        // Tap start button to navigate to content view. Activate first: a
        // screen-coordinate click on a background app's window only activates
        // it and never reaches the button.
        app.activate()
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        try XCTUnwrap(startControl).click()

        // Wait for navigation to complete and verify Songs CONTENT (not
        // dock text) is shown, with the shell and dock mounted.
        _ = try requireSongsContent(in: app, timeout: 10)
        _ = try requireDock(in: app, timeout: 5)
        requireExactlyOneSelectedDock("dock.songs", in: app, timeout: 5)

        // Start is one-way: once started (and startup seeding has settled),
        // the start screen is gone for this menu instance.
        XCTAssertTrue(app.buttons["startButton"].waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testDrumTracksListDisplay() throws {
        app.launch()
        dismissSetupAssistantIfPresent(returningTo: app)

        // Navigate to songs
        try openSongsView(in: app)

        // Filter first: the seeded grid is lazy and its fetch order is
        // unspecified, so Thunder Beat may sit below the fold and be absent
        // from the AX tree until the filter brings it in.
        let searchField = app.textFields["searchField"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.click()
        searchField.typeText("Thunder")
        app.typeKey("\u{1B}", modifierFlags: [])

        // Wait for tracks to load. Seeded rows surface well after the
        // search field on loaded macOS CI runners (AX snapshots lag while
        // relationship loads run; observed ~11s on 2026-12-15), so allow
        // 30s for the same existence assertion.
        try requireStaticText(containing: "Thunder Beat", in: app, timeout: 30)

        // Verify sample track details are displayed
        try requireStaticText(containing: "Rock Masters", in: app, timeout: 5)
        // The BPM is the preview button's value.
        let preview = app.buttons["No preview for Thunder Beat"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        XCTAssertEqual(preview.value as? String, "140 BPM")
        // The card's pads are one element that names the levels.
        XCTAssertTrue(
            waitForStaticText(containing: "Medium", in: app, timeout: 5),
            "Difficulty info should be visible"
        )

        // Play's label names the song.
        try requireControl(named: "Play Thunder Beat", in: app, timeout: 5)
    }

    @MainActor
    func testSearchFunctionality() throws {
        app.launch()
        dismissSetupAssistantIfPresent(returningTo: app)
        try openSongsView(in: app)

        let searchField = app.textFields["searchField"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))

        // Test search by title. Filter first: the seeded grid is lazy and
        // its fetch order is unspecified, so Thunder Beat may sit below the
        // fold and be absent from the AX tree until the filter brings it in.
        searchField.click()
        searchField.typeText("Thunder")

        // Unfocus the search field so XCUITest doesn't block on app
        // synchronization while the TextField is in an editing state.
        // On macOS, Escape unfocuses the active text field.
        app.typeKey("\u{1B}", modifierFlags: [])

        // Wait for tracks to load and search results to update (30s: seeded
        // rows surface late on loaded macOS CI runners — see
        // testDrumTracksListDisplay).
        XCTAssertTrue(waitForStaticText(containing: "Thunder Beat", in: app, timeout: 30))

        // Only the match is on screen. Play's label names each card's song.
        let otherSongs = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@ AND label != %@", "Play ", "Play Thunder Beat")
        ).firstMatch
        XCTAssertTrue(otherSongs.waitForNonExistence(timeout: 5))

        app.buttons["clearSearchButton"].click()

        XCTAssertTrue(
            otherSongs.waitForExistence(timeout: 5),
            "The other songs should be back after clearing the search"
        )

        // Test search by artist - search for "Smooth" which exists in Jazz Groove
        searchField.click()
        searchField.typeText("Smooth")
        app.typeKey("\u{1B}", modifierFlags: [])

        // Wait for search to filter results
        XCTAssertTrue(waitForStaticText(containing: "Jazz Groove", in: app, timeout: 5))
    }

    @MainActor
    func testGameplayViewNavigation() throws {
        app.launch()
        dismissSetupAssistantIfPresent(returningTo: app)
        try openGameplay(in: app)

        // Verify we're in gameplay view - check for unique gameplay elements
        try requireStaticText(containing: "Thunder Beat", in: app)
        try requireStaticText(containing: "Rock Masters", in: app)

        // Verify playback controls exist
        try requireGameplayPlayPauseControl(in: app)
        try requireGameplayRestartControl(in: app)

        // Test back navigation
        try tapBackFromGameplay(in: app)

        // Wait for navigation back to complete by checking Songs content
        _ = try requireSongsContent(in: app, timeout: 10)
        XCTAssertTrue(
            waitForSingleShell(in: app, timeout: 5),
            "Exactly one shell should return after gameplay dismissal"
        )
    }

    @MainActor
    func testTabNavigation() throws {
        app.launch()
        dismissSetupAssistantIfPresent(returningTo: app)
        try openSongsView(in: app)

        // The shell container `appTabShell` (children: .contain) holds the
        // four independently queryable dock buttons; Start opens Songs, so
        // exactly dock.songs starts selected.
        _ = try requireDock(in: app)
        requireExactlyOneSelectedDock("dock.songs", in: app)

        // Tap all four dock IDs, waiting for destination CONTENT (unique
        // body text) rather than dock labels, which exist everywhere.
        try tapDock("dock.metronome", in: app)
        _ = try requireMetronomeContent(in: app)
        requireExactlyOneSelectedDock("dock.metronome", in: app)

        try tapDock("dock.scores", in: app)
        _ = try requireScoresContent(in: app)
        requireExactlyOneSelectedDock("dock.scores", in: app)

        try tapDock("dock.settings", in: app)
        _ = try requireSettingsContent(in: app)
        requireExactlyOneSelectedDock("dock.settings", in: app)

        try tapDock("dock.songs", in: app)
        _ = try requireSongsContent(in: app)
        requireExactlyOneSelectedDock("dock.songs", in: app)

        #if os(macOS)
        // Cmd-1…4 are real key events on the dock buttons themselves.
        pressDockShortcut(2, in: app)
        _ = try requireMetronomeContent(in: app)
        requireExactlyOneSelectedDock("dock.metronome", in: app)

        pressDockShortcut(3, in: app)
        _ = try requireScoresContent(in: app)
        requireExactlyOneSelectedDock("dock.scores", in: app)

        pressDockShortcut(4, in: app)
        _ = try requireSettingsContent(in: app)
        requireExactlyOneSelectedDock("dock.settings", in: app)

        pressDockShortcut(1, in: app)
        _ = try requireSongsContent(in: app)
        requireExactlyOneSelectedDock("dock.songs", in: app)
        #endif

        // No Profile route and no native tab bar anywhere in the shell.
        let profileQuery = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == %@ OR label == %@", "Profile", "Profile")
        )
        XCTAssertEqual(profileQuery.count, 0, "Profile must not be reachable from the shell")
        XCTAssertEqual(app.tabBars.count, 0, "The shell must not use a native tab bar")
    }

    /// Switching away and back retains each destination's live state:
    /// typed search + Server subtab (Songs), non-default BPM
    /// (Metronome), and the open section (Settings).
    @MainActor
    func testDestinationStateSurvivesDockSwitches() throws {
        app.useUnreachableCatalog()
        app.launch()
        dismissSetupAssistantIfPresent(returningTo: app)
        try openSongsView(in: app)

        // Typed search in Songs.
        let searchField = app.textFields["searchField"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.click()
        searchField.typeText("Thunder")
        app.typeKey("\u{1B}", modifierFlags: [])

        // Server subtab inside Songs.
        XCTAssertTrue(switchToServerTab(app: app), "Server subtab should open")

        // Non-default BPM in Metronome (120 -> 130 via +10).
        try setNonDefaultBPM()

        // Back in Songs: search text and Server subtab are retained.
        try tapDock("dock.songs", in: app)
        _ = try requireSongsContent(in: app)
        let retainedSearch = searchField.value as? String
        XCTAssertTrue(
            retainedSearch?.contains("Thunder") == true,
            "Typed search should survive destination switches; got \(retainedSearch ?? "nil")"
        )
        XCTAssertTrue(
            app.buttons["refreshServerSongsButton"].waitForExistence(timeout: 5),
            "Server subtab should be retained after switching away and back"
        )

        // Settings opens on Input; open another section.
        try tapDock("dock.settings", in: app)
        _ = try requireSettingsContent(in: app)
        XCTAssertTrue(app.buttons["settings.input"].isSelected, "Settings should open on Input")
        try tapControl(named: "settings.drumNotation", in: app)
        XCTAssertTrue(app.buttons["drumNotationReset"].waitForExistence(timeout: 5))

        // Away and back: metronome BPM kept, the section still open.
        try tapDock("dock.metronome", in: app)
        _ = try requireMetronomeContent(in: app)
        XCTAssertTrue(
            waitForStaticText(containing: "130", in: app, timeout: 10),
            "Non-default BPM should survive destination switches"
        )
        try tapDock("dock.settings", in: app)
        _ = try requireSettingsContent(in: app, timeout: 5)
        XCTAssertTrue(app.buttons["settings.drumNotation"].isSelected, "The open section should survive")
        XCTAssertTrue(app.buttons["drumNotationReset"].isHittable)
        _ = try requireDock(in: app, timeout: 5)
    }

    #if os(macOS)
    /// Sets, replaces, clears and resets keys. With `-UITesting` the mappings are in a store of their own,
    /// so those the app had before stay.
    @MainActor
    func testSetReplaceClearAndResetKeys() throws {
        app.launch()
        dismissSetupAssistantIfPresent(returningTo: app)
        try openSongsView(in: app)
        try tapDock("dock.settings", in: app)
        _ = try requireSettingsContent(in: app)

        func expect(_ drum: String, _ label: String, line: UInt = #line) {
            let chip = app.buttons["inputKey-\(drum)"]
            let hasLabel = NSPredicate(format: "label == %@", label)
            let shown = XCTNSPredicateExpectation(predicate: hasLabel, object: chip)
            let result = XCTWaiter.wait(for: [shown], timeout: 5)
            XCTAssertEqual(result, .completed, "“\(chip.label)” instead of “\(label)”", line: line)
        }
        func listen(_ drum: String, _ name: String) throws {
            try tapControl(named: "inputKey-\(drum)", in: app)
            expect(drum, "\(name), Press a key…")
        }
        func reset() throws {
            try tapControl(named: "inputReset", in: app)
            try tapControl(named: "inputResetConfirm", in: app)
            XCTAssertTrue(app.buttons["inputResetConfirm"].waitForNonExistence(timeout: 5))
        }
        // `-ResetState` keeps the settings.
        try reset()

        try listen("drum_hihat_pedal", "Hi-Hat Pedal")
        app.typeKey("p", modifierFlags: [])
        expect("drum_hihat_pedal", "Hi-Hat Pedal, key P")

        for (button, hiHat, snare) in [
            ("inputConflictCancel", "key J", "key F"), ("inputReplace", "key F", "no key")
        ] {
            try listen("drum_hihat", "Hi-Hat")
            app.typeKey("f", modifierFlags: [])
            XCTAssertTrue(waitForStaticText(containing: "F is already used by Snare.", in: app, timeout: 5))
            try tapControl(named: button, in: app)
            expect("drum_hihat", "Hi-Hat, \(hiHat)")
            expect("drum_snare", "Snare, \(snare)")
        }

        try listen("drum_hihat", "Hi-Hat")
        app.typeKey("\u{1B}", modifierFlags: [])
        expect("drum_hihat", "Hi-Hat, key F")
        try listen("drum_hihat", "Hi-Hat")
        try tapControl(named: "inputClear", in: app)
        expect("drum_hihat", "Hi-Hat, no key")

        try tapDock("dock.songs", in: app)
        _ = try requireSongsContent(in: app)
        try tapDock("dock.settings", in: app)
        expect("drum_hihat", "Hi-Hat, no key")
        expect("drum_hihat_pedal", "Hi-Hat Pedal, key P")

        try reset()
        expect("drum_hihat", "Hi-Hat, key J")
        expect("drum_snare", "Snare, key F")
        expect("drum_hihat_pedal", "Hi-Hat Pedal, no key")
    }
    #endif

    /// Drags the snare up and resets every drum. With `-UITesting` the positions are in a store of their
    /// own, so those the app had before stay.
    @MainActor
    func testMoveDrumAndReset() throws {
        app.launch()
        dismissSetupAssistantIfPresent(returningTo: app)
        try openSongsView(in: app)
        try tapDock("dock.settings", in: app)
        _ = try requireSettingsContent(in: app)
        try tapControl(named: "settings.drumNotation", in: app)

        func reset() throws {
            try tapControl(named: "drumNotationReset", in: app)
            try tapControl(named: "drumNotationResetConfirm", in: app)
            XCTAssertTrue(app.buttons["drumNotationResetConfirm"].waitForNonExistence(timeout: 5))
        }
        let snare = app.descendants(matching: .any)["drumStaff-drum_snare"]
        XCTAssertTrue(snare.waitForExistence(timeout: 5))
        try reset()
        XCTAssertEqual(snare.value as? String, "Third line")

        let start = snare.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.2, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -25)))
        let moved = try XCTUnwrap(snare.value as? String)
        XCTAssertNotEqual(moved, "Third line", "The snare should follow the drag")

        // The section opens again with the stored position.
        try tapControl(named: "settings.appearance", in: app)
        XCTAssertTrue(app.buttons["appearance-system"].waitForExistence(timeout: 5))
        try tapControl(named: "settings.drumNotation", in: app)
        XCTAssertTrue(snare.waitForExistence(timeout: 5))
        XCTAssertEqual(snare.value as? String, moved)

        try reset()
        XCTAssertEqual(snare.value as? String, "Third line")
    }

    /// In the default window, Play and +10 are on screen without scrolling.
    @MainActor
    func testMetronomePlayAndStop() throws {
        app.launch()
        dismissSetupAssistantIfPresent(returningTo: app)
        try openSongsView(in: app)
        try setNonDefaultBPM()

        let play = try requireControl(named: "metronomePlayButton", in: app)
        XCTAssertTrue(play.isHittable, "Play should be on screen without scrolling")
        XCTAssertEqual(play.label, "Play")
        let playingPad = app.descendants(matching: .any)
            .matching(textContainsPredicate(", playing")).firstMatch
        XCTAssertFalse(playingPad.exists)

        play.click()
        XCTAssertTrue(playingPad.waitForExistence(timeout: 5), "A pad should be lit while playing")
        XCTAssertEqual(play.label, "Stop")

        play.click()
        XCTAssertTrue(playingPad.waitForNonExistence(timeout: 5), "No pad should be lit after Stop")
        XCTAssertEqual(play.label, "Play")
    }

    /// Switches to Metronome and raises BPM 120 -> 130 via the +10 button.
    private func setNonDefaultBPM() throws {
        try tapDock("dock.metronome", in: app)
        _ = try requireMetronomeContent(in: app)
        try tapControl(named: "metronomeStep10", in: app)
        XCTAssertTrue(
            waitForStaticText(containing: "130", in: app, timeout: 10),
            "BPM should show the non-default 130 after +10"
        )
    }

    @MainActor
    func testLaunchPerformance() throws {
        // This measures how long it takes to launch your application.
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            app.launch()
            app.terminate()
        }
    }
}
