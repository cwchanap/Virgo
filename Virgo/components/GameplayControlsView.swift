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
            speedSection(sliderWidth: 230)
            clickButton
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
            speedReadout(reserved: false)
            HStack(spacing: 12) {
                flexibleSpeedSlider
                clickButton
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

    private func speedSection(sliderWidth: CGFloat) -> some View {
        HStack(spacing: 8) {
            speedReadout(reserved: true)
            speedSlider(width: sliderWidth)
        }
    }

    private func speedReadout(reserved: Bool) -> some View {
        let text = PracticeSettingsService.speedReadout(
            speed: practiceSettings.speedMultiplier,
            baseBPM: track.bpm
        )
        let font = ToyboxType.rubik(19, weight: .black).monospacedDigit()
        return HStack(spacing: 8) {
            Image(systemName: "gauge.with.needle")
                .font(.system(size: 26))
                .foregroundStyle(theme.ink)
                .accessibilityHidden(true)
            if reserved {
                // Reserve the widest 3-digit-BPM readout (including off-grid
                // speeds just above 100%) so the slider never moves under the
                // pointer while the readout text changes.
                ZStack(alignment: .leading) {
                    Text("100.00% · 888 BPM")
                        .font(font)
                        .fixedSize(horizontal: true, vertical: false)
                        .hidden()
                    Text(text)
                        .font(font)
                        .foregroundStyle(theme.ink)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                // ponytail: a 4-digit effective BPM overflows this reserve;
                // widen the template if such charts appear.
            } else {
                Text(text)
                    .font(font)
                    .foregroundStyle(theme.ink)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Speed")
        .accessibilityValue(text)
        .accessibilityIdentifier("gameplaySpeedValue")
    }

    private func speedSlider(width: CGFloat) -> some View {
        speedSliderControl
            .frame(width: width)
    }

    private var flexibleSpeedSlider: some View {
        speedSliderControl
            .frame(maxWidth: 230)
    }

    private var speedSliderControl: some View {
        ToyboxSlider(
            value: speedSliderBinding,
            range: PracticeSettingsService.minSpeed...PracticeSettingsService.maxSpeed,
            step: PracticeSettingsService.speedIncrement,
            ticks: PracticeSettingsService.speedTickMarks,
            label: "Speed, 25 to 150 percent",
            valueText: { "\(Int(($0 * 100).rounded()))%" }
        )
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

    private var clickButton: some View {
        ToyboxRoundIconButton(
            accessibilityLabel: "Metronome click",
            diameter: 52,
            prominent: metronome.isEnabled,
            action: toggleClick
        ) {
            MetronomeClickGlyph(isOn: metronome.isEnabled)
        }
        .accessibilityValue(metronome.isEnabled ? "On" : "Off")
        .accessibilityIdentifier("gameplayClickButton")
    }

    private func toggleClick() {
        let effectiveBPM = practiceSettings.effectiveBPM(baseBPM: track.bpm)
        metronome.toggle(bpm: effectiveBPM, timeSignature: track.timeSignature)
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
            speedSection(sliderWidth: 96)
            clickButton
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
                speedSection(sliderWidth: 96)
                clickButton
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

/// 24pt metronome glyph with a drawn ink slash when the click is off; SF
/// Symbols has no `metronome.slash`.
private struct MetronomeClickGlyph: View {
    let isOn: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        Image(systemName: isOn ? "metronome.fill" : "metronome")
            .frame(width: 24, height: 24)
            .overlay {
                if !isOn {
                    // 45° rotation widens a 3×h capsule's bounds to
                    // (3 + h)/√2; trim the height so the slash fits 24pt.
                    Capsule(style: .circular)
                        .fill(theme.ink)
                        .frame(width: 3, height: 24 * CGFloat(2).squareRoot() - 3)
                        .rotationEffect(.degrees(45))
                }
            }
    }
}
