//
//  GameplayHeaderView.swift
//  Virgo
//
//  Created by Chan Wai Chan on 14/7/2025.
//

import SwiftUI

struct GameplayHeaderView: View {
    @Environment(\.colorScheme) private var colorScheme

    let track: DrumTrack
    /// The view model is accepted here (instead of individual score values) so that
    /// only this subview's body observes scoreEngine / animation flags.
    /// GameplayView.body never reads those properties and avoids costly full-tree
    /// re-renders on every hit or miss.
    let viewModel: GameplayViewModel?
    /// Observed so the tempo chip reflects speed changes while playing.
    @ObservedObject var practiceSettings: PracticeSettingsService
    let onDismiss: () -> Void

    init(
        track: DrumTrack,
        viewModel: GameplayViewModel?,
        practiceSettings: PracticeSettingsService,
        onDismiss: @escaping () -> Void
    ) {
        self.track = track
        self.viewModel = viewModel
        self._practiceSettings = ObservedObject(wrappedValue: practiceSettings)
        self.onDismiss = onDismiss
    }

    /// Effective tempo label: `"140 BPM"` at full speed, `"105 BPM at 75%"` otherwise.
    static func tempoText(baseBPM: Int, speed: Double) -> String {
        guard abs(speed - 1.0) >= 0.0001 else { return "\(baseBPM) BPM" }
        let effectiveBPM = Int((Double(baseBPM) * speed).rounded())
        let percent = Int((speed * 100).rounded())
        return "\(effectiveBPM) BPM at \(percent)%"
    }

    /// Combo break stays readable until the next good hit rebuilds the combo.
    static func isComboBroken(combo: Int, missCount: Int) -> Bool {
        combo == 0 && missCount > 0
    }

    var body: some View {
        // Score display reads a snapshot here so score observation stays scoped
        // to this compact HUD instead of the full gameplay view tree.
        let snapshot = viewModel?.liveScoreSnapshot ?? .empty
        ViewThatFits(in: .horizontal) {
            regularHeader(snapshot: snapshot)
                .frame(minWidth: 620)

            compactHeader(snapshot: snapshot)
        }
    }

    // MARK: - Chart metadata

    private var chart: Chart { track.chart }
    private var theme: ToyboxTheme { ToyboxTheme.resolve(colorScheme) }
    private var tint: ToyboxCandy { ToyboxSongTint.candy(for: chart.song?.serverSongId) }
    private var baseBPM: Int { Int(chart.bpm.rounded()) }

    // MARK: - Layouts

    private func regularHeader(snapshot: LiveScoreSnapshot) -> some View {
        HStack(spacing: 12) {
            backButton
            drumRing
            VStack(alignment: .leading, spacing: 4) {
                titleText
                HStack(spacing: 8) {
                    artistText
                    difficultyChip
                    tempoChip
                }
            }
            Spacer(minLength: 8)
            scoreTiles(snapshot)
            comboSticker(snapshot)
        }
        .frame(height: 64)
    }

    private func compactHeader(snapshot: LiveScoreSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                backButton
                drumRing
                titleBlock
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 8) {
                difficultyChip
                tempoChip
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    scoreTiles(snapshot)
                    comboSticker(snapshot)
                }
                VStack(alignment: .leading, spacing: 10) {
                    scoreTiles(snapshot)
                    comboSticker(snapshot)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var backButton: some View {
        ToyboxRoundIconButton(
            systemImage: "chevron.left",
            accessibilityLabel: "Go back",
            diameter: 52,
            action: onDismiss
        )
        .accessibilityIdentifier("gameplayBackButton")
        .accessibilityHint("Returns to the song list")
    }

    private var drumRing: some View {
        ToyboxDrumRing(bpm: baseBPM, tint: tint, size: .compact)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            titleText
            artistText
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(chart.title) by \(chart.artist)")
    }

    private var titleText: some View {
        Text(chart.title)
            .font(ToyboxType.rubik(28, weight: .black))
            .foregroundStyle(theme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }

    private var artistText: some View {
        Text(chart.artist)
            .font(ToyboxType.rubik(14, weight: .medium))
            .foregroundStyle(theme.mutedText)
            .lineLimit(1)
    }

    private var difficultyChip: some View {
        let text = "\(chart.difficulty.rawValue) \(chart.level)"
        return ToyboxChip(text, style: .candy(tint))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
    }

    private var tempoChip: some View {
        let text = Self.tempoText(baseBPM: baseBPM, speed: practiceSettings.speedMultiplier)
        return ToyboxChip(text, style: .card)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
    }

    private func scoreTiles(_ snapshot: LiveScoreSnapshot) -> some View {
        HStack(spacing: 10) {
            ToyboxStatTile(label: "Score", value: snapshot.score.formatted(), minWidth: 124)
            ToyboxStatTile(label: "Accuracy", value: snapshot.hitAccuracyPercentText, minWidth: 92)
            ToyboxStatTile(label: "Timing", value: snapshot.timingQualityPercentText, minWidth: 92)
        }
    }

    private func comboSticker(_ snapshot: LiveScoreSnapshot) -> some View {
        let showMilestone = viewModel?.showMilestoneAnimation ?? false
        return ToyboxSticker.combo(
            count: snapshot.currentCombo,
            isBroken: Self.isComboBroken(combo: snapshot.currentCombo, missCount: snapshot.missCount)
        )
        .scaleEffect(showMilestone ? 1.4 : 1.0)
        .animation(.spring(response: 0.3, dampingFraction: 0.5), value: showMilestone)
        .animation(.default, value: snapshot.currentCombo)
    }
}

#Preview {
    GameplayHeaderView(
        track: DrumTrack.sampleData.first!,
        viewModel: nil,
        practiceSettings: PracticeSettingsService(),
        onDismiss: {}
    )
    .padding(28)
    .toyboxSurface()
}
