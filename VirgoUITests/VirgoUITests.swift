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
        // Layout-aware BPM check: row layout shows "N BPM" as a staticText,
        // card-grid layout wraps tempo info inside the card button (TempoMark
        // exposes "Tempo N beats per minute" via accessibilityLabel).
        XCTAssertTrue(
            waitForStaticText(containing: "BPM", in: app, timeout: 5) ||
            waitForStaticText(containing: "Tempo", in: app, timeout: 5),
            "BPM or tempo info should be visible"
        )
        // Layout-aware difficulty check: row layout shows difficulty as a
        // staticText, card-grid layout wraps it in the card button (DifficultyPips
        // exposes "medium difficulty" via accessibilityLabel).
        XCTAssertTrue(
            waitForStaticText(containing: "Medium", in: app, timeout: 5) ||
            waitForStaticText(containing: "difficulty", in: app, timeout: 5),
            "Difficulty info should be visible"
        )

        // Verify at least one play button exists
        try requireControl(named: "Play", in: app, timeout: 5)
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

        // Clear search - try different approaches
        if app.buttons["Clear text"].exists {
            app.buttons["Clear text"].click()
        } else {
            // Use the clear button with accessibility identifier
            let clearButton = app.buttons["clearSearchButton"]
            if clearButton.waitForExistence(timeout: 2) {
                clearButton.click()
            } else {
                searchField.clearAndEnterText("")
            }
        }

        // Wait for all tracks to return after clearing search (header count;
        // lazy grid rows below the fold are not in the AX tree).
        XCTAssertTrue(
            waitForStaticText(containing: "8 songs available", in: app, timeout: 5),
            "All tracks should be visible after clearing search"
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

        // Scores opens today's Downloaded Songs library (LibraryView).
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
    /// (Metronome), and the pushed Input detail (Settings). Back pops
    /// the Input detail only — never the shell.
    @MainActor
    func testDestinationStateSurvivesDockSwitches() throws {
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

        // Push the Input detail inside Settings.
        try pushInputDetail()

        // Away and back: metronome BPM kept, Input detail still pushed
        // (no stale Settings-list title in the AX tree meanwhile).
        try tapDock("dock.metronome", in: app)
        _ = try requireMetronomeContent(in: app)
        XCTAssertTrue(
            waitForStaticText(containing: "130", in: app, timeout: 10),
            "Non-default BPM should survive destination switches"
        )
        try tapDock("dock.settings", in: app)
        // ACTIVE switch-back proof: dock.settings selected AND the Input
        // detail marker hittable — existence alone would also match the
        // retained hidden Input detail.
        _ = try requireActiveStaticText(
            "dock.settings", containing: "Keyboard Mapping", in: app, timeout: 5
        )

        // Back pops the detail, not the shell.
        #if os(macOS)
        _ = try tapControl(named: "Back", in: app, timeout: 5)
        #else
        app.navigationBars.buttons.firstMatch.click()
        #endif
        _ = try requireSettingsContent(in: app, timeout: 5)
        XCTAssertTrue(
            waitForNoElement(containing: "Keyboard Mapping", in: app, timeout: 5),
            "Back should pop the Input detail"
        )
        _ = try requireDock(in: app, timeout: 5)
    }

    /// Switches to Metronome and raises BPM 120 -> 130 via the +10 button.
    private func setNonDefaultBPM() throws {
        try tapDock("dock.metronome", in: app)
        _ = try requireMetronomeContent(in: app)
        // The settings card sits inside MetronomeView's ScrollView: on a
        // short macOS window the +10 row can start below the scroll
        // viewport fold, where a synthesized tap lands on the clipped
        // area and never reaches the button (CI 2026-12-15). Swipe the
        // scroll content up from its visible header first (a no-op when
        // everything already fits, e.g. iPad), then tap the re-found
        // button. The 130 assertion itself is unchanged.
        let header = app.staticTexts.matching(textContainsPredicate("Perfect your timing")).firstMatch
        if header.exists {
            header.swipeUp()
        }
        let plus10Button = app.buttons["+10"]
        XCTAssertTrue(plus10Button.waitForExistence(timeout: 5), "Metronome +10 button should exist")
        plus10Button.click()
        XCTAssertTrue(
            waitForStaticText(containing: "130", in: app, timeout: 10),
            "BPM should show the non-default 130 after +10"
        )
    }

    /// Pushes Settings -> Input. The detail's top heading ("Keyboard
    /// Mapping") is the push marker: the Reset row sits below the fold
    /// of its ScrollView and may not be realized until scrolled to.
    private func pushInputDetail() throws {
        try tapDock("dock.settings", in: app)
        _ = try requireSettingsContent(in: app)
        let inputRowPredicate = NSPredicate(
            format: "label CONTAINS[c] %@", "Configure keyboard and MIDI mappings"
        )
        guard let inputRow = waitForFirstExisting([
            app.links.matching(inputRowPredicate).firstMatch,
            app.buttons.matching(inputRowPredicate).firstMatch,
            app.descendants(matching: .any).matching(inputRowPredicate).firstMatch
        ], timeout: 5) else {
            XCTFail("Input Settings row should exist")
            return
        }
        // Tap the row TITLE, not the full-width button center: the
        // center lands on empty row space over the LedgerRow slab and
        // does not activate the NavigationLink on iOS (observed on the
        // iPad simulator: synthesized center tap, no push).
        inputRow.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5)).click()
        _ = try requireActiveStaticText(
            "dock.settings", containing: "Keyboard Mapping", in: app, timeout: 5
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
