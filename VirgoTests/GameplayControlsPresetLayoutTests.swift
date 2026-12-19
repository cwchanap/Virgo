//
//  GameplayControlsPresetLayoutTests.swift
//  VirgoTests
//
//  HPA-1018 — regular-width transport bar keeps the four speed preset labels
//  on one horizontal line (gallery regression at 1280x832).
//

#if os(macOS)
import SwiftUI
import Testing
@testable import Virgo

@Suite("Gameplay transport preset layout", .serialized)
@MainActor
struct GameplayControlsPresetLayoutTests {
    private func makeControls(speed: Double = 1.0) -> some View {
        let settings = GameplayViewModelTestSupport.makeSettings()
        settings.setSpeed(speed)
        return GameplayControlsView(
            track: DrumTrack.sampleData.first!,
            isPlaying: .constant(false),
            playbackProgress: .constant(0.3),
            metronome: GameplayViewModelTestSupport.makeMetronome(),
            practiceSettings: settings,
            cachedTrackDuration: 180,
            onPlayPause: {},
            onRestart: {},
            onSkipToEnd: {},
            onSpeedChange: { _ in }
        )
    }

    @Test("at 1280x832 the regular transport presets stay on one horizontal line")
    func regularTransportPresetsStaySingleLineAtGalleryWidth() throws {
        let view = makeControls()
            .padding(.horizontal, GameplaySheetMetrics.horizontalMargin)
        let result = hostedAccessibilityFramesAndWindow(
            of: view,
            viewport: CGSize(width: 1_280, height: 832)
        )
        #expect(
            abs(result.windowFrame.height - 88) <= 1,
            "gallery-width transport must use the regular single row; got \(result.windowFrame.height)"
        )
        var presetFrames: [(preset: Int, frame: CGRect)] = []
        for preset in [50, 75, 100, 125] {
            let frame = try #require(
                result.frames.first { $0.label == "Speed \(preset) percent" }?.frame,
                "missing preset Speed \(preset) percent"
            )
            presetFrames.append((preset, frame))
            #expect(
                abs(frame.height - 44) <= 1,
                "preset \(preset) wrapped vertically: \(frame)"
            )
            #expect(
                frame.width >= 50 && frame.width >= frame.height,
                "preset \(preset) was squeezed horizontally: \(frame)"
            )
        }
        for pair in zip(presetFrames, presetFrames.dropFirst()) {
            #expect(
                pair.0.frame.maxX <= pair.1.frame.minX + 1,
                "presets \(pair.0.preset) and \(pair.1.preset) overlap: \(pair.0.frame), \(pair.1.frame)"
            )
        }
    }
}
#endif
