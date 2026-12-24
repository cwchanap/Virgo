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
        app.launch()
        dismissSetupAssistantIfPresent(returningTo: app)
    }

    override func tearDownWithError() throws {
        app?.terminate()
    }

    private func requireRefreshButton(timeout: TimeInterval = 5) throws -> XCUIElement {
        guard let button = waitForFirstExisting([
            app.buttons["refreshServerSongsButton"],
            app.buttons["Refresh server songs"],
            app.buttons["arrow.clockwise"]
        ], timeout: timeout) else {
            XCTFail("Refresh button should exist")
            throw UITestFailure.elementNotFound("Refresh server songs")
        }
        return button
    }

    private func waitForEnabled(_ element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
        let enabledPredicate = NSPredicate(format: "enabled == true")
        let enabledExpectation = expectation(for: enabledPredicate, evaluatedWith: element)
        return XCTWaiter.wait(for: [enabledExpectation], timeout: timeout) == .completed
    }

    @MainActor
    func testServerSongsTab() throws {
        try openSongsView(in: app)

        // Switch to Server tab
        XCTAssertTrue(switchToServerTab(app: app))

        // Verify refresh button exists
        let refreshButton = try requireRefreshButton()
        XCTAssertTrue(waitForEnabled(refreshButton))

        // Test refresh functionality
        refreshButton.click()

        XCTAssertTrue(waitForServerContent(in: app))
    }
    
    @MainActor
    func testServerSongsEmptyState() throws {
        try openSongsView(in: app)

        // Switch to Server tab
        XCTAssertTrue(switchToServerTab(app: app))
        
        // Wait for loading to complete and verify empty state (assuming no server connection)
        // Wait for either empty state or songs to appear after network request
        let emptyStateAppeared = waitForStaticText(containing: "No Server Songs", in: app, timeout: 8)
        let songsAppeared = app.buttons["Download"].firstMatch.waitForExistence(timeout: 8)
        
        XCTAssertTrue(
            emptyStateAppeared || songsAppeared,
            "Either empty state or songs should appear after network request"
        )
        
        if emptyStateAppeared {
            XCTAssertTrue(
                waitForStaticText(containing: "No Server Songs", in: app),
                "Empty state text should be visible"
            )
            XCTAssertTrue(
                waitForStaticText(containing: "Tap the refresh button to load songs from the server", in: app),
                "Instruction text should be visible"
            )
        }
    }
    
    @MainActor
    func testServerSongsRefreshButton() throws {
        try openSongsView(in: app)

        // Switch to Server tab
        XCTAssertTrue(switchToServerTab(app: app))

        let refreshButton = try requireRefreshButton()
        XCTAssertTrue(waitForEnabled(refreshButton))

        // Test refresh button tap
        refreshButton.click()

        XCTAssertTrue(waitForServerContent(in: app))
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
