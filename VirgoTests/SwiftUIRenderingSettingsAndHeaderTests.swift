//
//  SwiftUIRenderingSettingsAndHeaderTests.swift
//  VirgoTests
//
//  Created by Devin on 30/5/2026.
//

import Testing
import SwiftUI
import Foundation
import SwiftData
#if os(macOS)
import AppKit
#endif
@testable import Virgo

@Suite("SwiftUI Settings and Header Rendering Tests", .serialized)
@MainActor
struct SwiftUIRenderingSettingsAndHeaderTests {
    @Test("ProfileView renders inside a navigation stack")
    func testProfileViewRendering() async throws {
        try await TestSetup.withTestSetup {
            let view = NavigationStack {
                ProfileView()
            }

            SwiftUITestUtilities.assertViewWithEnvironment(view)
        }
    }

    @Test("InputSettingsView renders its default mapping state")
    func testInputSettingsViewRendering() async throws {
        try await TestSetup.withTestSetup {
            SwiftUITestUtilities.assertViewWithEnvironment(
                InputSettingsView(),
                size: CGSize(width: 1440, height: 1400)
            )
        }
    }

    @Test("InputSettingsView renders key capture overlay state")
    func testInputSettingsViewRenderingWithCaptureOverlay() async throws {
        try await TestSetup.withTestSetup {
            #if os(macOS)
            let keyCaptureState = InputKeyCaptureState()
            keyCaptureState.selectedDrumType = .snare
            keyCaptureState.isCapturingKey = true
            let mountedView = SwiftUITestUtilities.assertViewWithEnvironment(
                InputSettingsView(keyCaptureState: keyCaptureState),
                size: CGSize(width: 1440, height: 1400)
            )
            let renderedTexts = SwiftUITestUtilities.renderedTexts(from: mountedView.root)
            #expect(
                renderedTexts.contains("Press any key"),
                "Expected the mounted overlay prompt to be rendered; got \(renderedTexts)"
            )
            #expect(
                renderedTexts.contains("for \(DrumType.snare.description)"),
                "Expected the mounted overlay to include the selected drum; got \(renderedTexts)"
            )
            #endif
        }
    }

    // MARK: - keyCapturingOverlay (consolidated from SecondWaveCoverageTests)

    @Test("InputSettingsView.keyCapturingOverlay renders without a drum selection")
    func testKeyCapturingOverlayRendersWithoutDrumSelection() async throws {
        try await TestSetup.withTestSetup {
            let keyCaptureState = InputKeyCaptureState()
            keyCaptureState.isCapturingKey = true

            SwiftUITestUtilities.assertViewWithEnvironment(
                InputSettingsView(keyCaptureState: keyCaptureState),
                size: CGSize(width: 1024, height: 768)
            )
        }
    }

    // MARK: - InputKeyCaptureViewModel (consolidated from InputNotationCoverageTests)

    @Test("InputKeyCaptureViewModel mirrors the injected capture state")
    func inputKeyCaptureViewModelMirrorsInjectedState() async throws {
        try await TestSetup.withTestSetup {
            let keyCaptureState = InputKeyCaptureState()
            let viewModel = InputKeyCaptureViewModel(state: keyCaptureState)

            viewModel.startCapture(for: .snare)

            let started = await TestHelpers.waitFor {
                viewModel.selectedDrumType == .snare &&
                    viewModel.isCapturingKey &&
                    keyCaptureState.selectedDrumType == .snare &&
                    keyCaptureState.isCapturingKey
            }
            #expect(started, "Expected startCapture(for:) to update the shared capture state")

            viewModel.cancelCapture()

            let cancelled = await TestHelpers.waitFor {
                viewModel.selectedDrumType == nil &&
                    !viewModel.isCapturingKey &&
                    keyCaptureState.selectedDrumType == nil &&
                    !keyCaptureState.isCapturingKey
            }
            #expect(cancelled, "Expected cancelCapture() to clear the shared capture state")
        }
    }

    @Test("InputKeyCaptureViewModel deallocates after references are released")
    func inputKeyCaptureViewModelDeallocatesAfterRelease() async throws {
        try await TestSetup.withTestSetup {
            let keyCaptureState = InputKeyCaptureState()
            weak var weakViewModel: InputKeyCaptureViewModel?

            var viewModel: InputKeyCaptureViewModel? = InputKeyCaptureViewModel(state: keyCaptureState)
            weakViewModel = viewModel

            #expect(weakViewModel != nil)

            viewModel = nil
            await Task.yield()

            #expect(weakViewModel == nil, "View model should release its Combine subscriptions on deinit")
        }
    }

    // MARK: - InputSettingsView MIDI panels (consolidated from InputSettingsMIDICoverageTests)

    private final class StubMIDISourceProvider: MIDISourceProviding {
        let sources: [MIDISourceDescriptor]

        init(_ sources: [MIDISourceDescriptor]) {
            self.sources = sources
        }

        func currentSources() -> [MIDISourceDescriptor] {
            sources
        }
    }

    @Test("InputSettingsView renders source picker and diagnostics panel")
    func inputSettingsViewRendersMIDISourceAndDiagnostics() async throws {
        try await TestSetup.withTestSetup {
            let (settings, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
                suiteName: "InputSettingsMIDICoverageTests.testInputSettingsViewRendersMIDISourceAndDiagnostics"
            )
            defer { userDefaults.removePersistentDomain(forName: suiteName) }
            let registry = MIDIDeviceRegistry(
                settingsManager: settings,
                sourceProvider: StubMIDISourceProvider([
                    .init(id: "source-2", displayName: "TD-17", isConnected: true)
                ])
            )
            let diagnostics = MIDIDiagnosticsStore()
            diagnostics.record(
                event: MIDINoteEvent(sourceID: "source-2", channel: 9, note: 38, velocity: 120, hostTime: 10),
                mappedDrumType: .snare,
                sourceDisplayName: "TD-17"
            )

            let mounted = SwiftUITestUtilities.assertViewWithEnvironment(
                InputSettingsView(
                    settingsManager: settings,
                    midiDeviceRegistry: registry,
                    midiDiagnosticsStore: diagnostics,
                    midiLearnSession: MIDILearnSession(settingsManager: settings)
                ),
                size: CGSize(width: 1440, height: 1400)
            )

            let texts = SwiftUITestUtilities.renderedTexts(from: mounted.root)
            #expect(texts.contains("Gameplay MIDI Source"))
            #expect(texts.contains("TD-17"))
            #expect(texts.contains("Last MIDI Event"))
            #expect(texts.contains("Channel 10"))
            #expect(texts.contains("Learn"))
        }
    }

    @Test("InputSettingsView renders replace action and learn feedback")
    func inputSettingsViewRendersReplaceAndLearnFeedback() async throws {
        try await TestSetup.withTestSetup {
            let (settings, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
                suiteName: "InputSettingsMIDICoverageTests.testInputSettingsViewRendersReplaceAndLearnFeedback"
            )
            defer { userDefaults.removePersistentDomain(forName: suiteName) }
            settings.setSelectedMIDISource(id: "source-2", displayName: "TD-17")
            settings.setMidiMapping(38, for: .kick)

            let learnSession = MIDILearnSession(settingsManager: settings)
            learnSession.beginCapture(for: .snare)
            _ = learnSession.consume(
                MIDINoteEvent(sourceID: "source-2", channel: 9, note: 38, velocity: 120, hostTime: 10),
                selectedSourceID: "source-2"
            )

            let mounted = SwiftUITestUtilities.assertViewWithEnvironment(
                InputSettingsView(
                    settingsManager: settings,
                    midiLearnSession: learnSession
                ),
                size: CGSize(width: 1440, height: 1400)
            )

            let texts = SwiftUITestUtilities.renderedTexts(from: mounted.root)
            #expect(texts.contains("Replace"))
            #expect(texts.contains("Replaced Kick with Snare for note 38"))
        }
    }

    @Test("MetronomeView renders practice tips and settings layout")
    func testMetronomeViewRendering() async throws {
        try await TestSetup.withTestSetup {
            let view = NavigationStack {
                MetronomeView()
            }
            .environmentObject(MetronomeEngine(audioDriver: RecordingAudioDriver()))

            SwiftUITestUtilities.assertViewWithEnvironment(view)
        }
    }

    @Test("GameplayHeaderView renders score and transport controls")
    func testGameplayHeaderViewRendering() async throws {
        try await TestSetup.withTestSetup {
            let chart = Chart(difficulty: .hard, level: 70)
            let song = Song(
                title: "Header Song",
                artist: "Header Artist",
                bpm: 160,
                duration: "2:34",
                genre: "Render Test",
                charts: [chart]
            )
            chart.song = song
            let track = DrumTrack(chart: chart)

            let view = GameplayHeaderView(
                track: track,
                isPlaying: .constant(true),
                viewModel: nil,
                onDismiss: {},
                onPlayPause: {},
                onRestart: {}
            )
            .background(Color.black)

            SwiftUITestUtilities.assertViewWithEnvironment(view, size: CGSize(width: 1280, height: 120))
        }
    }

    @Test("GameplayHeaderView renders score snapshot stats")
    func testGameplayHeaderViewRendersScoreSnapshotStats() async throws {
        try await TestSetup.withTestSetup {
            let vm = await GameplayViewModelTestSupport.makePreparedViewModel()
            vm.isPlaying = true
            let note = try #require(vm.cachedNotes.first)
            let result = NoteMatchResult(
                hitInput: InputHit(drumType: .kick, velocity: 1.0, timestamp: Date()),
                matchedNote: note,
                timingAccuracy: .perfect,
                measureNumber: note.measureNumber,
                measureOffset: note.measureOffset,
                timingError: 0.0
            )
            vm.recordHit(result: result)

            let track = try #require(vm.track)
            let view = GameplayHeaderView(
                track: track,
                isPlaying: .constant(true),
                viewModel: vm,
                onDismiss: {},
                onPlayPause: {},
                onRestart: {}
            )
            .background(Color.black)

            SwiftUITestUtilities.assertView(
                view,
                containsStrings: ["SCORE", "ACC", "QLTY", "100%", "1x"],
                size: CGSize(width: 1280, height: 130)
            )
            vm.cleanup()
        }
    }

    @Test("GameplayHeaderView uses compact score layout at compact portrait width")
    func testGameplayHeaderViewUsesCompactScoreLayoutAtPortraitWidth() async throws {
        try await TestSetup.withTestSetup {
            let vm = await GameplayViewModelTestSupport.makePreparedViewModel()
            vm.isPlaying = true
            let note = try #require(vm.cachedNotes.first)
            let result = NoteMatchResult(
                hitInput: InputHit(drumType: .kick, velocity: 1.0, timestamp: Date()),
                matchedNote: note,
                timingAccuracy: .perfect,
                measureNumber: note.measureNumber,
                measureOffset: note.measureOffset,
                timingError: 0.0
            )
            vm.recordHit(result: result)

            let track = try #require(vm.track)
            let view = GameplayHeaderView(
                track: track,
                isPlaying: .constant(true),
                viewModel: vm,
                onDismiss: {},
                onPlayPause: {},
                onRestart: {}
            )
            .background(Color.black)

            let mountedView = SwiftUITestUtilities.assertViewWithEnvironment(
                view,
                size: CGSize(width: 390, height: 160)
            )
            let texts = SwiftUITestUtilities.renderedTexts(from: mountedView.root)

            for string in ["SCORE", "ACC", "QLTY", "100%", "1x"] {
                #expect(
                    texts.contains(string),
                    "Expected compact header texts to include '\(string)', got \(texts)"
                )
            }

            vm.cleanup()
        }
    }

    @Test("MainMenuView renders the start menu without entering ContentView")
    func testMainMenuViewRendersStartMenu() async throws {
        try await TestSetup.withTestSetup {
            let menu = MainMenuView()

            SwiftUITestUtilities.assertView(
                menu,
                containsStrings: [
                    "VIRGO",
                    "Start",
                    "DRUM PRACTICE FOR IPAD AND MAC",
                    "Read the notes. Hit the drums. Get a score."
                ],
                excludesStrings: ["START", "Music App"],
                size: CGSize(width: 1024, height: 768)
            )
        }
    }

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

    /// HPA-1014 regression: with Task 1's outer NavigationStack gone, the
    /// Settings tab's own stack owns this push — Input's Back must return to
    /// Settings (never to Start, which no longer exists once started).
    @Test("Settings Input push then Back returns to Settings")
    func testSettingsInputBackReturnsToSettings() {
        let viewport = CGSize(width: 1280, height: 1000)
        let canvas = NavigationStack {
            SettingsView()
        }
        .environmentObject(MetronomeEngine(audioDriver: RecordingAudioDriver()))
        let session = HostedAccessibilitySession(of: canvas, viewport: viewport)
        defer { session.close() }

        let list = session.labels().labels
        #expect(
            list.contains("Input Settings, Configure keyboard and MIDI mappings"),
            "settings list missing; got \(list)"
        )

        let push = session.press(targetLabel: "Input Settings, Configure keyboard and MIDI mappings")
        #expect(push.found && push.accepted, "Input Settings press failed; labels: \(session.labels().labels)")

        let detail = session.labels().labels
        #expect(
            detail.contains("Reset All Mappings to Default"),
            "input detail missing after push; got \(detail)"
        )
        #expect(
            !detail.contains("Input Settings, Configure keyboard and MIDI mappings"),
            "settings list must be pushed away; got \(detail)"
        )

        let back = session.press(targetLabel: "Back")
        #expect(back.found && back.accepted, "Back press failed; labels: \(session.labels().labels)")

        let restored = session.labels().labels
        #expect(
            restored.contains("Input Settings, Configure keyboard and MIDI mappings"),
            "Back must return to Settings; got \(restored)"
        )
        #expect(
            !restored.contains("Reset All Mappings to Default"),
            "input detail must be popped; got \(restored)"
        )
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

    // MARK: - Settings views (consolidated from SwiftUIRenderingCoverageTests)

    @Test("SettingsView renders inside a navigation stack")
    func testSettingsViewRendering() async throws {
        try await TestSetup.withTestSetup {
            let view = NavigationStack {
                SettingsView()
            }
            .environmentObject(MetronomeEngine(audioDriver: RecordingAudioDriver()))

            SwiftUITestUtilities.assertViewWithEnvironment(view)
        }
    }

    @Test("AudioSettingsView renders its sections")
    func testAudioSettingsViewRendering() async throws {
        try await TestSetup.withTestSetup {
            let view = NavigationStack {
                AudioSettingsView()
            }

            SwiftUITestUtilities.assertViewWithEnvironment(view)
        }
    }

    @Test("DrumNotationSettingsView renders interactive notation controls")
    func testDrumNotationSettingsViewRendering() async throws {
        try await TestSetup.withTestSetup {
            let view = NavigationStack {
                DrumNotationSettingsView()
            }

            SwiftUITestUtilities.assertViewWithEnvironment(
                view,
                size: CGSize(width: 1280, height: 1600)
            )
        }
    }
}
