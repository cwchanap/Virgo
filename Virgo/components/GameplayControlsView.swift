//
//  GameplayControlsView.swift
//  Virgo
//
//  Created by Chan Wai Chan on 14/7/2025.
//

import SwiftUI

struct GameplayControlsView: View {
    let track: DrumTrack
    @Binding var isPlaying: Bool
    @Binding var playbackProgress: Double
    @ObservedObject var metronome: MetronomeEngine
    @ObservedObject var practiceSettings: PracticeSettingsService
    /// Track duration from view model, already speed-adjusted by calculateTrackDuration()
    let cachedTrackDuration: Double
    let onPlayPause: () -> Void
    let onRestart: () -> Void
    let onSkipToEnd: () -> Void
    let onSpeedChange: (Double) -> Void
    private let verticalSpaceConstrained: Bool

    init(
        track: DrumTrack,
        isPlaying: Binding<Bool>,
        playbackProgress: Binding<Double>,
        metronome: MetronomeEngine,
        practiceSettings: PracticeSettingsService,
        cachedTrackDuration: Double,
        verticalSpaceConstrained: Bool = false,
        onPlayPause: @escaping () -> Void,
        onRestart: @escaping () -> Void,
        onSkipToEnd: @escaping () -> Void,
        onSpeedChange: @escaping (Double) -> Void
    ) {
        self.track = track
        self._isPlaying = isPlaying
        self._playbackProgress = playbackProgress
        self._metronome = ObservedObject(wrappedValue: metronome)
        self._practiceSettings = ObservedObject(wrappedValue: practiceSettings)
        self.cachedTrackDuration = cachedTrackDuration
        self.verticalSpaceConstrained = verticalSpaceConstrained
        self.onPlayPause = onPlayPause
        self.onRestart = onRestart
        self.onSkipToEnd = onSkipToEnd
        self.onSpeedChange = onSpeedChange
    }

    @Environment(\.colorScheme) private var colorScheme

    private var theme: ToyboxTheme { ToyboxTheme.resolve(colorScheme) }

    var body: some View {
        if verticalSpaceConstrained {
            ViewThatFits(in: .horizontal) {
                compactSingleRowBar
                compactTwoRowBar
                stackedBar
            }
        } else {
            ViewThatFits(in: .horizontal) {
                regularBar
                stackedBar
            }
        }
    }

    // MARK: - Layouts

    private var regularBar: some View {
        HStack(spacing: 16) {
            transportButtons
            progressSection(spacing: 12)
            speedSection
            fineSpeedSection
            clickToggle
        }
        .padding(.leading, 12)
        .padding(.trailing, 16)
        .frame(minHeight: 88)
        .fixedSize(horizontal: false, vertical: true)
        .toyboxSlab(
            fill: theme.card,
            outlineWidth: ToyboxMetrics.outlineWidth,
            cornerRadius: 44,
            shadowOffset: ToyboxMetrics.cardShadow
        )
    }

    private var stackedBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                transportButtons
                progressSection(spacing: 6)
            }
            stackedSpeedRow
            HStack(spacing: 12) {
                fineSpeedSection
                clickToggle
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .toyboxSlab(
            fill: theme.card,
            outlineWidth: ToyboxMetrics.outlineWidth,
            cornerRadius: 28,
            shadowOffset: ToyboxMetrics.cardShadow
        )
    }

    // MARK: - Transport

    private var transportButtons: some View {
        HStack(spacing: 10) {
            ToyboxRoundIconButton(
                systemImage: "backward.end.fill",
                accessibilityLabel: "Restart",
                diameter: 52,
                action: onRestart
            )
            .accessibilityIdentifier("gameplayMainRestartButton")
            .accessibilityHint("Restarts the track from the beginning")

            ToyboxRoundIconButton(
                systemImage: isPlaying ? "pause.fill" : "play.fill",
                accessibilityLabel: isPlaying ? "Pause" : "Play",
                diameter: 64,
                prominent: true,
                action: onPlayPause
            )
            .accessibilityIdentifier("gameplayMainPlayPauseButton")
            .accessibilityHint(isPlaying ? "Pauses playback" : "Starts playback")

            ToyboxRoundIconButton(
                systemImage: "forward.end.fill",
                accessibilityLabel: "Skip to end",
                diameter: 52,
                action: onSkipToEnd
            )
            .accessibilityIdentifier("gameplaySkipToEndButton")
            .accessibilityHint("Jumps to the end of the track")
        }
    }

    private func progressSection(spacing: CGFloat, minimumBarWidth: CGFloat = 0) -> some View {
        let elapsed = formatTime(playbackProgress, durationSeconds: cachedTrackDuration)
        let total = formatDuration(cachedTrackDuration)
        return HStack(spacing: spacing) {
            Text(elapsed)
                .font(ToyboxType.rubik(16, weight: .extraBold).monospacedDigit())
                .foregroundStyle(theme.ink)
                .lineLimit(1)

            ToyboxProgressBar(value: playbackProgress, label: "Song progress")
                .frame(minWidth: minimumBarWidth)

            Text(total)
                .font(ToyboxType.rubik(16, weight: .extraBold).monospacedDigit())
                .foregroundStyle(theme.mutedText)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Playback progress")
        .accessibilityValue("\(elapsed) of \(total)")
    }

    // MARK: - Speed

    /// Speed value and presets share one row at default sizes; at accessibility
    /// text sizes the row wraps so the presets keep the full bar width.
    private var stackedSpeedRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                speedValue
                presetControl
            }
            VStack(alignment: .leading, spacing: 6) {
                speedValue
                flexiblePresetControl
            }
        }
    }

    private var speedSection: some View {
        HStack(spacing: 8) {
            speedValue
            presetControl
        }
    }

    private var speedValue: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Speed")
                .toyboxUppercaseLabel(ToyboxType.statLabel, tracking: ToyboxType.statLabelTracking)
                .foregroundStyle(theme.mutedText)
            Text(practiceSettings.formattedSpeed)
                .font(ToyboxType.rubik(17, weight: .black).monospacedDigit())
                .foregroundStyle(theme.ink)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(practiceSettings.formattedSpeed)
                .accessibilityIdentifier("gameplaySpeedValue")
        }
        .frame(minWidth: 50, alignment: .leading)
    }

    private var presetControl: some View {
        ToyboxSegmentedControl(
            selection: presetSelection,
            options: presetOptions,
            accessibilityLabel: "Speed presets"
        )
        // Keep the four preset labels on one horizontal line; the progress
        // bar is the flexible child that yields width in the regular bar.
        .fixedSize(horizontal: true, vertical: false)
    }

    /// The wrapped stacked row lets the segmented control pick its two-row
    /// fallback when accessibility text no longer fits one line.
    private var flexiblePresetControl: some View {
        ToyboxSegmentedControl(
            selection: presetSelection,
            options: presetOptions,
            accessibilityLabel: "Speed presets"
        )
    }

    private var presetOptions: [ToyboxSegmentOption<Int>] {
        PracticeSettingsService.speedPresets.map { preset in
            let percent = Int((preset * 100).rounded())
            return ToyboxSegmentOption(
                value: percent,
                label: "\(percent)",
                accessibilityLabel: "Speed \(percent) percent"
            )
        }
    }

    /// Integer percent so a slider value that matches no preset selects none.
    private var presetSelection: Binding<Int> {
        Binding(
            get: { Int((practiceSettings.speedMultiplier * 100).rounded()) },
            set: { percent in
                onSpeedChange(Double(percent) / 100)
            }
        )
    }

    private var fineSpeedSection: some View {
        fineSpeedSection(showsRangeLabels: true)
    }

    private var compactFineSpeedSection: some View {
        fineSpeedSection(showsRangeLabels: false)
    }

    private func fineSpeedSection(showsRangeLabels: Bool) -> some View {
        HStack(spacing: 8) {
            if showsRangeLabels {
                Text("25")
                    .font(ToyboxType.rubik(12, weight: .bold))
                    .foregroundStyle(theme.mutedText)
            }

            ToyboxSlider(
                value: speedSliderBinding,
                range: PracticeSettingsService.minSpeed...PracticeSettingsService.maxSpeed,
                step: PracticeSettingsService.speedIncrement,
                label: "Fine speed, 25 to 150 percent",
                valueText: { "\(Int(($0 * 100).rounded()))%" }
            )
            .frame(width: 96)

            if showsRangeLabels {
                Text("150")
                    .font(ToyboxType.rubik(12, weight: .bold))
                    .foregroundStyle(theme.mutedText)
            }
        }
    }

    private var speedSliderBinding: Binding<Double> {
        Binding(
            get: { practiceSettings.speedMultiplier },
            set: { newValue in
                // ToyboxSlider already steps to 5% increments alongside the
                // view model's trailing-edge debounce.
                onSpeedChange(newValue)
            }
        )
    }

    // MARK: - Click

    private var clickToggle: some View {
        ToyboxToggle(
            onLabel: "Click on",
            offLabel: "Click off",
            systemImage: "metronome",
            isOn: clickBinding
        )
    }

    private var clickBinding: Binding<Bool> {
        Binding(
            get: { metronome.isEnabled },
            set: { newValue in
                guard newValue != metronome.isEnabled else { return }
                let effectiveBPM = practiceSettings.effectiveBPM(baseBPM: track.bpm)
                metronome.toggle(bpm: effectiveBPM, timeSignature: track.timeSignature)
            }
        )
    }

    // MARK: - Time Formatting

    private func formatTime(_ progress: Double, durationSeconds: Double) -> String {
        formatDuration(progress * durationSeconds)
    }

    private func formatDuration(_ durationSeconds: Double) -> String {
        let totalSeconds = Int(durationSeconds)
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

#Preview {
    GameplayControlsView(
        track: DrumTrack.sampleData.first!,
        isPlaying: .constant(false),
        playbackProgress: .constant(0.3),
        metronome: MetronomeEngine(),
        practiceSettings: PracticeSettingsService(),
        cachedTrackDuration: 180.0,
        onPlayPause: {},
        onRestart: {},
        onSkipToEnd: {},
        onSpeedChange: { _ in }
    )
    .padding(28)
    .toyboxSurface()
}

/// Short-window transport layouts, split out of the main type body.
private extension GameplayControlsView {
    private var compactSingleRowBar: some View {
        HStack(spacing: 8) {
            transportButtons
            progressSection(spacing: 6, minimumBarWidth: 56)
            speedSection
            compactFineSpeedSection
            clickToggle
        }
        .padding(.horizontal, 10)
        .frame(minWidth: 900, minHeight: 80)
        .fixedSize(horizontal: false, vertical: true)
        .toyboxSlab(
            fill: theme.card,
            outlineWidth: ToyboxMetrics.outlineWidth,
            cornerRadius: 40,
            shadowOffset: ToyboxMetrics.cardShadow
        )
    }

    private var compactTwoRowBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                transportButtons
                progressSection(spacing: 6, minimumBarWidth: 72)
            }
            HStack(spacing: 8) {
                speedSection
                compactFineSpeedSection
                clickToggle
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(minWidth: 620, maxWidth: .infinity, alignment: .leading)
        .toyboxSlab(
            fill: theme.card,
            outlineWidth: ToyboxMetrics.outlineWidth,
            cornerRadius: 32,
            shadowOffset: ToyboxMetrics.cardShadow
        )
    }
}
