//
//  UITestHelpers+Dock.swift
//  VirgoUITests
//
//  Toybox dock / shell / gameplay helpers for HPA-1014, split out of
//  UITestHelpers.swift for the SwiftLint file-length limit (the same
//  pattern as UITestHelpers+SongRow.swift).
//

import XCTest

extension XCTestCase {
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

    // MARK: ACTIVE destination-CONTENT waits. Each requires the dock item
    // selected AND the marker hittable, so a retained hidden slot (content
    // still in the AX tree, Disabled) can never satisfy the wait. Markers
    // are unique destination-body text, never dock labels.

    private func requireActiveContent(
        _ dockIdentifier: String,
        _ description: String,
        in app: XCUIApplication,
        timeout: TimeInterval,
        file: StaticString = #filePath,
        line: UInt = #line,
        element: () -> XCUIElement
    ) throws -> XCUIElement {
        guard let content = waitForActiveContent(dockIdentifier, in: app, timeout: timeout, element: element) else {
            XCTFail("Expected ACTIVE \(description) content (dock selected + hittable)", file: file, line: line)
            throw UITestFailure.elementNotFound(description)
        }
        return content
    }

    @discardableResult
    func requireSongsContent(in app: XCUIApplication, timeout: TimeInterval = 10) throws -> XCUIElement {
        try requireActiveContent("dock.songs", "Songs", in: app, timeout: timeout) {
            app.textFields["searchField"]
        }
    }

    @discardableResult
    func requireMetronomeContent(in app: XCUIApplication, timeout: TimeInterval = 10) throws -> XCUIElement {
        // Candidates cover both retained scroll positions: after
        // tapping +10 the header ("Perfect your timing") scrolls off
        // the top of MetronomeView's ScrollView on short windows, so
        // the header alone is not hittable on switch-back (CI
        // 2026-12-15 round 2). The +10 button and the "Metronome
        // Settings" heading stay hittable in either scroll position;
        // dock-selected + hittable still gates every candidate.
        let found = waitForActiveContentCandidates(
            "dock.metronome", in: app, timeout: timeout
        ) {
            [
                app.staticTexts.matching(textContainsPredicate("Perfect your timing")).firstMatch,
                app.buttons["+10"],
                app.staticTexts.matching(textContainsPredicate("Metronome Settings")).firstMatch
            ]
        }
        guard let content = found else {
            XCTFail("Expected ACTIVE Metronome content (dock selected + hittable)")
            throw UITestFailure.elementNotFound("Metronome")
        }
        return content
    }

    @discardableResult
    func requireScoresContent(in app: XCUIApplication, timeout: TimeInterval = 10) throws -> XCUIElement {
        try requireActiveContent("dock.scores", "Scores", in: app, timeout: timeout) {
            app.staticTexts.matching(textContainsPredicate("Downloaded Songs")).firstMatch
        }
    }

    @discardableResult
    func requireSettingsContent(in app: XCUIApplication, timeout: TimeInterval = 10) throws -> XCUIElement {
        // Marker is the Input Settings row (a hittable link/button), NOT
        // the header subtitle static text: on macOS that AXStaticText
        // reports hittable == false even while Settings is active (CI
        // 2026-12-15, testTabNavigation), so it can never satisfy the
        // selected+hittable wait. The row is unique Settings-root
        // content and is hittable on both macOS and iPad.
        let rowPredicate = textContainsPredicate("Input Settings")
        let foundRow = waitForActiveContentCandidates(
            "dock.settings", in: app, timeout: timeout
        ) {
            [
                app.links.matching(rowPredicate).firstMatch,
                app.buttons.matching(rowPredicate).firstMatch,
                app.descendants(matching: .any).matching(rowPredicate).firstMatch,
                app.staticTexts.matching(rowPredicate).firstMatch
            ]
        }
        guard let content = foundRow else {
            XCTFail("Expected ACTIVE Settings content (dock selected + hittable)")
            throw UITestFailure.elementNotFound("Settings")
        }
        return content
    }

    /// Active-destination wait for an arbitrary static-text marker inside
    /// a destination (e.g. a pushed detail's heading after switch-back):
    /// dock item selected AND marker hittable, never existence alone —
    /// a retained hidden slot keeps its detail text in the AX tree.
    /// The marker text is unique to one slot, and that slot has exactly
    /// one copy (retained, disabled while hidden), so the first match is
    /// hittable iff its destination is active. (A previous round used
    /// `allElementsBoundByAccessibilityElement` to check every match;
    /// resolving that full-tree snapshot coincided with the app losing
    /// its AX connection on macOS CI right after the Input detail push,
    /// so this deliberately stays a plain firstMatch query.)
    @discardableResult
    func requireActiveStaticText(
        _ dockIdentifier: String,
        containing text: String,
        in app: XCUIApplication,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> XCUIElement {
        try requireActiveContent(dockIdentifier, text, in: app, timeout: timeout, file: file, line: line) {
            app.staticTexts.matching(textContainsPredicate(text)).firstMatch
        }
    }

    // MARK: Gameplay playback / results helpers (HPA-1014 fix round 1)

    /// Asserts zero shell container and zero dock buttons, with location.
    func requireNoShellOrDock(
        in app: XCUIApplication,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertTrue(
            waitForNoShellOrDock(in: app, timeout: timeout),
            "Shell and dock must be fully unmounted (no appTabShell, no dock.* buttons)",
            file: file,
            line: line
        )
    }

    /// macOS only: gameplayRoot must live in exactly one window — counts
    /// windows CONTAINING it, never total windows (auxiliary XCTest/
    /// accessibility windows must not satisfy or break this).
    func requireSingleGameplayWindow(
        in app: XCUIApplication,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        #if os(macOS)
        XCTAssertEqual(
            app.windows.containing(.any, identifier: "gameplayRoot").count,
            1,
            "Gameplay should be mounted in exactly one Virgo window on macOS",
            file: file,
            line: line
        )
        #endif
    }

    /// Starts playback through the existing Play/Pause control (no-op if
    /// already playing, e.g. the BGM-failure path auto-starts) and
    /// verifies the Pause label.
    @discardableResult
    func startGameplayPlayback(
        in app: XCUIApplication,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> XCUIElement {
        if waitForFirstExisting([
            app.buttons.matching(NSPredicate(format: "label == %@", "Pause")).firstMatch
        ], timeout: 2) != nil {
            return try requireControl(named: "Pause", in: app, timeout: timeout, file: file, line: line)
        }
        let playPause = try requireGameplayPlayPauseControl(in: app, timeout: timeout)
        playPause.click()
        return try requireControl(named: "Pause", in: app, timeout: timeout, file: file, line: line)
    }

    /// Race guard after the during-playback absence/shortcut checks: the
    /// 4-measure chart can COMPLETE while UI checks run on a slow host,
    /// which would silently turn "during playback" assertions into
    /// results-state assertions. Rechecks that playback is STILL active
    /// (Pause label present) AND results are absent (no Done button)
    /// before the results wait begins — fails fast instead. Done-absence
    /// is checked second, so a completion landing between the two
    /// checks is still caught.
    func requirePlayingAndResultsAbsent(
        in app: XCUIApplication,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertNotNil(
            waitForFirstExisting([
                app.buttons.matching(NSPredicate(format: "label == %@", "Pause")).firstMatch
            ], timeout: 3),
            "Playback must still be active after the absence/shortcut checks",
            file: file,
            line: line
        )
        XCTAssertFalse(
            app.buttons["Done"].exists,
            "Session results must not be presented yet — the during-playback checks raced completion",
            file: file,
            line: line
        )
    }

    /// Waits for the session-results sheet's Done button. Deterministic
    /// for the seeded Thunder Beat Easy chart: 4 measures at 140 BPM is
    /// ~7s of playback at 1x, so results presentation follows completion
    /// without any gameplay-logic change. The generous timeout covers
    /// simulator load, not song length.
    @discardableResult
    func requireSessionResultsDoneButton(
        in app: XCUIApplication,
        timeout: TimeInterval = 90,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> XCUIElement {
        guard let done = waitForFirstExisting([app.buttons["Done"]], timeout: timeout) else {
            XCTFail("Expected session-results Done button to appear", file: file, line: line)
            throw UITestFailure.elementNotFound("session results Done")
        }
        return done
    }

    #if os(macOS)
    /// Cmd-2 during gameplay/results must not switch destinations or
    /// recreate the shell: gameplayRoot stays mounted, shell/dock stay zero.
    func pressShortcutAndRequireStillInGameplay(
        in app: XCUIApplication,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        pressDockShortcut(2, in: app)
        XCTAssertTrue(
            app.descendants(matching: .any)["gameplayRoot"].waitForExistence(timeout: 3),
            "Cmd-2 must not navigate away from gameplay/results",
            file: file,
            line: line
        )
        requireNoShellOrDock(in: app, timeout: 5, file: file, line: line)
    }
    #endif
}
