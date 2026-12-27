//
//  ComponentRefactoringTests.swift
//  VirgoTests
//
//  Created by Claude Code on 4/8/2025.
//

import Testing
import SwiftUI
@testable import Virgo

@Suite("Component Refactoring Tests")
@MainActor
struct ComponentRefactoringTests {
    @Test("GameplayControlsView renders correctly")
    func testGameplayControlsViewRendering() async throws {
        try await TestSetup.withTestSetup {
            guard let track = DrumTrack.sampleData.first else {
                #expect(false, "Sample track data should be available")
                return
            }

            let practiceSettings = PracticeSettingsService()
            let controlsView = GameplayControlsView(
                track: track,
                isPlaying: .constant(false),
                playbackProgress: .constant(0.25),
                metronome: MetronomeEngine(),
                practiceSettings: practiceSettings,
                cachedTrackDuration: 180.0,
                onPlayPause: {},
                onRestart: {},
                onSkipToEnd: {},
                onSpeedChange: { _ in }
            )

            #expect(controlsView.track.title == track.title)
            #if os(macOS)
            let mounted = SwiftUITestUtilities.assertViewWithEnvironment(
                controlsView,
                size: CGSize(width: 1280, height: 140)
            )
            let texts = SwiftUITestUtilities.renderedTexts(from: mounted.root)
            for string in ["100%", "0:45", "3:00"] {
                #expect(texts.contains(string), "Expected controls texts to include '\(string)', got \(texts)")
            }
            let frames = hostedAccessibilityFramesAndWindow(
                of: controlsView,
                viewport: CGSize(width: 1280, height: 140)
            ).frames
            let identifiers = frames.map(\.identifier)
            for identifier in [
                "gameplayMainRestartButton", "gameplayMainPlayPauseButton", "gameplaySkipToEndButton"
            ] {
                #expect(identifiers.contains(identifier), "Missing controls identifier '\(identifier)'")
            }
            let labels = frames.map(\.label)
            for label in [
                "Restart", "Play", "Skip to end",
                "Speed", "Speed, 25 to 150 percent", "Metronome click"
            ] {
                #expect(labels.contains(label), "Expected controls labels to include '\(label)', got \(labels)")
            }
            #endif
        }
    }

    @Test("GameplayControlsView returns cachedTrackDuration directly (already speed-adjusted)")
    func testGameplayControlsViewAdjustedDuration() async throws {
        try await TestSetup.withTestSetup {
            guard let track = DrumTrack.sampleData.first else {
                #expect(false, "Sample track data should be available")
                return
            }

            let practiceSettings = PracticeSettingsService()
            practiceSettings.setSpeed(0.5)
            let cachedTrackDuration = 180.0 // Already speed-adjusted by calculateTrackDuration()
            let controlsView = GameplayControlsView(
                track: track,
                isPlaying: .constant(false),
                playbackProgress: .constant(0.0),
                metronome: MetronomeEngine(),
                practiceSettings: practiceSettings,
                cachedTrackDuration: cachedTrackDuration,
                onPlayPause: {},
                onRestart: {},
                onSkipToEnd: {},
                onSpeedChange: { _ in }
            )

            // cachedTrackDuration is already divided by speedMultiplier in
            // calculateTrackDuration(), so the view should use it directly.
            #expect(abs(controlsView.cachedTrackDuration - cachedTrackDuration) < 0.001)
            #if os(macOS)
            let mounted = SwiftUITestUtilities.assertViewWithEnvironment(
                controlsView,
                size: CGSize(width: 1280, height: 140)
            )
            let texts = SwiftUITestUtilities.renderedTexts(from: mounted.root)
            #expect(texts.contains("3:00"), "Expected total time 3:00, got \(texts)")
            let expectedReadout = "50% · \(Int((track.bpm * 0.5).rounded())) BPM"
            #expect(texts.contains(expectedReadout), "Expected speed readout \(expectedReadout), got \(texts)")
            #endif
        }
    }
}
