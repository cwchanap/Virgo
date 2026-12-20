//
//  GameplayControlsPresetLayoutTests.swift
//  VirgoTests
//
//  HPA-1018 — transport bar keeps speed readout and preset labels on one
//  horizontal line at regular gallery width and compact stacked width.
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

    private func idealSpeedWidth(_ value: String) -> CGFloat {
        let reference = Text(value)
            .font(ToyboxType.rubik(17, weight: .black).monospacedDigit())
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("speedReference")
            .accessibilityIdentifier("speedReference")
        let frames = hostedAccessibilityFramesAndWindow(
            of: reference,
            viewport: CGSize(width: 200, height: 80)
        ).frames
        return frames.first { $0.identifier == "speedReference" }?.frame.width ?? 0
    }

    private func assertSpeedReadoutSingleLine(
        _ frames: [HostedAccessibilityElementFrameInfo],
        expected: String
    ) throws -> CGRect {
        let speed = try #require(
            frames.first { $0.identifier == "gameplaySpeedValue" },
            "missing gameplaySpeedValue"
        )
        #expect(speed.label == expected)
        #expect(
            speed.frame.height <= 28,
            "speed readout \(expected) wrapped to two lines: \(speed.frame)"
        )
        let idealWidth = idealSpeedWidth(expected)
        #expect(idealWidth > 0)
        #expect(
            speed.frame.width >= idealWidth - 1,
            "speed readout \(expected) squeezed: \(speed.frame.width) < \(idealWidth)"
        )
        return speed.frame
    }

    private func assertPresetsSingleLine(
        _ frames: [HostedAccessibilityElementFrameInfo],
        in viewport: CGRect
    ) throws -> [CGRect] {
        var presetFrames: [(preset: Int, frame: CGRect)] = []
        for preset in [50, 75, 100, 125] {
            let frame = try #require(
                frames.first { $0.label == "Speed \(preset) percent" }?.frame,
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
            #expect(
                frame.width > 0 && frame.height > 0
                    && frame.minX >= viewport.minX - 1 && frame.maxX <= viewport.maxX + 1
                    && frame.minY >= viewport.minY - 1 && frame.maxY <= viewport.maxY + 1,
                "preset \(preset) frame \(frame) escapes viewport \(viewport)"
            )
        }
        for pair in zip(presetFrames, presetFrames.dropFirst()) {
            #expect(
                pair.0.frame.maxX <= pair.1.frame.minX + 1,
                "presets \(pair.0.preset) and \(pair.1.preset) overlap: \(pair.0.frame), \(pair.1.frame)"
            )
        }
        return presetFrames.map(\.frame)
    }

    @Test("at 1280x832 the regular transport keeps speed readout and presets single-line")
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
        let speedFrame = try assertSpeedReadoutSingleLine(result.frames, expected: "100%")
        let presetFrames = try assertPresetsSingleLine(result.frames, in: result.windowFrame)
        for presetFrame in presetFrames {
            #expect(
                !speedFrame.insetBy(dx: 0.5, dy: 0.5).intersects(presetFrame),
                "speed readout \(speedFrame) overlaps preset \(presetFrame)"
            )
        }
    }

    @Test("at 334pt compact stacked layout keeps speed readout and presets single-line")
    func compactTransportKeepsSpeedReadoutAndPresetsSingleLine() throws {
        let result = hostedAccessibilityFramesAndWindow(
            of: makeControls(),
            viewport: CGSize(width: 334, height: 320)
        )
        #expect(abs(result.windowFrame.width - 334) <= 1)
        let speedFrame = try assertSpeedReadoutSingleLine(result.frames, expected: "100%")
        let presetFrames = try assertPresetsSingleLine(result.frames, in: result.windowFrame)
        for presetFrame in presetFrames {
            #expect(
                !speedFrame.insetBy(dx: 0.5, dy: 0.5).intersects(presetFrame),
                "compact speed readout \(speedFrame) overlaps preset \(presetFrame)"
            )
            #expect(
                speedFrame.maxX <= presetFrame.minX + 1,
                "speed readout \(speedFrame) must sit beside presets \(presetFrame) at 334pt"
            )
        }
    }

    @Test("at 300pt the stacked speed row wraps instead of overflowing")
    func compactTransportWrapsSpeedRowWhenTooNarrow() throws {
        let result = hostedAccessibilityFramesAndWindow(
            of: makeControls(),
            viewport: CGSize(width: 300, height: 360)
        )
        #expect(abs(result.windowFrame.width - 300) <= 1)
        let speedFrame = try assertSpeedReadoutSingleLine(result.frames, expected: "100%")
        let presetFrames = try assertPresetsSingleLine(result.frames, in: result.windowFrame)
        for presetFrame in presetFrames {
            #expect(
                !speedFrame.insetBy(dx: 0.5, dy: 0.5).intersects(presetFrame),
                "wrapped speed readout \(speedFrame) overlaps preset \(presetFrame)"
            )
            #expect(
                speedFrame.minY >= presetFrame.maxY - 1,
                "speed readout \(speedFrame) must sit above presets \(presetFrame) when wrapped"
            )
        }
    }
}
#endif
