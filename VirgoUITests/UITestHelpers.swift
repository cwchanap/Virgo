//
//  UITestHelpers.swift
//  VirgoUITests
//
//  Created by Chan Wai Chan on 29/6/2025.
//

import XCTest

enum UITestFailure: Error {
    case elementNotFound(String)
}

private let systemDialogButtonLabels = [
    "Continue",
    "Not Now",
    "Skip",
    "Set Up Later",
    "Don't Share",
    "Don’t Share",
    "OK",
    "Allow",
    "Close"
]

// MARK: - Helper Extensions
extension XCUIElement {
    func clearAndEnterText(_ text: String) {
        guard let stringValue = self.value as? String else {
            XCTFail("Tried to clear and enter text into a non-string value")
            return
        }

        self.tap()

        let deleteString = String(repeating: XCUIKeyboardKey.delete.rawValue, count: stringValue.count)
        self.typeText(deleteString)
        self.typeText(text)
    }

    /// Wait for element to exist and be hittable (requires test case context)
    func waitForExistenceAndHittable(on testCase: XCTestCase, timeout: TimeInterval = 10) -> Bool {
        let existsPredicate = NSPredicate(format: "exists == true")
        let hittablePredicate = NSPredicate(format: "hittable == true")
        let combinedPredicate = NSCompoundPredicate(andPredicateWithSubpredicates: [existsPredicate, hittablePredicate])

        let expectation = testCase.expectation(for: combinedPredicate, evaluatedWith: self, handler: nil)
        let result = XCTWaiter.wait(for: [expectation], timeout: timeout)
        return result == .completed
    }
    
    /// Wait for element to disappear
    func waitForNonExistence(timeout: TimeInterval) -> Bool {
        let predicate = NSPredicate(format: "exists == false")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: self)
        let result = XCTWaiter.wait(for: [expectation], timeout: timeout)
        return result == .completed
    }
}

extension XCTestCase {
    func installSystemDialogHandlers() {
        addUIInterruptionMonitor(withDescription: "System setup and permission dialogs") { element in
            self.tapFirstSystemDialogButton(in: element)
        }
    }

    @discardableResult
    func dismissSetupAssistantIfPresent(
        timeout: TimeInterval = 2,
        returningTo app: XCUIApplication? = nil
    ) -> Bool {
        let setupAssistant = XCUIApplication(bundleIdentifier: "com.apple.SetupAssistant")
        guard setupAssistant.state != .notRunning else { return false }

        defer {
            if let app, app.state != .notRunning {
                app.activate()
            }
        }

        setupAssistant.activate()
        let deadline = Date().addingTimeInterval(timeout)

        repeat {
            if tapFirstSystemDialogButton(in: setupAssistant) {
                RunLoop.current.run(until: Date().addingTimeInterval(0.5))
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        } while Date() < deadline

        return false
    }

    @discardableResult
    func activateLaunchedAppWindow(
        in app: XCUIApplication,
        timeout: TimeInterval = 5
    ) -> Bool {
        app.activate()

        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if initialAppContentIsVisible(in: app) {
                return true
            }

            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
            app.activate()
        } while Date() < deadline

        return initialAppContentIsVisible(in: app) || app.windows.firstMatch.exists
    }

    private func initialAppContentIsVisible(in app: XCUIApplication) -> Bool {
        app.buttons["startButton"].exists ||
            app.descendants(matching: .any)["logoText"].exists ||
            app.otherElements["startupPreparationView"].exists ||
            songsViewIsLoaded(in: app, timeout: 0.1)
    }

    private func tapFirstSystemDialogButton(in root: XCUIElement) -> Bool {
        for label in systemDialogButtonLabels {
            let button = root.buttons[label]
            if button.exists {
                button.tap()
                return true
            }
        }

        let continueButton = root.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "Continue")
        ).firstMatch
        if continueButton.exists {
            continueButton.tap()
            return true
        }

        return false
    }

    @discardableResult
    func waitForFirstExisting(_ elements: [XCUIElement], timeout: TimeInterval = 10) -> XCUIElement? {
        let deadline = Date().addingTimeInterval(timeout)

        repeat {
            // Use waitForExistence with a short per-check timeout instead of
            // .exists, which can block for 30+ seconds due to XCUITest's
            // internal synchronization when the app has continuous animations
            // (gameplay metronome/playhead) or is in an editing state (search
            // field focus). The short per-check timeout lets the loop iterate
            // and respect the overall deadline.
            for element in elements {
                if element.waitForExistence(timeout: 0.5) {
                    return element
                }
                if Date() >= deadline { break }
            }
        } while Date() < deadline

        return nil
    }

    func textContainsPredicate(_ text: String) -> NSPredicate {
        NSPredicate(
            format: "label CONTAINS[c] %@ OR value CONTAINS[c] %@",
            text,
            text
        )
    }

    @discardableResult
    func requireStaticText(
        containing text: String,
        in app: XCUIApplication,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> XCUIElement {
        if let element = waitForFirstExisting(textElementCandidates(containing: text, in: app), timeout: timeout) {
            return element
        }

        XCTFail("Expected static text containing \(text) to exist", file: file, line: line)
        throw UITestFailure.elementNotFound(text)
    }

    func waitForStaticText(
        containing text: String,
        in app: XCUIApplication,
        timeout: TimeInterval = 10
    ) -> Bool {
        waitForFirstExisting(textElementCandidates(containing: text, in: app), timeout: timeout) != nil
    }

    @discardableResult
    func requireElement(
        containing text: String,
        in app: XCUIApplication,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> XCUIElement {
        if let element = waitForFirstExisting(textElementCandidates(containing: text, in: app), timeout: timeout) {
            return element
        }

        XCTFail("Expected element containing \(text) to exist", file: file, line: line)
        throw UITestFailure.elementNotFound(text)
    }

    func waitForNoElement(
        containing text: String,
        in app: XCUIApplication,
        timeout: TimeInterval = 10
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)

        repeat {
            if textElementCandidates(containing: text, in: app).allSatisfy({ !$0.exists }) {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        } while Date() < deadline

        return textElementCandidates(containing: text, in: app).allSatisfy { !$0.exists }
    }

    func textElementCandidates(containing text: String, in app: XCUIApplication) -> [XCUIElement] {
        let predicate = textContainsPredicate(text)
        return [
            app.staticTexts.matching(predicate).firstMatch,
            stableSongElement(containing: text, in: app),
            app.cells.matching(predicate).firstMatch
        ]
    }

    func downloadedSongCardTextElement(containing text: String, in app: XCUIApplication) -> XCUIElement {
        stableSongElement(
            containing: text,
            in: app,
            identifierPrefixes: [
                "downloadedSongCardOpenButton-",
                "downloadedSongCard-"
            ]
        )
    }

    func stableSongElement(
        containing text: String,
        in app: XCUIApplication,
        identifierPrefixes: [String] = [
            "downloadedSongCardOpenButton-",
            "downloadedSongCard-",
            "downloaded-song-row-",
            "library-song-row-"
        ]
    ) -> XCUIElement {
        let identifierPredicate = identifierPrefixes
            .map { "identifier BEGINSWITH '\($0)'" }
            .joined(separator: " OR ")
        let predicate = NSPredicate(
            format: "(\(identifierPredicate)) AND (label CONTAINS[c] %@ OR value CONTAINS[c] %@)",
            text,
            text
        )
        return app.descendants(matching: .any).matching(predicate).firstMatch
    }

    func downloadedSongCardOpenButton(containing text: String, in app: XCUIApplication) -> XCUIElement {
        let predicate = NSPredicate(
            format: "(identifier BEGINSWITH %@ OR identifier BEGINSWITH %@) "
                + "AND (label CONTAINS[c] %@ OR value CONTAINS[c] %@)",
            "downloadedSongCardOpenButton-",
            "downloadedSongCard-",
            text,
            text
        )
        return app.buttons.matching(predicate).firstMatch
    }

    func firstDownloadedSongCardOpenButton(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@",
                "downloadedSongCardOpenButton-",
                "downloadedSongCard-"
            )
        ).firstMatch
    }

    func controlIsSelected(_ element: XCUIElement) -> Bool {
        if element.isSelected {
            return true
        }

        if let value = element.value as? String {
            return value == "1" || value.localizedCaseInsensitiveContains("selected")
        }

        if let value = element.value as? NSNumber {
            return value.intValue == 1
        }

        return false
    }

    func elementText(_ element: XCUIElement) -> String {
        if let value = element.value as? String, !value.isEmpty {
            return value
        }

        return element.label
    }

    @discardableResult
    func requireControl(
        named name: String,
        in app: XCUIApplication,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> XCUIElement {
        let exactMatch = NSPredicate(format: "identifier == %@ OR label == %@", name, name)
        let candidates = [
            app.buttons.matching(exactMatch).firstMatch,
            app.radioButtons.matching(exactMatch).firstMatch
        ]

        if let element = waitForFirstExisting(candidates, timeout: timeout) {
            return element
        }

        XCTFail("Expected control named \(name) to exist", file: file, line: line)
        throw UITestFailure.elementNotFound(name)
    }

    @discardableResult
    func requireGameplayRoot(
        in app: XCUIApplication,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> XCUIElement {
        let root = app.descendants(matching: .any)["gameplayRoot"]
        if root.waitForExistence(timeout: timeout) {
            return root
        }

        let snapshot = app.debugDescription
        let trimmedSnapshot = snapshot.count > 4_000 ? String(snapshot.prefix(4_000)) : snapshot
        XCTFail(
            "Expected gameplay root to exist after chart selection. Snapshot: \(trimmedSnapshot)",
            file: file,
            line: line
        )
        throw UITestFailure.elementNotFound("gameplay root")
    }

    @discardableResult
    func requireGameplayPlayPauseControl(
        in app: XCUIApplication,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> XCUIElement {
        let candidates = [
            app.buttons["gameplayMainPlayPauseButton"],
            app.buttons["gameplayHeaderPlayPauseButton"]
        ]

        if let element = waitForFirstExisting(candidates, timeout: timeout) {
            return element
        }

        XCTFail("Expected gameplay Play or Pause control to exist", file: file, line: line)
        throw UITestFailure.elementNotFound("gameplay Play or Pause")
    }

    @discardableResult
    func requireGameplayRestartControl(
        in app: XCUIApplication,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> XCUIElement {
        let candidates = [
            app.buttons["gameplayMainRestartButton"],
            app.buttons["gameplayHeaderRestartButton"],
            app.buttons.matching(NSPredicate(format: "label == %@", "Restart")).firstMatch
        ]

        if let element = waitForFirstExisting(candidates, timeout: timeout) {
            return element
        }

        XCTFail("Expected gameplay Restart control to exist", file: file, line: line)
        throw UITestFailure.elementNotFound("gameplay Restart")
    }

    @discardableResult
    func tapControl(
        named name: String,
        in app: XCUIApplication,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> XCUIElement {
        let element = try requireControl(named: name, in: app, timeout: timeout, file: file, line: line)
        element.tap()
        return element
    }

    @discardableResult
    func requireButton(
        containing label: String,
        in app: XCUIApplication,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> XCUIElement {
        let button = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", label)).firstMatch
        if let element = waitForFirstExisting([button], timeout: timeout) {
            return element
        }

        XCTFail("Expected button containing \(label) to exist", file: file, line: line)
        throw UITestFailure.elementNotFound(label)
    }

    func tapScoresButton(
        named difficulty: String,
        in app: XCUIApplication,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let identifier = "chartScores\(difficulty)"
        let scoresButton = app.buttons[identifier]
        if scoresButton.exists {
            scoresButton.tap()
            return
        }

        let difficultyButton = try requireDifficultyButton(
            named: difficulty,
            in: app,
            timeout: timeout,
            file: file,
            line: line
        )

        difficultyButton.coordinate(withNormalizedOffset: CGVector(dx: 1.0, dy: 0.5))
            .withOffset(CGVector(dx: 26, dy: 0))
            .tap()
    }

    @discardableResult
    func requireDifficultyButton(
        named difficulty: String,
        in app: XCUIApplication,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> XCUIElement {
        let identifier = "chartDifficulty\(difficulty)"
        let difficultyButton = app.buttons[identifier]
        let difficultyElement = app.otherElements[identifier]

        // On macOS, accessibility identifiers on SwiftUI Buttons inside
        // containers may be hidden. Fall back to label-based lookup.
        // The play button label is "{difficulty} difficulty, N notes, Level X".
        let labelPredicate = NSPredicate(format: "label CONTAINS[c] %@", "\(difficulty) difficulty")
        let labelButton = app.buttons.matching(labelPredicate).firstMatch

        if let element = waitForFirstExisting(
            [difficultyButton, difficultyElement, labelButton],
            timeout: timeout
        ) {
            return element
        }

        XCTFail(
            "Expected \(difficulty) difficulty button with identifier \(identifier) to exist",
            file: file,
            line: line
        )
        throw UITestFailure.elementNotFound(difficulty)
    }

    @discardableResult
    func requireLoadedChartExpansionButton(
        in app: XCUIApplication,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> XCUIElement {
        let nonEmptyChartCount = NSPredicate(format: "label MATCHES[c] %@", ".*[1-9][0-9]* charts.*")
        let chartButton = app.buttons.matching(nonEmptyChartCount).firstMatch

        if let element = waitForFirstExisting([chartButton], timeout: timeout) {
            return element
        }

        XCTFail("Expected a loaded song row with one or more charts to exist", file: file, line: line)
        throw UITestFailure.elementNotFound("loaded chart expansion")
    }

    func openSongsView(
        in app: XCUIApplication,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        for attempt in 0..<2 {
            if app.state == .notRunning {
                app.launch()
            }

            dismissSetupAssistantIfPresent(timeout: 1, returningTo: app)

            if songsViewIsLoaded(in: app, timeout: 1) {
                return
            }

            if app.otherElements["startupPreparationView"].exists {
                if songsViewIsLoaded(in: app, timeout: timeout) {
                    return
                }
            }

            // Already past Start but parked on another retained
            // destination: return to Songs through the dock (content
            // wait, not dock text).
            if app.buttons["dock.songs"].waitForExistence(timeout: 0.5) {
                app.buttons["dock.songs"].tap()
                if songsViewIsLoaded(in: app, timeout: timeout) {
                    return
                }
            }

            guard let startControl = waitForFirstExisting(
                [
                    app.buttons.matching(identifier: "startButton").firstMatch,
                    app.buttons.matching(NSPredicate(format: "label == %@", "Start")).firstMatch
                ],
                timeout: timeout
            ) else {
                XCTFail(
                    "Expected main menu Start control or songs view to exist. \(initialAppStateDescription(in: app))",
                    file: file,
                    line: line
                )
                throw UITestFailure.elementNotFound("main menu Start or songs view")
            }

            // Activate first: a screen-coordinate click on a background
            // app's window only activates it and never reaches the button.
            app.activate()
            startControl.tap()

            if songsViewIsLoaded(in: app, timeout: timeout) {
                return
            }

            guard attempt == 0, app.state == .notRunning else { break }
        }

        XCTAssertTrue(
            songsViewIsLoaded(in: app, timeout: timeout),
            "Songs view should load",
            file: file,
            line: line
        )
    }

    private func songsViewIsLoaded(in app: XCUIApplication, timeout: TimeInterval) -> Bool {
        // Destination CONTENT wait (the Songs search field), never dock
        // text: the dock's "Songs" label exists on every destination.
        app.textFields["searchField"].waitForExistence(timeout: timeout)
    }

    private func initialAppStateDescription(in app: XCUIApplication) -> String {
        let snapshot = app.debugDescription
        let maxLength = 4_000
        let trimmedSnapshot = snapshot.count > maxLength ? String(snapshot.prefix(maxLength)) : snapshot
        return "state=\(app.state.rawValue), windows=\(app.windows.count), snapshot=\(trimmedSnapshot)"
    }

    func openGameplay(
        in app: XCUIApplication,
        songTitle: String = "Thunder Beat",
        artist: String = "Rock Masters",
        difficulty: String = "Easy",
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        try openSongsView(in: app, timeout: timeout, file: file, line: line)

        let searchField = app.textFields["searchField"]
        if searchField.waitForExistence(timeout: 3) {
            searchField.clearAndEnterText(songTitle)
        }

        // Scope the expand button to the row containing the searched title so
        // we always reveal the correct song's charts (which include the
        // requested difficulty). A global firstMatch can pick a different
        // song whose charts lack the requested difficulty.
        try expandSongRow(
            containing: songTitle,
            in: app,
            timeout: timeout,
            file: file,
            line: line
        )

        let difficultyElement = try requireDifficultyButton(
            named: difficulty,
            in: app,
            timeout: timeout,
            file: file,
            line: line
        )
        difficultyElement.tap()

        try requireGameplayRoot(in: app, timeout: timeout, file: file, line: line)
        try requireStaticText(containing: songTitle, in: app, timeout: timeout, file: file, line: line)
        try requireStaticText(containing: artist, in: app, timeout: timeout, file: file, line: line)
        try requireGameplayPlayPauseControl(in: app, timeout: timeout, file: file, line: line)
    }

    func tapBackFromGameplay(
        in app: XCUIApplication,
        timeout: TimeInterval = 5,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        guard let backButton = waitForFirstExisting([
            app.buttons["gameplayBackButton"],
            app.buttons.matching(NSPredicate(format: "label == %@", "Go back")).firstMatch
        ], timeout: timeout) else {
            XCTFail("Expected gameplay back control to exist", file: file, line: line)
            throw UITestFailure.elementNotFound("gameplay back")
        }

        backButton.tap()
    }

    /// Wait for multiple elements to exist
    func waitForElements(_ elements: [XCUIElement], timeout: TimeInterval = 10) -> Bool {
        let expectations = elements.map { element in
            expectation(for: NSPredicate(format: "exists == true"), evaluatedWith: element)
        }
        let result = XCTWaiter.wait(for: expectations, timeout: timeout)
        return result == .completed
    }

    /// Wait for app to finish loading with data
    func waitForDataLoad(app: XCUIApplication, timeout: TimeInterval = 10) -> Bool {
        // Wait for both UI elements and data to be present. Use the same
        // non-blocking helper pattern as waitForFirstExisting (deadline-based
        // lookup via waitForExistence) instead of synchronous .exists checks,
        // which can block during UI transitions.
        let deadline = Date().addingTimeInterval(timeout)

        repeat {
            if app.textFields["searchField"].waitForExistence(timeout: 0.2),
               waitForFirstExisting(textElementCandidates(containing: "Thunder Beat", in: app), timeout: 0.2) != nil {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        } while Date() < deadline

        return app.textFields["searchField"].waitForExistence(timeout: 0.2) &&
            waitForFirstExisting(textElementCandidates(containing: "Thunder Beat", in: app), timeout: 0.2) != nil
    }

    /// Navigate to Songs destination and wait for its content to load.
    func navigateToSongsTab(app: XCUIApplication, timeout: TimeInterval = 10) -> Bool {
        try? openSongsView(in: app, timeout: timeout)
        return app.textFields["searchField"].waitForExistence(timeout: timeout)
    }
    
    /// Switch to Downloaded sub-tab in Songs tab
    func switchToDownloadedTab(app: XCUIApplication, timeout: TimeInterval = 5) -> Bool {
        guard let downloadedTab = waitForFirstExisting([
            app.buttons["Downloaded"],
            app.radioButtons["Downloaded"]
        ], timeout: timeout) else { return false }

        if !controlIsSelected(downloadedTab) {
            downloadedTab.tap()
        }

        return waitForStaticText(containing: "songs available", in: app, timeout: timeout) ||
            waitForStaticText(containing: "No Downloaded Songs", in: app, timeout: timeout)
    }
    
    /// Switch to Server sub-tab in Songs tab
    func switchToServerTab(app: XCUIApplication, timeout: TimeInterval = 5) -> Bool {
        guard let serverTab = waitForFirstExisting([
            app.buttons["Server"],
            app.radioButtons["Server"]
        ], timeout: timeout) else { return false }

        if !controlIsSelected(serverTab) {
            serverTab.tap()
        }

        return app.buttons["refreshServerSongsButton"].waitForExistence(timeout: timeout) ||
            app.buttons["Refresh server songs"].waitForExistence(timeout: timeout)
    }
    
    /// Check if there are any downloaded songs available
    func hasDownloadedSongs(app: XCUIApplication, timeout: TimeInterval = 5) -> Bool {
        let songCount = app.staticTexts.matching(textContainsPredicate("songs available")).firstMatch
        guard songCount.waitForExistence(timeout: timeout) else { return false }
        
        let countText = elementText(songCount)
        return !countText.hasPrefix("0 ")
    }
    
    /// Verify Songs tab empty state for Downloaded tab
    func verifyDownloadedSongsEmptyState(app: XCUIApplication, timeout: TimeInterval = 5) -> Bool {
        let emptyIcon = app.images["arrow.down.circle"]

        return emptyIcon.waitForExistence(timeout: timeout) &&
            waitForStaticText(containing: "No Downloaded Songs", in: app, timeout: timeout) &&
            waitForStaticText(
                containing: "Download songs from the Server tab to see them here",
                in: app,
                timeout: timeout
            )
    }
    
    /// Verify Songs tab empty state for Server tab
    func verifyServerSongsEmptyState(app: XCUIApplication, timeout: TimeInterval = 5) -> Bool {
        let emptyIcon = app.images["cloud"]

        return emptyIcon.waitForExistence(timeout: timeout) &&
            waitForStaticText(containing: "No Server Songs", in: app, timeout: timeout) &&
            waitForStaticText(
                containing: "Tap the refresh button to load songs from the server",
                in: app,
                timeout: timeout
            )
    }

    // MARK: - Toybox dock / shell helpers (HPA-1014)

    /// The four dock button identifiers, in dock order (Cmd-1…4).
    var dockButtonIdentifiers: [String] {
        ["dock.songs", "dock.metronome", "dock.scores", "dock.settings"]
    }

    func dockButton(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons[identifier]
    }

    /// Every dock BUTTON (the `dockCard` container is not a button).
    func dockButtonsQuery(in app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "dock."))
    }

    func appTabShellQuery(in app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@", "appTabShell"))
    }

    /// The shell container and all four dock buttons must exist.
    @discardableResult
    func requireDock(
        in app: XCUIApplication,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> XCUIElement {
        let shell = appTabShellQuery(in: app).firstMatch
        guard shell.waitForExistence(timeout: timeout) else {
            XCTFail("Expected appTabShell container to exist", file: file, line: line)
            throw UITestFailure.elementNotFound("appTabShell")
        }
        for identifier in dockButtonIdentifiers {
            _ = try requireControl(named: identifier, in: app, timeout: timeout, file: file, line: line)
        }
        return shell
    }

    /// Polls until exactly one dock button is selected (the expected one).
    func requireExactlyOneSelectedDock(
        _ expectedIdentifier: String,
        in app: XCUIApplication,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let deadline = Date().addingTimeInterval(timeout)
        var selected: [String] = []
        repeat {
            selected = dockButtonIdentifiers.filter { controlIsSelected(dockButton($0, in: app)) }
            if selected == [expectedIdentifier] { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        } while Date() < deadline
        XCTFail(
            "Expected exactly one selected dock item (\(expectedIdentifier)); got \(selected)",
            file: file,
            line: line
        )
    }

    /// Polls until there is no shell container and no dock button at all.
    /// Counts real elements — never a system tab-bar absence proxy.
    /// (`count < 1` because XCUIElementQuery has no `isEmpty`.)
    func waitForNoShellOrDock(
        in app: XCUIApplication,
        timeout: TimeInterval = 10
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if appTabShellQuery(in: app).count < 1, dockButtonsQuery(in: app).count < 1 {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        } while Date() < deadline
        return appTabShellQuery(in: app).count < 1 && dockButtonsQuery(in: app).count < 1
    }

    /// Polls until exactly one shell container exists (e.g. after gameplay).
    func waitForSingleShell(in app: XCUIApplication, timeout: TimeInterval = 10) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if appTabShellQuery(in: app).count == 1 {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        } while Date() < deadline
        return appTabShellQuery(in: app).count == 1
    }

    @discardableResult
    func tapDock(
        _ identifier: String,
        in app: XCUIApplication,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> XCUIElement {
        try tapControl(named: identifier, in: app, timeout: timeout, file: file, line: line)
    }

    #if os(macOS)
    /// Sends a real Cmd-digit key event (the shortcut lives on the dock
    /// buttons themselves, not an app-wide monitor).
    func pressDockShortcut(_ digit: Int, in app: XCUIApplication) {
        app.typeKey(String(digit), modifierFlags: .command)
    }
    #endif

    // MARK: Destination-CONTENT waits (never dock labels, which exist on
    // every destination). Subtitles are unique to each destination body.

    @discardableResult
    func requireSongsContent(in app: XCUIApplication, timeout: TimeInterval = 10) throws -> XCUIElement {
        let field = app.textFields["searchField"]
        guard field.waitForExistence(timeout: timeout) else {
            XCTFail("Expected Songs content (searchField) to exist")
            throw UITestFailure.elementNotFound("Songs content")
        }
        return field
    }

    @discardableResult
    func requireMetronomeContent(in app: XCUIApplication, timeout: TimeInterval = 10) throws -> XCUIElement {
        try requireStaticText(containing: "Perfect your timing with precision beats", in: app, timeout: timeout)
    }

    @discardableResult
    func requireScoresContent(in app: XCUIApplication, timeout: TimeInterval = 10) throws -> XCUIElement {
        try requireStaticText(containing: "Downloaded Songs", in: app, timeout: timeout)
    }

    @discardableResult
    func requireSettingsContent(in app: XCUIApplication, timeout: TimeInterval = 10) throws -> XCUIElement {
        try requireStaticText(
            containing: "Configure app preferences and controls",
            in: app,
            timeout: timeout
        )
    }
}
