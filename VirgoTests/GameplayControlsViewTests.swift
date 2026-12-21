//
//  GameplayControlsViewTests.swift
//  VirgoTests
//
//  HPA-1018 Step 5 — Toybox transport bar behavior and compact layout.
//

#if os(macOS)
import SwiftUI
import Testing
@testable import Virgo

@MainActor
@Suite("Gameplay transport bar", .serialized)
struct GameplayControlsViewTests {
    private static let regularViewport = CGSize(width: 1280, height: 140)
    /// 390pt split view minus the production root's 28pt margins on each side.
    private static let compactViewport = CGSize(
        width: 390 - 2 * GameplaySheetMetrics.horizontalMargin,
        height: 320
    )

    private func makeSettings(speed: Double) -> PracticeSettingsService {
        let settings = GameplayViewModelTestSupport.makeSettings()
        settings.setSpeed(speed)
        return settings
    }

    private func makeControls(
        speed: Double = 1.0,
        track: DrumTrack? = nil,
        metronome: MetronomeEngine? = nil,
        cachedTrackDuration: Double = 180,
        isPlaying: Bool = false,
        playbackProgress: Double = 0,
        onPlayPause: @escaping () -> Void = {},
        onRestart: @escaping () -> Void = {},
        onSkipToEnd: @escaping () -> Void = {},
        onSpeedChange: @escaping (Double) -> Void = { _ in }
    ) -> some View {
        GameplayControlsView(
            track: track ?? DrumTrack.sampleData.first!,
            isPlaying: .constant(isPlaying),
            playbackProgress: .constant(playbackProgress),
            metronome: metronome ?? GameplayViewModelTestSupport.makeMetronome(),
            practiceSettings: makeSettings(speed: speed),
            cachedTrackDuration: cachedTrackDuration,
            onPlayPause: onPlayPause,
            onRestart: onRestart,
            onSkipToEnd: onSkipToEnd,
            onSpeedChange: onSpeedChange
        )
    }

    private func clickNode<Content: View>(
        of view: Content,
        label: String
    ) -> HostedAccessibilityNodeInfo? {
        hostedAccessibilityNode(of: view, viewport: Self.regularViewport, targetLabel: label)
    }

    private func waitUntilMetronomeEnabled(_ metronome: MetronomeEngine) async {
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        while !metronome.isEnabled && ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    // MARK: - Speed readout

    private func assertSpeedReadout(
        speed: Double,
        expectedValue: String
    ) throws {
        let view = makeControls(speed: speed)
        let node = try #require(
            hostedAccessibilityNode(
                of: view,
                viewport: Self.regularViewport,
                targetLabel: "Speed"
            ),
            "missing Speed readout at speed \(speed)"
        )
        #expect(node.value == expectedValue)
        let frames = hostedAccessibilityFramesAndWindow(
            of: view,
            viewport: Self.regularViewport
        ).frames
        let readout = try #require(
            frames.first { $0.identifier == "gameplaySpeedValue" },
            "missing gameplaySpeedValue at speed \(speed)"
        )
        #expect(readout.label == "Speed")
    }

    @Test("Speed readout shows 100% at full speed")
    func speedReadoutAtFullSpeed() throws {
        try assertSpeedReadout(speed: 1.0, expectedValue: "100%")
    }

    @Test("Speed readout shows percent and effective BPM when slowed")
    func speedReadoutAtSlowedSpeed() throws {
        let baseBPM = DrumTrack.sampleData.first!.bpm
        let slowedBPM = Int((baseBPM * 0.75).rounded())
        try assertSpeedReadout(speed: 0.75, expectedValue: "75% · \(slowedBPM) BPM")
    }

    @Test("Speed readout shows two decimals for off-grid speeds just above 100%")
    func speedReadoutAboveFullSpeed() throws {
        let baseBPM = DrumTrack.sampleData.first!.bpm
        let fastBPM = Int((baseBPM * 1.0011).rounded())
        try assertSpeedReadout(speed: 1.0011, expectedValue: "100.11% · \(fastBPM) BPM")
    }

    // MARK: - Slider

    @Test("speed slider speaks percent, not the raw multiplier")
    func sliderAccessibilityValueIsPercent() throws {
        let view = makeControls(speed: 0.75)
        let node = try #require(
            hostedAccessibilityNode(
                of: view,
                viewport: Self.regularViewport,
                targetLabel: "Speed, 25 to 150 percent"
            ),
            "missing speed slider"
        )
        #expect(
            node.value == "75%",
            "slider value must read 75%, not 0.75; got \(node.value ?? "nil")"
        )
    }

    @Test("regular bar slider frame does not move when the readout grows")
    func regularBarSliderStaysStillAsReadoutGrows() throws {
        func sliderLeadingInset(atSpeed speed: Double) throws -> CGFloat {
            let result = hostedAccessibilityFramesAndWindow(
                of: makeControls(speed: speed),
                viewport: Self.regularViewport
            )
            let slider = try #require(
                result.frames.first { $0.label == "Speed, 25 to 150 percent" }?.frame,
                "missing speed slider at speed \(speed)"
            )
            return slider.minX - result.windowFrame.minX
        }
        let fullSpeed = try sliderLeadingInset(atSpeed: 1.0)
        for (speed, expected) in [(0.75, "slowed"), (1.0011, "above 100%")] {
            let inset = try sliderLeadingInset(atSpeed: speed)
            #expect(
                abs(fullSpeed - inset) <= 0.5,
                "slider moved from \(fullSpeed) to \(inset) at \(expected) readout"
            )
        }
    }

    // MARK: - Click button

    @Test("Metronome click button reads Off, enables the metronome and re-renders On")
    func clickButtonReadsMetronomeIsEnabled() async throws {
        let track = DrumTrack.sampleData.first!
        let metronome = GameplayViewModelTestSupport.makeMetronome()
        defer { metronome.stop() }
        let view = makeControls(speed: 0.75, track: track, metronome: metronome)

        let off = try #require(clickNode(of: view, label: "Metronome click"))
        #expect(off.role == "AXButton")
        #expect(off.value == "Off")
        #expect(off.help == "Metronome click")

        let press = hostedPerformPress(
            of: view,
            viewport: Self.regularViewport,
            targetLabel: "Metronome click"
        )
        #expect(press.found && press.accepted, "Metronome click button must accept a press")
        await waitUntilMetronomeEnabled(metronome)
        #expect(metronome.isEnabled, "pressing Metronome click must enable the metronome")
        #expect(
            abs(metronome.bpm - track.bpm * 0.75) < 0.001,
            "Click must start at the effective BPM; got \(metronome.bpm)"
        )

        let on = try #require(clickNode(of: view, label: "Metronome click"))
        #expect(on.value == "On")
        #expect(on.help == "Metronome click")
    }

    // MARK: - Progress readout

    @Test("Playback progress keeps the combined accessibility label and value")
    func playbackProgressExposesCombinedReadout() throws {
        let view = makeControls(speed: 1.0, cachedTrackDuration: 180, playbackProgress: 0.25)
        let node = try #require(
            hostedAccessibilityNode(
                of: view,
                viewport: Self.regularViewport,
                targetLabel: "Playback progress"
            ),
            "missing Playback progress element"
        )
        #expect(node.value == "0:45 of 3:00")
    }

    @Test("Speed readout rounds near-step speeds like the slider")
    func speedValueRoundsNearStepSpeeds() {
        let track = DrumTrack.sampleData.first!
        let speed = 1.15 - 0.0005
        let view = makeControls(speed: speed, track: track)
        let mounted = SwiftUITestUtilities.assertViewWithEnvironment(view, size: Self.regularViewport)
        let texts = SwiftUITestUtilities.renderedTexts(from: mounted.root)
        let expectedBPM = Int((track.bpm * speed).rounded())
        #expect(
            texts.contains("115% · \(expectedBPM) BPM"),
            "expected rounded speed readout; got \(texts)"
        )
    }

    // MARK: - Layout

    @Test("regular width lays out the 88pt single row")
    func regularWidthUsesSingleRow() throws {
        let view = makeControls(speed: 1.0)
        let result = hostedAccessibilityFramesAndWindow(
            of: view,
            viewport: Self.regularViewport
        )
        #expect(
            abs(result.windowFrame.height - 88) <= 1,
            "regular transport bar must be 88pt tall; got \(result.windowFrame.height)"
        )
        #expect(
            abs(result.windowFrame.width - Self.regularViewport.width) <= 1,
            "regular transport bar must fill the proposed width; got \(result.windowFrame.width)"
        )
        let click = try #require(result.frames.first { $0.label == "Metronome click" }?.frame)
        #expect(
            abs((result.windowFrame.maxX - click.maxX) - 16) <= 1,
            "trailing bar padding must be 16pt; got \(result.windowFrame.maxX - click.maxX)"
        )
        let labels = [
            "Restart", "Play", "Skip to end",
            "Speed", "Speed, 25 to 150 percent", "Metronome click"
        ]
        let midYs = labels.compactMap { label in
            result.frames.first(where: { $0.label == label })?.frame.midY
        }
        #expect(midYs.count == labels.count, "missing regular controls; frames: \(result.frames.map(\.label))")
        if let first = midYs.first {
            for midY in midYs {
                #expect(abs(midY - first) <= 1, "regular controls must share one row")
            }
        }
    }

    private static let compactControlLabels = [
        "Restart", "Play", "Skip to end",
        "Speed", "Speed, 25 to 150 percent", "Metronome click"
    ]

    private func assertControlsContainedAndDisjoint(
        _ frames: [HostedAccessibilityElementFrameInfo],
        in viewport: CGRect
    ) throws -> [(label: String, frame: CGRect)] {
        var controls: [(label: String, frame: CGRect)] = []
        for label in Self.compactControlLabels {
            guard let element = frames.first(where: { $0.label == label }) else {
                Issue.record(
                    "missing compact control '\(label)'; frames: \(frames.map(\.label))"
                )
                continue
            }
            controls.append((label, element.frame))
            let frame = element.frame
            #expect(
                frame.minX >= viewport.minX - 1
                    && frame.maxX <= viewport.maxX + 1
                    && frame.minY >= viewport.minY - 1
                    && frame.maxY <= viewport.maxY + 1,
                "'\(label)' frame \(frame) escapes viewport \(viewport)"
            )
        }
        #expect(controls.count == Self.compactControlLabels.count)
        for i in controls.indices {
            for j in controls.indices where j > i {
                let a = controls[i]
                let b = controls[j]
                let overlaps = a.frame.insetBy(dx: 0.5, dy: 0.5)
                    .intersects(b.frame.insetBy(dx: 0.5, dy: 0.5))
                #expect(
                    !overlaps,
                    "'\(a.label)' \(a.frame) overlaps '\(b.label)' \(b.frame) at compact width"
                )
            }
        }
        return controls
    }

    @Test("at 390pt the bar stacks and every control is contained without overlap")
    func compactWidthUsesStackedLayout() throws {
        let view = makeControls(speed: 1.0)
        let result = hostedAccessibilityFramesAndWindow(
            of: view,
            viewport: Self.compactViewport
        )
        // The host must not silently expand past the requested 334pt content
        // width; containment below is checked against that fixed rect.
        let requestedWidth = Self.compactViewport.width
        #expect(
            abs(requestedWidth - 334) <= 1,
            "390pt split view minus 28pt margins must be 334pt; got \(requestedWidth)"
        )
        #expect(
            abs(result.windowFrame.width - requestedWidth) <= 1,
            "host width must be 334pt; expanded to \(result.windowFrame.width)pt"
        )
        let viewport = CGRect(
            x: result.windowFrame.minX,
            y: result.windowFrame.minY,
            width: requestedWidth,
            height: result.windowFrame.height
        )
        let controls = try assertControlsContainedAndDisjoint(result.frames, in: viewport)

        // Screen coordinates are bottom-left origin: upper rows have larger Y.
        let restart = try #require(controls.first { $0.label == "Restart" }?.frame)
        let readout = try #require(controls.first { $0.label == "Speed" }?.frame)
        let slider = try #require(
            controls.first { $0.label == "Speed, 25 to 150 percent" }?.frame
        )
        let click = try #require(controls.first { $0.label == "Metronome click" }?.frame)
        #expect(restart.midY > readout.midY, "transport row must sit above the speed readout")
        #expect(readout.midY > slider.midY, "speed readout must sit above the slider row")
        #expect(abs(slider.midY - click.midY) <= 1, "slider and click must share a row")
    }
}
#endif
