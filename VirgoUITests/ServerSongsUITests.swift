//
//  ServerSongsUITests.swift
//  VirgoUITests
//
//  Created by Chan Wai Chan on 29/6/2025.
//

import XCTest

final class ServerSongsUITests: XCTestCase {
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

    override func tearDownWithError() throws {
        app?.terminate()
    }

    /// With no server to reach and nothing cached, the Server list shows the refresh bar.
    /// The refresh itself is left to the hosted tests: this bar is there before and after it.
    @MainActor
    func testServerTabOfflineShowsTheRefreshBar() throws {
        try openSongsView(in: app)
        XCTAssertTrue(switchToServerTab(app: app))

        XCTAssertTrue(waitForStaticText(containing: "Couldn’t refresh the catalog.", in: app, timeout: 15))
        XCTAssertTrue(waitForStaticText(containing: "Check your connection and try again.", in: app))
        XCTAssertTrue(app.buttons["Try again"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testSongsTabSearchFunctionality() throws {
        try openSongsView(in: app)

        // Test search in Downloaded tab
        XCTAssertTrue(switchToDownloadedTab(app: app))
        
        let searchField = app.textFields["searchField"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        
        // Test search functionality
        searchField.click()
        searchField.typeText("test")
        
        // Verify clear button appears
        let clearButton = app.buttons["clearSearchButton"]
        XCTAssertTrue(clearButton.waitForExistence(timeout: 3))
        
        // Test clear functionality
        clearButton.click()
        XCTAssertTrue(clearButton.waitForNonExistence(timeout: 3))
        
        // Test search in Server tab
        XCTAssertTrue(switchToServerTab(app: app))
        
        // Search should work in server tab too
        searchField.click()
        searchField.typeText("server")
        XCTAssertTrue(clearButton.waitForExistence(timeout: 3))
        
        clearButton.click()
        XCTAssertTrue(clearButton.waitForNonExistence(timeout: 3))
    }
    
    @MainActor
    func testSongsTabSongCounter() throws {
        try openSongsView(in: app)
        XCTAssertTrue(switchToDownloadedTab(app: app))

        // Both totals are always visible and do not depend on the source shown.
        let downloaded = app.buttons["songsSource.downloaded"]
        let server = app.buttons["songsSource.server"]
        XCTAssertEqual(downloaded.label, "Downloaded 8")
        XCTAssertTrue(server.label.hasPrefix("Server "))

        XCTAssertTrue(switchToServerTab(app: app))
        XCTAssertEqual(downloaded.label, "Downloaded 8")
    }
}
