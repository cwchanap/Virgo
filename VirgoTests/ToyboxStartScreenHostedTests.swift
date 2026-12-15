// VirgoTests/ToyboxStartScreenHostedTests.swift
import SwiftUI
import Testing
import SwiftData
#if os(macOS)
import AppKit
#endif
@testable import Virgo

/// Hosted (real-window) proofs for the Task 1 Start screen: click
/// transition, constrained fit, Start to Settings to Input to Back through
/// the real MainMenuView, and the debug-clear confirmation flow. Split
/// from SwiftUIRenderingSettingsAndHeaderTests, whose suite body crossed
/// the SwiftLint type-length error limit with these tests included.
@Suite("Toybox Start screen hosted", .serialized)
@MainActor
struct ToyboxStartScreenHostedTests {
#if os(macOS)
    /// Start is a one-way state transition: a real click at the button's
    /// board-size center (640, 264 from the bottom at 1280×832) replaces the
    /// start screen with ContentView — there is no path back to Start.
    @Test("MainMenuView Start click transitions to ContentView and Start is gone")
    func testMainMenuStartClickTransitionsToContent() throws {
        let viewport = CGSize(width: 1280, height: 832)
        let container = TestContainer.ephemeralContainer()
        let canvas = MainMenuView()
            .environmentObject(MetronomeEngine(audioDriver: RecordingAudioDriver()))
            .environmentObject(PracticeSettingsService())
            .modelContainer(container.container)
            .frame(width: viewport.width, height: viewport.height, alignment: .topLeading)

        try withMountedWindow(of: canvas, viewport: viewport) { window in
            let contentView = try #require(window.contentView)
            let before = SwiftUITestUtilities.renderedTexts(from: contentView)
            #expect(before.contains("Start"), "precondition: Start visible; got \(before)")

            dispatchClick(at: NSPoint(x: 640, y: 264), in: window)

            // ContentView's first mount (queries, server-song load) settles
            // asynchronously — poll until the tab shell replaces Start rather
            // than sampling the tree once.
            var after = SwiftUITestUtilities.renderedTexts(from: contentView)
            let deadline = Date().addingTimeInterval(10)
            while !(after.contains("Songs") && !after.contains("Start")), Date() < deadline {
                RunLoop.current.run(until: Date().addingTimeInterval(0.1))
                contentView.layoutSubtreeIfNeeded()
                after = SwiftUITestUtilities.renderedTexts(from: contentView)
            }
            #expect(
                after.contains("Songs") && !after.contains("Start"),
                "Start must transition to ContentView; last tree: \(after)"
            )
        }
    }

    /// HPA-1014 disposable-store check, automated: the Debug clear action
    /// asks first — Cancel and Escape dismiss without clearing, only the
    /// destructive confirm empties the store.
    @Test("debug clear: Cancel and Escape keep the seeded song, confirm clears it")
    func testDebugClearCancelEscapeAndConfirm() throws {
        let container = TestContainer.ephemeralContainer()
        let context = container.context
        context.insert(
            Song(
                title: "Disposable Song",
                artist: "Disposable Artist",
                bpm: 120,
                duration: "1:00",
                genre: "Test",
                charts: []
            )
        )
        try context.save()
        func songCount() throws -> Int {
            try context.fetch(FetchDescriptor<Song>()).count
        }
        #expect(try songCount() == 1)

        let viewport = CGSize(width: 1280, height: 832)
        let canvas = MainMenuView()
            .environmentObject(MetronomeEngine(audioDriver: RecordingAudioDriver()))
            .environmentObject(PracticeSettingsService())
            .modelContainer(container.container)
            .frame(width: viewport.width, height: viewport.height, alignment: .topLeading)
        let session = HostedAccessibilitySession(of: canvas, viewport: viewport)
        defer { session.close() }

        func presentClearSheet() -> Bool {
            let press = session.press(targetLabel: "Clear database (debug)")
            guard press.found, press.accepted, session.presentedSheetWindow() != nil else { return false }
            return true
        }

        // Cancel: dismisses the sheet, store untouched.
        #expect(presentClearSheet(), "clear sheet must present from the debug action")
        let cancel = session.pressInPresentedSheet(targetLabel: "Cancel")
        #expect(cancel.found && cancel.accepted, "Cancel button must be pressable in the sheet")
        #expect(try songCount() == 1, "Cancel must not clear the store")
        #expect(session.presentedSheetWindow() == nil, "sheet must dismiss on Cancel")

        // Escape: the sheet's cancel action, store untouched.
        #expect(presentClearSheet(), "clear sheet must re-present")
        let sheet = try #require(session.presentedSheetWindow())
        dispatchEscapeKey(windowNumber: sheet.windowNumber)
        #expect(try songCount() == 1, "Escape must not clear the store")
        #expect(session.presentedSheetWindow() == nil, "sheet must dismiss on Escape")

        // Confirm: the guard dismisses, then clears the store exactly once.
        #expect(presentClearSheet(), "clear sheet must re-present for confirm")
        let confirm = session.pressInPresentedSheet(targetLabel: "Clear")
        #expect(confirm.found && confirm.accepted, "Clear confirm must be pressable in the sheet")
        #expect(try songCount() == 0, "confirm must clear the store")
    }

    /// HPA-1014 constrained-fit check on the REAL start screen (not an
    /// unconstrained sticker): at narrow widths the hero must size in layout
    /// so eyebrow → hero → tagline → Start pill → debug clear stay in order,
    /// never overlap, and fit the column. The accessibility-size pass runs
    /// the same assertions; note macOS `@ScaledMetric` ignores
    /// `dynamicTypeSize` overrides in test hosts (measured in fix round 1:
    /// hero fittingSize identical 644×200 at `.accessibility3` in a window),
    /// so on macOS this pins fit/no-overlap at the constrained layout, while
    /// actual Dynamic Type growth is probed in `ToyboxTypeAccessibilityTests`.
    @Test("constrained Start screen fits without overlap at narrow widths and accessibility sizes")
    func testStartScreenConstrainedFitNoOverlap() throws {
        assertStartScreenFits(
            startScreenFrames(viewport: CGSize(width: 320, height: 640), dynamicTypeSize: .large),
            viewport: CGSize(width: 320, height: 640),
            context: "320pt split"
        )
        assertStartScreenFits(
            startScreenFrames(viewport: CGSize(width: 520, height: 700), dynamicTypeSize: .large),
            viewport: CGSize(width: 520, height: 700),
            context: "520pt split"
        )
        assertStartScreenFits(
            startScreenFrames(viewport: CGSize(width: 320, height: 640), dynamicTypeSize: .accessibility3),
            viewport: CGSize(width: 320, height: 640),
            context: "320pt split at accessibility3"
        )
    }

    private func startScreenFrames(
        viewport: CGSize,
        dynamicTypeSize: DynamicTypeSize
    ) -> (frames: [HostedAccessibilityElementFrameInfo], windowFrame: CGRect) {
        let container = TestContainer.ephemeralContainer()
        let canvas = MainMenuView()
            .environmentObject(MetronomeEngine(audioDriver: RecordingAudioDriver()))
            .environmentObject(PracticeSettingsService())
            .modelContainer(container.container)
            .environment(\.dynamicTypeSize, dynamicTypeSize)
        return hostedAccessibilityFramesAndWindow(of: canvas, viewport: viewport)
    }

    private func assertStartScreenFits(
        _ result: (frames: [HostedAccessibilityElementFrameInfo], windowFrame: CGRect),
        viewport: CGSize,
        context: String
    ) {
        let frames = result.frames
        let windowFrame = result.windowFrame
        func frame(identifier: String) -> CGRect? {
            frames.first { $0.identifier == identifier }?.frame
        }
        func frame(labelContaining needle: String) -> CGRect? {
            frames.first { $0.label.contains(needle) }?.frame
        }
        let eyebrow = frame(identifier: "eyebrowText")
        let hero = frame(identifier: "logoText")
        let tagline = frame(identifier: "subtitleText")
        let pill = frame(identifier: "startButton")
        let clear = frame(labelContaining: "Clear database (debug)")

        guard let eyebrow, let hero, let tagline, let pill, let clear else {
            let dump = frames.map { "\($0.identifier)|\($0.label)|\($0.frame)" }
            Issue.record("\(context): start-screen elements missing; got \(dump)")
            return
        }
        let eyebrowFrame = eyebrow
        let heroFrame = hero
        let taglineFrame = tagline
        let pillFrame = pill
        let clearFrame = clear

        // Order + no overlap: AX frames use a bottom-left origin, so
        // bottom-to-top the stack is clear < pill < tagline < hero <
        // eyebrow, each ending (maxY) at or below the next one's start.
        let orderedBottomToTop = [clearFrame, pillFrame, taglineFrame, heroFrame, eyebrowFrame]
        for index in orderedBottomToTop.indices.dropFirst() {
            let lower = orderedBottomToTop[index - 1]
            let upper = orderedBottomToTop[index]
            #expect(
                lower.maxY <= upper.minY + 1,
                "\(context): elements overlap at index \(index): \(lower) vs \(upper)"
            )
        }

        // Fit: hero and pill lay out inside the column width (the pre-fix
        // scaleEffect wrapper kept the hero's layout ~644pt wide, failing
        // the 320pt case), centered on the same axis.
        #expect(
            heroFrame.width <= viewport.width,
            "\(context): hero layout width \(heroFrame.width) exceeds \(viewport.width)pt column"
        )
        #expect(
            pillFrame.width <= viewport.width && pillFrame.width >= 290,
            "\(context): Start pill must be the 300pt pill inside the column; got \(pillFrame.width)pt"
        )
        #expect(
            abs(heroFrame.midX - pillFrame.midX) <= 2,
            "\(context): hero and pill must share the centered column axis"
        )
        #expect(
            clearFrame.height >= 44,
            "\(context): debug clear must keep its 44pt reachable target; got \(clearFrame.height)pt"
        )

        // Viewport containment: every element's layout frame lies inside
        // the hosting window (1pt tolerance) — order/width alone cannot
        // prove this (a centered overflow keeps order and centers).
        for (name, elementFrame) in [
            ("eyebrow", eyebrowFrame),
            ("hero", heroFrame),
            ("tagline", taglineFrame),
            ("pill", pillFrame),
            ("clear", clearFrame)
        ] {
            #expect(
                elementFrame.minX >= windowFrame.minX - 1
                    && elementFrame.maxX <= windowFrame.maxX + 1
                    && elementFrame.minY >= windowFrame.minY - 1
                    && elementFrame.maxY <= windowFrame.maxY + 1,
                "\(context): \(name) frame \(elementFrame) escapes viewport \(windowFrame)"
            )
        }
    }

    /// HPA-1014 gate flow through the REAL MainMenuView: Start tap → tab
    /// shell → Settings tab → Input push → Back must land on the Settings
    /// list — not Start, not an outer stack. This is the regression the
    /// standalone-stack test above cannot catch (detail pushes retargeting
    /// a removed outer NavigationStack, or Back dropping to Start).
    @Test("hosted MainMenuView flow: Start, Settings tab, Input push, Back lands on Settings")
    func testMainMenuStartSettingsInputBackFlow() throws {
        let container = TestContainer.ephemeralContainer()
        let viewport = CGSize(width: 1280, height: 832)
        let canvas = MainMenuView()
            .environmentObject(MetronomeEngine(audioDriver: RecordingAudioDriver()))
            .environmentObject(PracticeSettingsService())
            .modelContainer(container.container)
            .frame(width: viewport.width, height: viewport.height, alignment: .topLeading)
        let session = HostedAccessibilitySession(of: canvas, viewport: viewport)
        defer { session.close() }

        let startScreen = pollLabels(on: session) { $0.contains("Start") }
        #expect(startScreen.contains("Start"), "start screen must mount first; got \(startScreen)")

        let startPress = session.press(targetLabel: "Start")
        #expect(
            startPress.found && startPress.accepted,
            "Start press failed; labels: \(session.labels().labels)"
        )

        let shell = pollLabels(on: session) { $0.contains("Songs") && !$0.contains("Start") }
        #expect(
            shell.contains("Songs"),
            "tab shell must replace Start after tapping it; got \(shell)"
        )

        // Tab items refuse AX press (returns false), so switch tabs with a
        // real click at the tab item's frame.
        let settingsClicked = session.click(targetLabel: "Settings")
        #expect(settingsClicked, "Settings tab click failed; labels: \(session.labels().labels)")

        let settingsList = pollLabels(on: session) {
            $0.contains("Input Settings, Configure keyboard and MIDI mappings")
        }
        #expect(
            settingsList.contains("Input Settings, Configure keyboard and MIDI mappings"),
            "Settings tab must show the settings list; got \(settingsList)"
        )

        assertInputPushAndBack(on: session)
    }

    /// Polls the live tree until the expected labels replace the previous
    /// state (ContentView's first mount settles asynchronously).
    private func pollLabels(
        on session: HostedAccessibilitySession,
        until predicate: ([String]) -> Bool,
        timeout: TimeInterval = 15
    ) -> [String] {
        let deadline = Date().addingTimeInterval(timeout)
        var labels = session.labels().labels
        while !predicate(labels), Date() < deadline {
            labels = session.labels().labels
        }
        return labels
    }

    /// Input push → Back half of the hosted flow, asserting Back lands on
    /// the Settings list with the tab shell alive and Start gone.
    private func assertInputPushAndBack(on session: HostedAccessibilitySession) {
        let inputPress = session.press(
            targetLabel: "Input Settings, Configure keyboard and MIDI mappings"
        )
        #expect(
            inputPress.found && inputPress.accepted,
            "Input Settings press failed; labels: \(session.labels().labels)"
        )

        let detail = pollLabels(on: session) { $0.contains("Reset All Mappings to Default") }
        #expect(
            detail.contains("Reset All Mappings to Default"),
            "Input detail must push inside the Settings tab; got \(detail)"
        )
        #expect(!detail.contains("Start"), "detail must never fall back to Start; got \(detail)")

        let backPress = session.press(targetLabel: "Back")
        #expect(
            backPress.found && backPress.accepted,
            "Back press failed; labels: \(session.labels().labels)"
        )

        let restored = pollLabels(on: session) {
            $0.contains("Input Settings, Configure keyboard and MIDI mappings")
        }
        #expect(
            restored.contains("Input Settings, Configure keyboard and MIDI mappings"),
            "Back must return to the Settings list; got \(restored)"
        )
        #expect(
            !restored.contains("Reset All Mappings to Default"),
            "Input detail must be popped; got \(restored)"
        )
        #expect(!restored.contains("Start"), "Back must not return to Start; got \(restored)")
        #expect(restored.contains("Songs"), "tab shell must still be alive; got \(restored)")
    }

    /// Dispatches a hardware Escape key-down to the given window (the sheet's
    /// `.cancelAction` shortcut) and pumps the run loop.
    private func dispatchEscapeKey(windowNumber: Int) {
        guard let event = NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: windowNumber,
            context: nil,
            characters: "\u{1B}",
            charactersIgnoringModifiers: "\u{1B}",
            isARepeat: false,
            keyCode: 53
        ) else {
            Issue.record("failed to synthesize Escape key event")
            return
        }
        NSApp.sendEvent(event)
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
    }
#endif
}
