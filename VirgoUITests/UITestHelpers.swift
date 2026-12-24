//
//  UITestHelpers.swift
//  VirgoUITests
//
//  Created by Chan Wai Chan on 29/6/2025.
//

import XCTest
#if os(macOS)
import AppKit
#endif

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

        self.click()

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
        var reopenSent = false
        repeat {
            if initialAppContentIsVisible(in: app) {
                return true
            }
            #if os(macOS)
            if !reopenSent, !app.windows.firstMatch.exists, app.state != .notRunning {
                reopenSent = sendReopenEvent(to: app)
            }
            #endif

            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
            app.activate()
        } while Date() < deadline

        return initialAppContentIsVisible(in: app) || app.windows.firstMatch.exists
    }

    /// SwiftUI's WindowGroup can leave a relaunched process running with no
    /// window after rapid launch/terminate cycles. A reopen Apple event makes
    /// AppKit create its default window again.
    @discardableResult
    func ensureAppHasWindow(in app: XCUIApplication, timeout: TimeInterval = 4) -> Bool {
        if app.windows.firstMatch.waitForExistence(timeout: 1) {
            return true
        }
        guard app.state != .notRunning else { return false }
        #if os(macOS)
        app.activate()
        _ = sendReopenEvent(to: app)
        #endif
        return app.windows.firstMatch.waitForExistence(timeout: timeout)
    }

    /// Launches/relaunches the app if needed and makes sure it has a window.
    private func ensureAppRunningWithWindow(_ app: XCUIApplication) {
        if app.state == .notRunning {
            app.launch()
        }
        // Rapid launch/terminate cycles can leave SwiftUI's WindowGroup
        // running with no window; reopen it, and relaunch only if that
        // did not produce a window.
        if !ensureAppHasWindow(in: app) {
            app.terminate()
            app.launch()
            _ = ensureAppHasWindow(in: app)
        }
    }

    #if os(macOS)
    private func sendReopenEvent(to app: XCUIApplication) -> Bool {
        let snapshot = app.debugDescription
        let pid: pid_t? = snapshot.range(of: "pid: ").flatMap { range in
            let digits = snapshot[range.upperBound...].prefix { $0.isNumber }
            return pid_t(String(digits))
        }
        guard let pid else { return false }
        let target = NSAppleEventDescriptor(processIdentifier: pid)
        let event = NSAppleEventDescriptor(
            eventClass: AEEventClass(kCoreEventClass),
            eventID: AEEventID(kAEReopenApplication),
            targetDescriptor: target,
            returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID)
        )
        do {
            _ = try event.sendEvent(options: [.noReply], timeout: 2)
            return true
        } catch {
            return false
        }
    }
    #endif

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
                button.click()
                return true
            }
        }

        let continueButton = root.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "Continue")
        ).firstMatch
        if continueButton.exists {
            continueButton.click()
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
            // Combined SwiftUI accessibility elements (e.g. the compact
            // gameplay header's "title by artist" label) expose as `Other`.
            app.otherElements.matching(predicate).firstMatch,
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
        // The control is mounted during loading (disabled), so existence alone
        // is not enough — wait until the chart is ready and it can be pressed.
        let button = app.buttons["gameplayMainPlayPauseButton"]
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if button.waitForExistence(timeout: 0.5), button.isEnabled, button.isHittable {
                return button
            }
            if Date() >= deadline { break }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        } while true

        XCTFail(
            "Expected gameplay Play or Pause control to exist, be enabled and be hittable",
            file: file,
            line: line
        )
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
        element.click()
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
            scoresButton.click()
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
            .click()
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

    func openSongsView(
        in app: XCUIApplication,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        for attempt in 0..<2 {
            ensureAppRunningWithWindow(app)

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
                app.buttons["dock.songs"].click()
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
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
            startControl.click()

            if songsViewIsLoaded(in: app, timeout: timeout) {
                return
            }

            // A click immediately after launch can be consumed activating the
            // window. Retry once while the app is still running on Start.
            guard attempt == 0 else { break }
        }

        XCTAssertTrue(
            songsViewIsLoaded(in: app, timeout: timeout),
            "Songs view should load",
            file: file,
            line: line
        )
    }

    /// True only while `identifier` is the SELECTED dock item. Retained
    /// hidden destinations keep their content in the AX tree (marked
    /// Disabled), so content existence alone can pass on the wrong
    /// destination — every content wait pairs this with interactability.
    func destinationIsActive(_ identifier: String, in app: XCUIApplication) -> Bool {
        controlIsSelected(dockButton(identifier, in: app))
    }

    /// Polls until the element exists, is hittable, AND its destination's
    /// dock item is selected; returns the element, or nil on timeout.
    func waitForActiveContent(
        _ dockIdentifier: String,
        in app: XCUIApplication,
        timeout: TimeInterval,
        element: () -> XCUIElement
    ) -> XCUIElement? {
        waitForActiveContentCandidates(dockIdentifier, in: app, timeout: timeout) { [element()] }
    }

    /// Multi-candidate form of `waitForActiveContent`: polls until ANY
    /// candidate is hittable while its destination's dock item is
    /// selected. Retained hidden copies of the same content stay in the
    /// AX tree (Disabled, not hittable), so they can never satisfy this;
    /// checking every match (instead of a single firstMatch) matters on
    /// macOS, where the same label can surface as several AX element
    /// types and the first match is not always the hittable one.
    func waitForActiveContentCandidates(
        _ dockIdentifier: String,
        in app: XCUIApplication,
        timeout: TimeInterval,
        candidates: () -> [XCUIElement]
    ) -> XCUIElement? {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if let candidate = candidates().first(where: { $0.isHittable }),
               destinationIsActive(dockIdentifier, in: app) {
                return candidate
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        } while Date() < deadline
        if let candidate = candidates().first(where: { $0.isHittable }),
           destinationIsActive(dockIdentifier, in: app) {
            return candidate
        }
        return nil
    }

    private func songsViewIsLoaded(in app: XCUIApplication, timeout: TimeInterval) -> Bool {
        // ACTIVE-destination wait: dock.songs selected AND the search
        // field hittable. Existence alone would also match the retained
        // hidden Songs slot while another destination is selected.
        waitForActiveContent("dock.songs", in: app, timeout: timeout) {
            app.textFields["searchField"]
        } != nil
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
        difficultyElement.click()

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

        backButton.click()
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
            if songsViewIsLoaded(in: app, timeout: 0.2),
               waitForFirstExisting(textElementCandidates(containing: "Thunder Beat", in: app), timeout: 0.2) != nil {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        } while Date() < deadline

        return songsViewIsLoaded(in: app, timeout: 0.2) &&
            waitForFirstExisting(textElementCandidates(containing: "Thunder Beat", in: app), timeout: 0.2) != nil
    }

    /// Navigate to Songs destination and wait for its ACTIVE content.
    func navigateToSongsTab(app: XCUIApplication, timeout: TimeInterval = 10) -> Bool {
        try? openSongsView(in: app, timeout: timeout)
        return songsViewIsLoaded(in: app, timeout: timeout)
    }
    
    /// Switch to the Downloaded list: its segment is selected and something
    /// only that list shows is there.
    func switchToDownloadedTab(app: XCUIApplication, timeout: TimeInterval = 5) -> Bool {
        guard selectSongsSource("songsSource.downloaded", in: app, timeout: timeout) else { return false }

        let row = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "downloaded-song-row-"))
            .firstMatch
        // Seeded cards surface well after the header on loaded macOS CI runners.
        return waitForFirstExisting(
            [firstDownloadedSongCardOpenButton(in: app), row]
                + textElementCandidates(containing: "No songs yet", in: app)
                + textElementCandidates(containing: "No songs match", in: app),
            timeout: 30
        ) != nil
    }

    /// Switch to the Server list: its segment is selected, the refresh button is
    /// there, and so is a server card or one of its placeholders.
    func switchToServerTab(app: XCUIApplication, timeout: TimeInterval = 5) -> Bool {
        guard selectSongsSource("songsSource.server", in: app, timeout: timeout) else { return false }

        return app.buttons["refreshServerSongsButton"].waitForExistence(timeout: timeout)
            && waitForServerContent(in: app, timeout: timeout)
    }

    /// A server card or narrow row, downloaded or not.
    func firstServerSong(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@",
            "serverSongCard-",
            "serverSongRow-"
        )).firstMatch
    }

    /// A server song, or the loading, error or empty placeholder.
    func waitForServerContent(in app: XCUIApplication, timeout: TimeInterval = 5) -> Bool {
        // One query for all of them: checking them one at a time costs 0.5s each
        // and runs out of time before reaching the last placeholder.
        let predicate = NSPredicate(
            format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@ OR identifier IN %@",
            "serverSongCard-",
            "serverSongRow-",
            ["serverSongsLoadingState", "serverSongsRefreshErrorState", "serverSongsEmptyState"]
        )
        return app.descendants(matching: .any).matching(predicate).firstMatch.waitForExistence(timeout: timeout)
    }

    private func selectSongsSource(
        _ identifier: String,
        in app: XCUIApplication,
        timeout: TimeInterval
    ) -> Bool {
        let segment = app.buttons[identifier]
        guard segment.waitForExistence(timeout: timeout) else { return false }
        if !controlIsSelected(segment) {
            segment.click()
        }
        let deadline = Date().addingTimeInterval(timeout)
        while !controlIsSelected(segment), Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return controlIsSelected(segment)
    }

    /// Check if there are any downloaded songs available
    func hasDownloadedSongs(app: XCUIApplication, timeout: TimeInterval = 5) -> Bool {
        let segment = app.buttons["songsSource.downloaded"]
        guard segment.waitForExistence(timeout: timeout) else { return false }
        return !segment.label.hasSuffix(" 0")
    }

    /// Verify the first-run state of the Downloaded list
    func verifyDownloadedSongsEmptyState(app: XCUIApplication, timeout: TimeInterval = 5) -> Bool {
        waitForStaticText(containing: "No songs yet", in: app, timeout: timeout) &&
            app.buttons["Browse server"].waitForExistence(timeout: timeout)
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

}
