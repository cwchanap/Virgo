//  ToyboxSheetProbeUITests.swift
//  VirgoUITests
//
//  VIRGO-39: the "Clear database (debug)" confirm is the vehicle that exercises
//  the shared Toybox sheet presentation on a REALLY presented sheet (a hosted
//  render cannot show what the system draws behind one). It stays as a small
//  regression test — Cancel and Clear exist, Cancel closes the sheet — and
//  writes the raw screenshot to PNGs only when `VIRGO_SCREENSHOT_DIR` is in
//  the environment (pass it as `TEST_RUNNER_VIRGO_SCREENSHOT_DIR`).

import XCTest

final class ToyboxSheetProbeUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        installSystemDialogHandlers()
    }

    @MainActor
    func testClearDatabaseConfirmSheetPresentsAndCloses() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-UITesting", "-ResetState", "-SkipSeed"]
        app.useUnreachableCatalog()
        app.launch()
        defer { app.terminate() }
        dismissSetupAssistantIfPresent(returningTo: app)

        #if !os(macOS)
        // Landscape probe: the widest sheet a split-view iPad shows.
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        #endif

        // The launched process must have a frontmost window: a background
        // app's snapshot reports no buttons at all (as in VirgoUITests).
        XCTAssertTrue(activateLaunchedAppWindow(in: app, timeout: 10))

        let clearButton = app.buttons["Clear database (debug)"]
        XCTAssertTrue(
            clearButton.waitForExistence(timeout: 15),
            "the debug clear button must exist on the start screen"
        )
        // Activate first: a screen-coordinate click on a background app's
        // window only activates it and never reaches the button.
        app.activate()
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        clearButton.click()

        let cancel = app.buttons["Cancel"]
        XCTAssertTrue(
            cancel.waitForExistenceAndHittable(on: self, timeout: 10),
            "the confirm sheet must present a Cancel button"
        )
        XCTAssertTrue(app.buttons["Clear"].exists, "the confirm sheet must present a Clear button")

        writeProbeScreenshotIfNeeded()

        cancel.click()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 10), "Cancel must close the confirm sheet")
    }

    /// Writes `sheet-macos.png` / `sheet-ipad.png` when `VIRGO_SCREENSHOT_DIR`
    /// is set; silently skips otherwise so the test stays cheap in CI.
    @MainActor
    private func writeProbeScreenshotIfNeeded() {
        guard let dir = ProcessInfo.processInfo.environment["VIRGO_SCREENSHOT_DIR"], !dir.isEmpty else {
            return
        }
        #if os(macOS)
        let fileName = "sheet-macos.png"
        #else
        let fileName = "sheet-ipad.png"
        #endif
        let url = URL(fileURLWithPath: dir, isDirectory: true).appendingPathComponent(fileName)
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try XCUIScreen.main.screenshot().pngRepresentation.write(to: url)
        } catch {
            XCTFail("could not write probe screenshot to \(url.path): \(error)")
        }
    }
}
