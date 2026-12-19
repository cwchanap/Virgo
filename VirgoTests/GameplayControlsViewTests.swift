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

    // MARK: - Preset selection

    @Test("0.80 selects no preset; 0.75 selects only Speed 75 percent")
    func presetSelectionMatchesExactIntegerPercent() throws {
        let unselected = makeControls(speed: 0.80)
        let group = hostedAccessibilityNode(
            of: unselected,
            viewport: Self.regularViewport,
            targetLabel: "Speed presets"
        )
        #expect(group != nil, "presets must expose the 'Speed presets' group label")
        for preset in [50, 75, 100, 125] {
            let label = "Speed \(preset) percent"
            let node = try #require(
                hostedAccessibilityNode(
                    of: unselected,
                    viewport: Self.regularViewport,
                    targetLabel: label
                ),
                "missing preset '\(label)' at 0.80"
            )
            #expect(
                node.isSelected == false,
                "0.80 must select no preset; '\(label)' reported selected"
            )
        }

        let selected = makeControls(speed: 0.75)
        for preset in [50, 100, 125] {
            let label = "Speed \(preset) percent"
            let node = try #require(
                hostedAccessibilityNode(
                    of: selected,
                    viewport: Self.regularViewport,
                    targetLabel: label
                ),
                "missing preset '\(label)' at 0.75"
            )
            #expect(
                node.isSelected == false,
                "'\(label)' must not be selected at 0.75"
            )
        }
        let seventyFive = try #require(
            hostedAccessibilityNode(
                of: selected,
                viewport: Self.regularViewport,
                targetLabel: "Speed 75 percent"
            ),
            "missing preset 'Speed 75 percent' at 0.75"
        )
        #expect(seventyFive.isSelected == true, "'Speed 75 percent' must be selected at 0.75")
    }

    @Test("selecting a preset routes its percent through onSpeedChange")
    func selectingPresetRoutesThroughOnSpeedChange() throws {
        final class SpeedLog {
            var values: [Double] = []
        }
        let log = SpeedLog()
        let view = makeControls(speed: 0.80, onSpeedChange: { log.values.append($0) })

        let press = hostedPerformPress(
            of: view,
            viewport: Self.regularViewport,
            targetLabel: "Speed 75 percent"
        )
        #expect(press.found && press.accepted, "preset 'Speed 75 percent' must accept a press")
        #expect(log.values == [0.75], "expected 0.75 from pressing 'Speed 75 percent', got \(log.values)")
    }

    // MARK: - Slider

    @Test("fine speed slider speaks percent, not the raw multiplier")
    func sliderAccessibilityValueIsPercent() throws {
        let view = makeControls(speed: 0.75)
        let node = try #require(
            hostedAccessibilityNode(
                of: view,
                viewport: Self.regularViewport,
                targetLabel: "Fine speed, 25 to 150 percent"
            ),
            "missing fine speed slider"
        )
        #expect(
            node.value == "75%",
            "slider value must read 75%, not 0.75; got \(node.value ?? "nil")"
        )
    }

    // MARK: - Click toggle

    @Test("Click toggle reads metronome.isEnabled and toggles with the effective BPM")
    func clickToggleReadsMetronomeIsEnabled() async throws {
        let track = DrumTrack.sampleData.first!
        let metronome = GameplayViewModelTestSupport.makeMetronome()
        defer { metronome.stop() }
        let view = makeControls(speed: 0.75, track: track, metronome: metronome)

        let off = try #require(clickNode(of: view, label: "Click off"))
        #expect(off.role == "AXCheckBox" || off.role == "AXSwitch")
        #expect(off.value == "0")
        #expect(clickNode(of: view, label: "Click on") == nil)

        metronome.isEnabled = true
        let on = try #require(clickNode(of: view, label: "Click on"))
        #expect(on.value == "1")
        #expect(clickNode(of: view, label: "Click off") == nil)
        metronome.isEnabled = false

        let press = hostedPerformPress(
            of: view,
            viewport: Self.regularViewport,
            targetLabel: "Click off"
        )
        #expect(press.found && press.accepted, "Click off toggle must accept a press")
        await waitUntilMetronomeEnabled(metronome)
        #expect(metronome.isEnabled, "pressing Click off must enable the metronome")
        #expect(
            abs(metronome.bpm - track.bpm * 0.75) < 0.001,
            "Click must start at the effective BPM; got \(metronome.bpm)"
        )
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

    @Test("Speed value rounds near-step speeds like the slider and presets")
    func speedValueRoundsNearStepSpeeds() {
        let view = makeControls(speed: 1.15 - 0.0005)
        let mounted = SwiftUITestUtilities.assertViewWithEnvironment(view, size: Self.regularViewport)
        let texts = SwiftUITestUtilities.renderedTexts(from: mounted.root)
        #expect(texts.contains("115%"), "expected rounded speed value; got \(texts)")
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
        let click = try #require(result.frames.first { $0.label == "Click off" }?.frame)
        #expect(
            abs((result.windowFrame.maxX - click.maxX) - 16) <= 1,
            "trailing bar padding must be 16pt; got \(result.windowFrame.maxX - click.maxX)"
        )
        let labels = [
            "Restart", "Play", "Skip to end",
            "Speed 50 percent", "Speed 75 percent", "Speed 100 percent", "Speed 125 percent",
            "Fine speed, 25 to 150 percent", "Click off"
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
        "Speed 50 percent", "Speed 75 percent", "Speed 100 percent", "Speed 125 percent",
        "Fine speed, 25 to 150 percent", "Click off"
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
        let preset75 = try #require(controls.first { $0.label == "Speed 75 percent" }?.frame)
        let slider = try #require(
            controls.first { $0.label == "Fine speed, 25 to 150 percent" }?.frame
        )
        #expect(restart.midY > preset75.midY, "transport row must sit above the presets row")
        #expect(preset75.midY > slider.midY, "presets row must sit above the slider row")
    }
}
#endif
