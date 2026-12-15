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
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["startButton"].exists)

        // Tap start button to navigate to content view. Activate first: a
        // screen-coordinate click on a background app's window only activates
        // it and never reaches the button.
        app.activate()
        try tapControl(named: "Start", in: app)

        // Wait for navigation to complete and verify we're in the songs view
        XCTAssertTrue(app.staticTexts["Songs"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.textFields["searchField"].waitForExistence(timeout: 5))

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

        // Wait for tracks to load with longer timeout
        try requireStaticText(containing: "Thunder Beat", in: app, timeout: 10)

        // Verify sample tracks are displayed
        try requireStaticText(containing: "Thunder Beat", in: app, timeout: 5)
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

        // Wait for tracks to load
        try requireStaticText(containing: "Thunder Beat", in: app, timeout: 10)

        let searchField = app.textFields["searchField"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))

        // Test search by title
        searchField.tap()
        searchField.typeText("Thunder")

        // Unfocus the search field so XCUITest doesn't block on app
        // synchronization while the TextField is in an editing state.
        // On macOS, Escape unfocuses the active text field.
        app.typeKey("\u{1B}", modifierFlags: [])

        // Wait for search results to update - Thunder Beat should still be visible
        XCTAssertTrue(waitForStaticText(containing: "Thunder Beat", in: app, timeout: 5))

        // Clear search - try different approaches
        if app.buttons["Clear text"].exists {
            app.buttons["Clear text"].tap()
        } else {
            // Use the clear button with accessibility identifier
            let clearButton = app.buttons["clearSearchButton"]
            if clearButton.waitForExistence(timeout: 2) {
                clearButton.tap()
            } else {
                searchField.clearAndEnterText("")
            }
        }

        // Wait for all tracks to be visible again after clearing search
        let thunderBeatVisible = waitForStaticText(containing: "Thunder Beat", in: app, timeout: 5)
        let jazzGrooveVisible = waitForStaticText(containing: "Jazz Groove", in: app, timeout: 5)
        XCTAssertTrue(thunderBeatVisible && jazzGrooveVisible, "All tracks should be visible after clearing search")

        // Test search by artist - search for "Smooth" which exists in Jazz Groove
        searchField.tap()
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

        // Wait for navigation back to complete by checking for songs list
        XCTAssertTrue(app.staticTexts["Songs"].waitForExistence(timeout: 10))

        // Verify we're back on the tracks list by checking for search field
        XCTAssertTrue(app.textFields["searchField"].exists)
    }

    @MainActor
    func testTabNavigation() throws {
        app.launch()
        dismissSetupAssistantIfPresent(returningTo: app)
        try openSongsView(in: app)

        // Test tab navigation
        try requireControl(named: "Songs", in: app)
        try requireControl(named: "Metronome", in: app)
        try requireControl(named: "Library", in: app)
        try requireControl(named: "Settings", in: app)
        try requireControl(named: "Profile", in: app)

        // Test switching tabs
        try tapControl(named: "Metronome", in: app)
        XCTAssertTrue(app.staticTexts["Metronome"].exists)

        try tapControl(named: "Library", in: app)
        XCTAssertTrue(app.staticTexts["Downloaded Songs"].exists)

        try tapControl(named: "Settings", in: app)
        XCTAssertTrue(app.staticTexts["Settings"].exists)

        try tapControl(named: "Profile", in: app)
        XCTAssertTrue(app.staticTexts["Profile"].exists)

        // Return to songs tab
        try tapControl(named: "Songs", in: app)
        XCTAssertTrue(app.staticTexts["Songs"].exists)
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
