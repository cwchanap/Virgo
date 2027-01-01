//
//  ScoresDetailView.swift
//  Virgo
//
//  One song's chart in Scores: header, difficulty switch, best score and attempts.
//  Draws copied values only.
//

import SwiftData
import SwiftUI

struct ScoresDetailView: View {
    let detail: ScoresDetail
    let practiceState: ChartPracticeState
    let layout: ScoresLayout
    /// Passed on to the ring, which alone observes it.
    let audioPlaybackService: AudioPlaybackService
    let onSelectChart: (PersistentIdentifier) -> Void
    let onPlay: () -> Void
    let onPreview: () -> Void
    let onBack: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var theme: ToyboxTheme { ToyboxTheme.resolve(colorScheme) }
    private var chart: ScoresChart { detail.chart }

    private var isUnavailable: Bool { practiceState.isResolved && !practiceState.isPracticeEnabled }
    /// Without attempts the card below offers Play.
    private var hasHeaderPlay: Bool { !isUnavailable && !detail.attempts.isEmpty }
    private var playLabel: String { "Play \(detail.song.title), \(chart.difficulty.rawValue), level \(chart.level)" }

    var body: some View {
        if layout.isSplit {
            VStack(alignment: .leading, spacing: layout.detailSpacing) {
                top
                history
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(layout.cardPadding)
            // Behind the content, because the sticker lies over the card's outline.
            .background { Color.clear.toyboxSlab() }
        } else {
            VStack(alignment: .leading, spacing: layout.detailSpacing) {
                top
                if detail.attempts.isEmpty {
                    history
                } else {
                    ToyboxCard(cornerRadius: ToyboxMetrics.smallCardRadius, padding: layout.cardPadding) {
                        history
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var top: some View {
        header
        if isUnavailable {
            ToyboxChip(practiceState.chipText ?? "", style: .alert)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(practiceState.accessibilityExplanation)
        }
        switchAndBest
    }

    // MARK: - Header

    @ViewBuilder
    private var header: some View {
        if layout.hasLargeText {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    backButton
                    ring
                    Spacer(minLength: 0)
                    playButton
                }
                titles
            }
        } else {
            HStack(spacing: layout.ringSize == .regular ? 16 : 12) {
                backButton
                ring
                titles
                Spacer(minLength: 0)
                if layout.arrangement == .medium, let best = chart.bestText {
                    ToyboxSticker.bestScore(value: best, compact: true)
                        .fixedSize()
                        .padding(.trailing, 4)
                }
                playButton
            }
        }
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(detail.song.title)
                .font(ToyboxType.rubik(layout.titleSize, weight: .black))
                .tracking(-0.02 * layout.titleSize)
                .foregroundStyle(theme.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("scoresDetailTitle")
            Text(detail.song.artist)
                .font(ToyboxType.rubik(layout.isSplit ? 15 : 13, weight: .medium))
                .foregroundStyle(theme.mutedText)
                .lineLimit(layout.hasLargeText ? 2 : 1)
        }
        .layoutPriority(1)
    }

    private var ring: some View {
        ScoresPreviewRing(
            song: detail.song,
            size: layout.ringSize,
            audioPlaybackService: audioPlaybackService,
            onTap: onPreview
        )
    }

    @ViewBuilder
    private var backButton: some View {
        if !layout.isSplit {
            ToyboxRoundIconButton(
                systemImage: "chevron.left",
                accessibilityLabel: "Back to all songs",
                action: onBack
            )
            .accessibilityIdentifier("scoresBackButton")
        }
    }

    @ViewBuilder
    private var playButton: some View {
        if hasHeaderPlay {
            ToyboxRoundIconButton(
                systemImage: "play.fill",
                accessibilityLabel: playLabel,
                diameter: 52,
                prominent: true,
                shadowOffset: ToyboxMetrics.smallShadow,
                action: onPlay
            )
            .disabled(!practiceState.isPracticeEnabled)
            .accessibilityIdentifier("scoresPlayButton")
        }
    }

    // MARK: - Difficulty and best score

    @ViewBuilder
    private var switchAndBest: some View {
        let best = layout.arrangement == .medium ? nil : chart.bestText
        if let best, layout.arrangement == .wide {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 0) {
                    difficultySwitch
                    Spacer(minLength: 16)
                    // 28pt over the card's edge.
                    ToyboxSticker.bestScore(value: best)
                        .fixedSize()
                        .padding(.trailing, -layout.cardPadding - 28)
                }
                switchOverBest(best)
            }
        } else {
            switchOverBest(best)
        }
    }

    private func switchOverBest(_ best: String?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            difficultySwitch
            if let best {
                ToyboxSticker.bestScore(value: best)
            }
        }
    }

    private var difficultySwitch: some View {
        ViewThatFits(in: .horizontal) {
            segments(withLevels: true)
            if layout.arrangement == .compact, Set(detail.charts.map(\.difficulty)).count == detail.charts.count {
                segments(withLevels: false)
            }
            segments(withLevels: true)
        }
    }

    private func segments(withLevels: Bool) -> some View {
        ToyboxSegmentedControl(
            selection: Binding(get: { chart.id }, set: onSelectChart),
            options: detail.charts.map { chart in
                ToyboxSegmentOption(
                    value: chart.id,
                    label: withLevels ? "\(chart.difficulty.rawValue) \(chart.level)" : chart.difficulty.rawValue,
                    dot: chart.difficulty.toyboxCandy.color,
                    accessibilityLabel: "\(chart.difficulty.rawValue), level \(chart.level)",
                    accessibilityIdentifier: "scoresDifficulty\(chart.difficulty.rawValue)\(chart.level)"
                )
            },
            accessibilityLabel: "Difficulty",
            // Names alone are for little room: in iPad portrait the four levels just fit one row.
            segmentPadding: withLevels ? 18 : 14
        )
    }

    // MARK: - Attempts

    @ViewBuilder
    private var history: some View {
        if detail.attempts.isEmpty {
            ToyboxEmptyStateCard(
                title: "No attempts yet",
                message: isUnavailable ? "This chart can't be played." : "Play this chart to record a score.",
                systemImage: "list.bullet",
                actionLabel: isUnavailable ? nil : "Play",
                actionAccessibilityLabel: playLabel,
                actionSystemImage: "play.fill",
                actionAccessibilityIdentifier: "scoresPlayButton",
                onAction: onPlay
            )
            .disabled(!practiceState.isPracticeEnabled)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                ScoresAttemptStrip(
                    attempts: detail.attempts.reversed(),
                    accessibilityLabel: detail.stripLabel,
                    hasLegendInside: layout.arrangement == .wide
                )
                ScoresAttemptTable(attempts: detail.attempts, layout: layout)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "info.circle")
                        .accessibilityHidden(true)
                    Text("Best counts full-speed runs only.")
                }
                .font(ToyboxType.rubik(14, weight: .medium))
                .foregroundStyle(theme.mutedText)
            }
        }
    }
}

/// The only part of Scores that follows the player, so a playing clip redraws nothing else.
private struct ScoresPreviewRing: View {
    let song: ScoresSongRow
    let size: ToyboxDrumRingSize
    @ObservedObject var audioPlaybackService: AudioPlaybackService
    let onTap: () -> Void

    private var state: ToyboxPreviewState {
        guard song.hasPreview else { return .disabled }
        return audioPlaybackService.isPlaying && audioPlaybackService.currentlyPlaying == song.id ? .playing : .idle
    }

    /// The same wording as in Songs.
    private var label: String {
        switch state {
        case .idle: "Preview \(song.title)"
        case .playing: "Pause preview of \(song.title)"
        case .disabled: "No preview for \(song.title)"
        }
    }

    var body: some View {
        ToyboxDrumRing(
            bpmText: song.bpmText,
            tint: song.tint,
            size: size,
            preview: ToyboxPreviewAction(state: state, accessibilityLabel: label, action: onTap)
        )
    }
}
