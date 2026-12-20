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

    @Test("GameplayHeaderView renders chart metadata, chips and tiles")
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
            let practiceSettings = GameplayViewModelTestSupport.makeSettings()

            let view = GameplayHeaderView(
                track: DrumTrack(chart: chart),
                viewModel: nil,
                practiceSettings: practiceSettings,
                onDismiss: {}
            )
            .toyboxSurface()

#if os(macOS)
            let mounted = SwiftUITestUtilities.assertViewWithEnvironment(
                view,
                size: CGSize(width: 1280, height: 120)
            )
            let texts = SwiftUITestUtilities.renderedTexts(from: mounted.root)
            for string in ["Header Song", "Header Artist", "Hard 70", "160 BPM", "SCORE", "ACCURACY", "TIMING", "0"] {
                #expect(texts.contains(string), "Expected header texts to include '\(string)', got \(texts)")
            }
            #expect(!texts.contains("QLTY"))

            let identifiers = SwiftUITestUtilities.renderedIdentifiers(from: mounted.root)
            assertNoHeaderTransportControls(in: identifiers)

            let frames = hostedAccessibilityFramesAndWindow(
                of: view,
                viewport: CGSize(width: 1280, height: 120)
            ).frames
            let labels = frames.map(\.label)
            #expect(labels.contains("Hard 70"))
            #expect(labels.contains("160 BPM"))
            #expect(labels.contains("Score, 0"))
            #expect(labels.contains("Accuracy, 0%"))
            #expect(labels.contains("Timing, 0%"))
            #expect(labels.contains("0× Combo"))
            let hostedIdentifiers = frames.map(\.identifier)
            #expect(hostedIdentifiers.contains("gameplayBackButton"))
            assertNoHeaderTransportControls(in: hostedIdentifiers)
#else
            _ = view
#endif
        }
    }

    @Test("GameplayHeaderView renders score snapshot stats")
    func testGameplayHeaderViewRendersScoreSnapshotStats() async throws {
        try await TestSetup.withTestSetup {
            let vm = await GameplayViewModelTestSupport.makePreparedViewModel()
            defer { vm.cleanup() }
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

            let view = GameplayHeaderView(
                track: try #require(vm.track),
                viewModel: vm,
                practiceSettings: vm.practiceSettings,
                onDismiss: {}
            )
            .toyboxSurface()

#if os(macOS)
            let mounted = SwiftUITestUtilities.assertViewWithEnvironment(
                view,
                size: CGSize(width: 1280, height: 130)
            )
            let texts = SwiftUITestUtilities.renderedTexts(from: mounted.root)
            for string in ["SCORE", "ACCURACY", "TIMING", "100%", "1×", "COMBO", "Medium 50", "120 BPM"] {
                #expect(texts.contains(string), "Expected header texts to include '\(string)', got \(texts)")
            }
            #expect(!texts.contains("QLTY"))

            let identifiers = SwiftUITestUtilities.renderedIdentifiers(from: mounted.root)
            assertNoHeaderTransportControls(in: identifiers)

            let frames = hostedAccessibilityFramesAndWindow(
                of: view,
                viewport: CGSize(width: 1280, height: 140)
            ).frames
            let labels = frames.map(\.label)
            #expect(labels.contains("Medium 50"))
            #expect(labels.contains("120 BPM"))
            #expect(labels.contains("Score, 100"))
            #expect(labels.contains("Accuracy, 100%"))
            #expect(labels.contains("Timing, 100%"))
            #expect(labels.contains("1× Combo"))
            let hostedIdentifiers = frames.map(\.identifier)
            assertNoHeaderTransportControls(in: hostedIdentifiers)
#else
            _ = view
#endif
        }
    }

    @Test("GameplayHeaderView uses compact score layout at compact portrait width")
    func testGameplayHeaderViewUsesCompactScoreLayoutAtPortraitWidth() async throws {
        try await TestSetup.withTestSetup {
            let vm = await GameplayViewModelTestSupport.makePreparedViewModel()
            defer { vm.cleanup() }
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
            let header = GameplayHeaderView(
                track: track,
                viewModel: vm,
                practiceSettings: vm.practiceSettings,
                onDismiss: {}
            )
            .toyboxSurface()

#if os(macOS)
            // 390pt split view minus the root's 28pt horizontal margins.
            let compactSize = CGSize(width: compactHeaderContentWidth, height: 320)
            let mountedView = SwiftUITestUtilities.assertViewWithEnvironment(header, size: compactSize)
            let texts = SwiftUITestUtilities.renderedTexts(from: mountedView.root)

            for string in ["SCORE", "ACCURACY", "TIMING", "100%", "1×", "COMBO", "Medium 50", "120 BPM"] {
                #expect(
                    texts.contains(string),
                    "Expected compact header texts to include '\(string)', got \(texts)"
                )
            }
            #expect(!texts.contains("QLTY"))

            let identifiers = SwiftUITestUtilities.renderedIdentifiers(from: mountedView.root)
            assertNoHeaderTransportControls(in: identifiers)

            try assertCompactHeaderFrames(vm: vm, header: header)
#else
            _ = header
#endif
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
