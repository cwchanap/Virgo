//
//  GameplayControlsReadoutLayoutTests.swift
//  VirgoTests
//
//  HPA-1018 / HPA-1098 — the transport bar speed readout stays single-line at
//  regular gallery width and wraps above the slider row at 334pt accessibility
//  sizes.
//

#if os(macOS)
import SwiftUI
import Testing
@testable import Virgo

@Suite("Gameplay transport readout layout", .serialized)
@MainActor
struct GameplayControlsReadoutLayoutTests {
    private func makeControls(
        speed: Double = 1.0,
        track: DrumTrack = DrumTrack.sampleData.first!
    ) -> some View {
        let settings = GameplayViewModelTestSupport.makeSettings()
        settings.setSpeed(speed)
        return GameplayControlsView(
            track: track,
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
            .font(ToyboxType.rubik(19, weight: .black).monospacedDigit())
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("speedReference")
            .accessibilityIdentifier("speedReference")
        let frames = hostedAccessibilityFramesAndWindow(
            of: reference,
            viewport: CGSize(width: 220, height: 80)
        ).frames
        return frames.first { $0.identifier == "speedReference" }?.frame.width ?? 0
    }

    private func assertSpeedReadoutSingleLine<Content: View>(
        of view: Content,
        frames: [HostedAccessibilityElementFrameInfo],
        viewport: CGSize,
        expected: String
    ) throws -> CGRect {
        let node = try #require(
            hostedAccessibilityNode(of: view, viewport: viewport, targetLabel: "Speed"),
            "missing Speed readout"
        )
        #expect(node.value == expected, "readout value \(node.value ?? "nil") != \(expected)")
        let speed = try #require(
            frames.first { $0.identifier == "gameplaySpeedValue" },
            "missing gameplaySpeedValue"
        )
        #expect(speed.label == "Speed")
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

    @Test("at 1280x832 the regular transport keeps the speed readout single-line")
    func regularTransportReadoutStaysSingleLineAtGalleryWidth() throws {
        let baseBPM = DrumTrack.sampleData.first!.bpm
        let viewport = CGSize(width: 1_280, height: 832)
        let slowed = "75% · \(Int((baseBPM * 0.75).rounded())) BPM"
        let aboveFull = "100.11% · \(Int((baseBPM * 1.0011).rounded())) BPM"
        for (speed, expected) in [(1.0, "100%"), (0.75, slowed), (1.0011, aboveFull)] {
            let view = makeControls(speed: speed)
                .padding(.horizontal, GameplaySheetMetrics.horizontalMargin)
            let result = hostedAccessibilityFramesAndWindow(of: view, viewport: viewport)
            #expect(
                abs(result.windowFrame.height - 88) <= 1,
                "gallery-width regular row expected at \(speed); got \(result.windowFrame.height)"
            )
            _ = try assertSpeedReadoutSingleLine(
                of: view,
                frames: result.frames,
                viewport: viewport,
                expected: expected
            )
        }
    }

    private func gaugeReferenceWidth() throws -> CGFloat {
        let reference = Image(systemName: "gauge.with.needle")
            .font(.system(size: 26))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("gaugeReference")
            .accessibilityIdentifier("gaugeReference")
        let frames = hostedAccessibilityFramesAndWindow(
            of: reference,
            viewport: CGSize(width: 80, height: 80)
        ).frames
        return try #require(
            frames.first { $0.identifier == "gaugeReference" }?.frame.width,
            "missing gauge reference"
        )
    }

    private func wrappedReadoutHeight(_ text: String, width: CGFloat) throws -> CGFloat {
        let reference = Text(text)
            .font(ToyboxType.rubik(19, weight: .black).monospacedDigit())
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: width, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("speedReference")
            .accessibilityIdentifier("speedReference")
            .environment(\.dynamicTypeSize, .accessibility3)
        let frames = hostedAccessibilityFramesAndWindow(
            of: reference,
            viewport: CGSize(width: width, height: 420)
        ).frames
        return try #require(
            frames.first { $0.identifier == "speedReference" }?.frame.height,
            "missing speed reference"
        )
    }

    @Test("at 334pt accessibility3 the long speed readout sits above the slider row")
    func compactAccessibilityReadoutFitsAboveSliderRow() throws {
        let speed = 1.5
        let expected = "150% · \(Int((DrumTrack.sampleData.first!.bpm * speed).rounded())) BPM"
        let view = makeControls(speed: speed)
            .environment(\.dynamicTypeSize, .accessibility3)
        let result = hostedAccessibilityFramesAndWindow(
            of: view,
            viewport: CGSize(width: 334, height: 420)
        )
        #expect(abs(result.windowFrame.width - 334) <= 1)
        let readout = try #require(
            result.frames.first { $0.identifier == "gameplaySpeedValue" },
            "missing gameplaySpeedValue"
        )
        #expect(readout.label == "Speed")
        let slider = try #require(
            result.frames.first { $0.label == "Speed, 25 to 150 percent" }?.frame,
            "missing speed slider"
        )
        let click = try #require(
            result.frames.first { $0.label == "Metronome click" }?.frame,
            "missing metronome click button"
        )

        // Complete readout text wrapped at the text column's width (the
        // readout HStack minus its gauge and the 8pt spacing): the mounted
        // readout must be at least as tall, so it is not truncated.
        let gaugeWidth = try gaugeReferenceWidth()
        #expect(gaugeWidth > 0, "gauge reference measured empty")
        let textColumnWidth = readout.frame.width - gaugeWidth - 8
        let referenceHeight = try wrappedReadoutHeight(expected, width: textColumnWidth)
        #expect(
            readout.frame.height >= referenceHeight - 1,
            "readout height \(readout.frame.height) is shorter than wrapped text \(referenceHeight)"
        )
        #expect(
            readout.frame.minY >= slider.maxY - 1 && readout.frame.minY >= click.maxY - 1,
            "readout \(readout.frame) must sit above slider \(slider) and click \(click)"
        )
        #expect(
            !readout.frame.insetBy(dx: 0.5, dy: 0.5).intersects(slider),
            "readout \(readout.frame) overlaps slider \(slider)"
        )
        #expect(
            !readout.frame.insetBy(dx: 0.5, dy: 0.5).intersects(click),
            "readout \(readout.frame) overlaps click \(click)"
        )
        let bounds = result.windowFrame
        for (name, frame) in [("readout", readout.frame), ("slider", slider), ("click", click)] {
            #expect(
                frame.width > 0 && frame.minX >= bounds.minX - 1
                    && frame.maxX <= bounds.minX + 334 + 1,
                "\(name) frame \(frame) escapes the 334pt width"
            )
        }
    }
}
#endif
