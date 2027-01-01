//
//  ScoresAttemptTable.swift
//  Virgo
//
//  The attempts as rows, newest first: five columns, four with the date under the
//  score, or one block per attempt at the accessibility text sizes.
//

import SwiftUI

struct ScoresAttemptTable: View {
    /// Newest first.
    let attempts: [ScoresAttempt]
    let layout: ScoresLayout

    @Environment(\.colorScheme) private var colorScheme

    private var theme: ToyboxTheme { ToyboxTheme.resolve(colorScheme) }
    private var hasDateColumn: Bool { layout.arrangement != .compact }

    /// Each column's share of the width, in the order score, combo, accuracy, speed, played.
    private var shares: [CGFloat] {
        hasDateColumn ? [0.30, 0.15, 0.16, 0.16, 0.23] : [0.40, 0.19, 0.17, 0.24]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !layout.hasLargeText { header }
            ForEach(attempts) { attempt in
                Group {
                    if layout.hasLargeText { block(attempt) } else { row(attempt) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .top) { theme.neutralChip.frame(height: 2.5) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(attempt.accessibilityLabel)
            }
        }
    }

    // MARK: - Table

    /// Every row reads its own values by name, so VoiceOver skips this.
    private var header: some View {
        let titles = ["Score", "Combo", hasDateColumn ? "Accuracy" : "Acc.", "Speed", "Played"]
        return HStack(spacing: 0) {
            ForEach(shares.indices, id: \.self) { column in
                cell(column) {
                    Text(titles[column])
                        .toyboxUppercaseLabel(ToyboxType.rubik(11, weight: .extraBold), tracking: 0.77)
                        .foregroundStyle(theme.mutedText)
                }
            }
        }
        .frame(minHeight: 32)
        .accessibilityHidden(true)
    }

    private func row(_ attempt: ScoresAttempt) -> some View {
        HStack(spacing: 0) {
            cell(0) {
                VStack(alignment: .leading, spacing: 1) {
                    score(attempt)
                    if !hasDateColumn { played(attempt, size: 13) }
                }
            }
            cell(1) { value(attempt.comboText) }
            cell(2) { value(attempt.accuracyText) }
            cell(3) { value(attempt.speedText, isMuted: attempt.kind == .practice) }
            if hasDateColumn {
                cell(4) { played(attempt, size: 15) }
            }
        }
        .frame(minHeight: hasDateColumn ? 46 : 54)
    }

    private func cell(_ column: Int, @ViewBuilder content: () -> some View) -> some View {
        content()
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .padding(.horizontal, hasDateColumn ? 12 : 4)
            .frame(width: layout.historyWidth * shares[column], alignment: .leading)
    }

    // MARK: - Block

    private func block(_ attempt: ScoresAttempt) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            score(attempt)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
            played(attempt, size: 13)
            named("Combo", attempt.comboText)
            named("Accuracy", attempt.accuracyText)
            named("Speed", attempt.speedText, isMuted: attempt.kind == .practice)
        }
        .padding(.vertical, 12)
    }

    private func named(_ name: String, _ text: String, isMuted: Bool = false) -> some View {
        let parts = Group {
            Text(name)
                .font(ToyboxType.rubik(13, weight: .medium))
                .foregroundStyle(theme.mutedText)
            value(text, isMuted: isMuted)
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { parts }
            VStack(alignment: .leading, spacing: 0) { parts }
        }
    }

    // MARK: - Values

    private func score(_ attempt: ScoresAttempt) -> some View {
        HStack(spacing: 8) {
            Text(attempt.scoreText)
                .font(ToyboxType.rubik(18, weight: .black).monospacedDigit())
                .foregroundStyle(theme.ink)
            if attempt.kind == .best {
                Image(systemName: "trophy.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(theme.textOnCandy)
                    .frame(width: 24, height: 24)
                    .background(ToyboxCandy.sun.color, in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private func value(_ text: String, isMuted: Bool = false) -> some View {
        Text(text)
            .font(ToyboxType.rubik(15, weight: .bold).monospacedDigit())
            .foregroundStyle(isMuted ? theme.mutedText : theme.ink)
    }

    private func played(_ attempt: ScoresAttempt, size: CGFloat) -> some View {
        Text(attempt.playedText)
            .font(ToyboxType.rubik(size, weight: .medium))
            .foregroundStyle(theme.mutedText)
    }
}
