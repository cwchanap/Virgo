//
//  MetronomeView.swift
//  Virgo
//
//  Created by Chan Wai Chan on 13/7/2025.
//

import SwiftUI

struct MetronomeView: View {
    @EnvironmentObject private var metronome: MetronomeEngine

    var body: some View {
        MetronomeScreen(metronome: metronome)
    }
}

struct MetronomeScreen: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var metronome: MetronomeEngine
    @StateObject private var controls: MetronomeControls

    /// - Parameter controls: Tests pass their own to start from another tempo or time signature.
    init(metronome: MetronomeEngine, controls: MetronomeControls? = nil) {
        self.metronome = metronome
        _controls = StateObject(wrappedValue: controls ?? MetronomeControls(metronome: metronome))
    }

    private var theme: ToyboxTheme { ToyboxTheme.resolve(colorScheme) }

    var body: some View {
        GeometryReader { area in
            let layout = MetronomeLayout(size: area.size)
            ScrollView {
                VStack(spacing: layout.headerSpacing) {
                    ToyboxScreenHeader(title: "Metronome", isNarrow: layout.hasCompactHeader)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    card(layout)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(layout.margins)
                .frame(maxWidth: .infinity, minHeight: area.size.height)
                .background {
                    if layout.hasConfetti { ToyboxConfetti() }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        // Larger text would make the top row wider than the card.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .toyboxSurface()
        .onDisappear { controls.dropWaitingTempoChange() }
    }

    // MARK: - Card

    private func card(_ layout: MetronomeLayout) -> some View {
        ToyboxCard(padding: 0) {
            rows(layout)
                .padding(layout.cardPadding)
                .frame(maxHeight: layout.cardMaxHeight)
                .frame(width: layout.cardWidth)
        }
    }

    @ViewBuilder
    private func rows(_ layout: MetronomeLayout) -> some View {
        switch layout.arrangement {
        case .regular:
            VStack(spacing: 0) {
                settingsRow
                Spacer(minLength: 8)
                tempoRow(layout)
                Spacer(minLength: 8)
                tempoSlider(layout)
                Spacer(minLength: 8)
                beatRow(layout)
                Spacer(minLength: 8)
                playButton(layout)
            }
        case .short:
            VStack(spacing: 0) {
                settingsRow
                Spacer(minLength: 4)
                tempoRow(layout)
                Spacer(minLength: 4)
                tempoSlider(layout)
                Spacer(minLength: 4)
                HStack(spacing: 36) {
                    playButton(layout)
                    beatRow(layout)
                }
            }
        case .narrow:
            VStack(spacing: 14) {
                timeSignaturePicker
                HStack(spacing: 12) { volumeControls() }
                tempoNumber(layout)
                HStack(spacing: 10) {
                    stepButtons([-10, -1, 1, 10], layout)
                }
                tempoSlider(layout)
                beatRow(layout)
                playButton(layout)
            }
        }
    }

    // MARK: - Time signature and volume

    private var settingsRow: some View {
        HStack(spacing: 12) {
            // The frame, not a spacer: beside a spacer the picker is offered half the row and wraps.
            timeSignaturePicker
                .frame(maxWidth: .infinity, alignment: .leading)
            volumeControls(sliderWidth: 170)
        }
    }

    private var timeSignaturePicker: some View {
        ToyboxSegmentedControl(
            selection: Binding(get: { controls.timeSignature }, set: { controls.setTimeSignature($0) }),
            options: MetronomeControls.timeSignatures.map {
                ToyboxSegmentOption(value: $0, label: $0.displayName)
            },
            accessibilityLabel: "Time signature"
        )
    }

    @ViewBuilder
    private func volumeControls(sliderWidth: CGFloat? = nil) -> some View {
        Image(systemName: "speaker.wave.2")
            .font(.system(size: 20, weight: .bold))
            .foregroundStyle(theme.ink)
            .accessibilityHidden(true)
        ToyboxSlider(
            value: Binding(get: { Double(metronome.volume) }, set: { controls.setVolume($0) }),
            range: 0...1,
            label: "Volume",
            valueText: { "\(Int(($0 * 100).rounded())) percent" }
        )
        .frame(width: sliderWidth)
        ToyboxOutlineButton("Test") { controls.playTestClick() }
            .fixedSize()
            .accessibilityLabel("Play one test click")
            .accessibilityIdentifier("metronomeTestButton")
    }

    // MARK: - Tempo

    private func tempoRow(_ layout: MetronomeLayout) -> some View {
        HStack(spacing: 16) {
            stepButtons([-10, -1], layout)
            tempoNumber(layout)
                .frame(width: layout.numberWidth)
            stepButtons([1, 10], layout)
        }
    }

    private func stepButtons(_ steps: [Int], _ layout: MetronomeLayout) -> some View {
        ForEach(steps, id: \.self) { step in
            Button((step < 0 ? "−" : "+") + String(abs(step))) {
                controls.setTempo(controls.tempo + step)
            }
            .buttonStyle(
                MetronomeStepButtonStyle(
                    size: layout.stepButtonSize,
                    fontSize: layout.arrangement == .narrow ? 20 : 24
                )
            )
            .accessibilityLabel("\(step < 0 ? "Slower" : "Faster") by \(abs(step)) BPM")
            .accessibilityIdentifier("metronomeStep\(step)")
        }
    }

    private func tempoNumber(_ layout: MetronomeLayout) -> some View {
        VStack(spacing: 2) {
            Text(String(controls.tempo))
                // Keeps its size: it is already large.
                .font(
                    RubikFont.font(weight: ToyboxFontWeight.black.rawValue, size: layout.numberSize)
                        .monospacedDigit()
                )
                .tracking(-0.03 * layout.numberSize)
                .foregroundStyle(theme.ink)
                .fixedSize()
                .frame(height: layout.numberSize)
                .accessibilityLabel("\(controls.tempo) BPM")
                .accessibilityIdentifier("metronomeTempo")
            Text("BPM")
                .font(ToyboxType.rubik(15, weight: .extraBold))
                .tracking(1.05)
                .foregroundStyle(theme.mutedText)
                .accessibilityHidden(true)
        }
    }

    private func tempoSlider(_ layout: MetronomeLayout) -> some View {
        let range = MetronomeControls.tempoRange
        return HStack(spacing: 14) {
            rangeEnd(range.lowerBound)
            ToyboxSlider(
                value: Binding(
                    get: { Double(controls.tempo) },
                    set: { controls.setTempo(Int($0.rounded())) }
                ),
                range: Double(range.lowerBound)...Double(range.upperBound),
                step: 1,
                label: "Tempo",
                valueText: { "\(Int($0)) BPM" }
            )
            .frame(width: layout.tempoSliderWidth)
            rangeEnd(range.upperBound)
        }
    }

    private func rangeEnd(_ tempo: Int) -> some View {
        Text(String(tempo))
            .font(ToyboxType.bodyStrong)
            .foregroundStyle(theme.mutedText)
            .fixedSize()
            .accessibilityHidden(true)
    }

    // MARK: - Beats and Play

    private func beatRow(_ layout: MetronomeLayout) -> some View {
        let beats = controls.timeSignature.beatsPerMeasure
        return MetronomeBeatRow(beats: beats, litBeat: controls.litBeat, sizes: layout.beatPads(beats: beats))
    }

    private func playButton(_ layout: MetronomeLayout) -> some View {
        let isPlaying = metronome.isEnabled
        return ToyboxRoundIconButton(
            accessibilityLabel: isPlaying ? "Stop" : "Play",
            diameter: layout.playButtonSize,
            prominent: true,
            shadowOffset: ToyboxMetrics.cardShadow,
            action: controls.togglePlayback
        ) {
            Image(systemName: isPlaying ? "stop.fill" : "play.fill")
                .font(.system(size: layout.playButtonSize * 0.32, weight: .bold))
        }
        .accessibilityIdentifier("metronomePlayButton")
    }
}

#Preview {
    MetronomeView()
        .environmentObject(MetronomeEngine())
}
