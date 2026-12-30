//
//  SongSheetChartRow.swift
//  Virgo
//
//  One chart row of the Toybox song sheet (VIRGO-39): playable, unplayable
//  (dashed, with the pink reason chip) or still being checked (normal row,
//  Play disabled). Draws only the copied `SongSheetChartEntry`
//  values plus the live practice state — the `Chart` reference serves exactly
//  one use here: starting its timing check.
//

import SwiftData
import SwiftUI

@MainActor
struct SongSheetChartRow: View {
    private let entry: SongSheetChartEntry
    /// Timing-check input only — never read to draw.
    private let chart: Chart
    private let onPlay: () -> Void
    private let onScores: () -> Void

    @StateObject private var loader: ChartPracticeStateLoader
    @Environment(\.colorScheme) private var colorScheme

    /// `loader` lets tests inject a gated/never-resolving loader; production
    /// rows seed the loader with the entry's copied initial practice state.
    init(
        entry: SongSheetChartEntry,
        chart: Chart,
        onPlay: @escaping () -> Void,
        onScores: @escaping () -> Void,
        loader: ChartPracticeStateLoader? = nil
    ) {
        self.entry = entry
        self.chart = chart
        self.onPlay = onPlay
        self.onScores = onScores
        self._loader = StateObject(
            wrappedValue: loader ?? ChartPracticeStateLoader(initialState: entry.initialPracticeState)
        )
    }

    private var practiceState: ChartPracticeState {
        loader.state
    }

    /// Resolved and not playable. Unresolved (timing still being checked)
    /// draws the normal row with Play disabled.
    private var isUnavailable: Bool {
        practiceState.isResolved && !practiceState.isPracticeEnabled
    }

    /// Spec table: an unplayable row shows no note count and no trophy control
    /// (even with a best score); a row still being checked keeps the normal
    /// look — note count and the control when it has attempts.
    private var showsNoteCount: Bool { !isUnavailable }

    private var showsScoresControl: Bool {
        !isUnavailable && entry.scoreState.showsScoresControl
    }

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        // Too narrow: the note count moves under the name, the reason moves
        // to its own line and wraps.
        ViewThatFits(in: .horizontal) {
            wideRow
            narrowRow(theme: theme)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
        .toyboxSlab(
            fill: theme.card,
            outlineColor: isUnavailable ? theme.unavailableOutline : theme.outline,
            outlineWidth: ToyboxMetrics.outlineWidth,
            cornerRadius: 20,
            shadowOffset: ToyboxMetrics.noShadow,
            isDashed: isUnavailable
        )
        .accessibilityElement(children: .contain)
        // The trigger is the COPIED fingerprint — a view body must never read
        // `chart.timingFingerprint`.
        .task(id: entry.timingFingerprint) {
            await loader.load(chart: chart)
        }
    }

    // MARK: - Layouts

    private var wideRow: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        return HStack(spacing: 12) {
            levelTile(theme: theme)
            nameText(theme: theme)
                .frame(minWidth: 96, alignment: .leading)
            if showsNoteCount {
                noteCount(theme: theme)
            }
            Spacer(minLength: 0)
            if showsScoresControl {
                scoresControl
            }
            trailingControl(theme: theme)
        }
    }

    @ViewBuilder
    private func narrowRow(theme: ToyboxTheme) -> some View {
        if isUnavailable {
            narrowStackedRow(theme: theme)
        } else {
            // At 390pt the trophy stays on the name/Play line when that line
            // fits; only a genuinely narrower row drops it onto its own line.
            ViewThatFits(in: .horizontal) {
                narrowOneLineRow(theme: theme)
                narrowStackedRow(theme: theme)
            }
        }
    }

    private func narrowOneLineRow(theme: ToyboxTheme) -> some View {
        HStack(spacing: 12) {
            levelTile(theme: theme)
            VStack(alignment: .leading, spacing: 2) {
                nameText(theme: theme)
                if showsNoteCount {
                    noteCount(theme: theme)
                }
            }
            Spacer(minLength: 0)
            if showsScoresControl {
                scoresControl
            }
            playButton
        }
    }

    private func narrowStackedRow(theme: ToyboxTheme) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                levelTile(theme: theme)
                VStack(alignment: .leading, spacing: 2) {
                    nameText(theme: theme)
                    if showsNoteCount {
                        noteCount(theme: theme)
                    }
                }
                Spacer(minLength: 0)
                if !isUnavailable {
                    playButton
                }
            }
            if showsScoresControl {
                scoresControl
            }
            if isUnavailable {
                reasonChip
            }
        }
    }

    @ViewBuilder
    private func trailingControl(theme: ToyboxTheme) -> some View {
        if isUnavailable {
            reasonChip
        } else {
            playButton
        }
    }

    // MARK: - Parts

    private func nameText(theme: ToyboxTheme) -> some View {
        Text(entry.difficulty.rawValue)
            .font(ToyboxType.rubik(20, weight: .extraBold))
            .foregroundStyle(isUnavailable ? theme.mutedText : theme.ink)
            .lineLimit(1)
    }

    private func levelTile(theme: ToyboxTheme) -> some View {
        Text("\(entry.level)")
            .font(ToyboxType.rubik(20, weight: .extraBold))
            .monospacedDigit()
            .foregroundStyle(isUnavailable ? theme.mutedText : theme.textOnCandy)
            .frame(width: 52, height: 52)
            .toyboxSlab(
                fill: isUnavailable ? theme.card : entry.difficulty.toyboxCandy.color,
                outlineColor: isUnavailable ? theme.unavailableOutline : theme.outline,
                outlineWidth: isUnavailable ? ToyboxMetrics.dashedOutlineWidth : ToyboxMetrics.outlineWidth,
                cornerRadius: 16,
                shadowOffset: ToyboxMetrics.noShadow,
                isDashed: isUnavailable
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Level \(entry.level)")
    }

    private func noteCount(theme: ToyboxTheme) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "music.note")
            Text("\(entry.noteCount)")
                .monospacedDigit()
        }
        .font(ToyboxType.rubik(14, weight: .bold))
        .foregroundStyle(theme.mutedText)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.noteCount) notes")
    }

    private var playButton: some View {
        ToyboxRoundIconButton(
            systemImage: "play.fill",
            accessibilityLabel: entry.playAccessibilityLabel,
            diameter: 52,
            prominent: true,
            action: onPlay
        )
        .disabled(!practiceState.isPracticeEnabled)
        .accessibilityIdentifier("chartDifficulty\(entry.difficulty.rawValue)")
    }

    private var scoresControl: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        return Button(action: onScores) {
            HStack(spacing: 6) {
                Image(systemName: "trophy.fill")
                Text(entry.scoreState.chipText ?? "")
            }
            .font(ToyboxType.rubik(14, weight: .bold))
            .foregroundStyle(theme.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(minHeight: ToyboxMetrics.minTouchTarget)
            .toyboxSlab(
                fill: theme.card,
                outlineColor: theme.outline,
                outlineWidth: 2.5,
                cornerRadius: 14,
                shadowOffset: ToyboxMetrics.noShadow
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(entry.scoresAccessibilityLabel)
        .accessibilityIdentifier("chartScores\(entry.difficulty.rawValue)")
        #if os(macOS)
            .help(entry.scoresAccessibilityLabel)
        #endif
    }

    /// The first timing problem's short wording on the alert pink with the
    /// warning icon; VoiceOver reads the long `accessibilityExplanation`.
    private var reasonChip: some View {
        ToyboxChip(practiceState.chipText ?? "", style: .alert)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(practiceState.accessibilityExplanation)
    }
}
