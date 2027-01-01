//
//  ScoresAttemptStrip.swift
//  Virgo
//
//  One bar per attempt, oldest first. The height follows the score.
//

import SwiftUI

struct ScoresAttemptStrip: View {
    /// Oldest first.
    let attempts: [ScoresAttempt]
    let accessibilityLabel: String
    /// Beside the bars, or under them where there is less room.
    let hasLegendInside: Bool

    @Environment(\.colorScheme) private var colorScheme

    private static let maxBarHeight: CGFloat = 54
    /// A score of 0 still shows.
    private static let minBarHeight: CGFloat = 8

    private var theme: ToyboxTheme { ToyboxTheme.resolve(colorScheme) }

    var body: some View {
        VStack(alignment: .trailing, spacing: 8) {
            HStack(spacing: 14) {
                bars
                if hasLegendInside { legend }
            }
            .padding(EdgeInsets(top: 8, leading: 14, bottom: 0, trailing: 14))
            .frame(minHeight: 70)
            .background(theme.ground.opacity(0.6))
            .overlay(alignment: .bottom) { theme.outline.frame(height: 2.5) }
            .clipShape(RoundedRectangle(cornerRadius: 18))
            if !hasLegendInside { legend }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private var bars: some View {
        let highest = attempts.map(\.score).max() ?? 0
        return HStack(alignment: .bottom, spacing: attempts.count > 6 ? 6 : 10) {
            ForEach(attempts) { attempt in
                let share = highest > 0 ? CGFloat(attempt.score) / CGFloat(highest) : 0
                mark(
                    attempt.kind,
                    shape: UnevenRoundedRectangle(
                        topLeadingRadius: 9, bottomLeadingRadius: 3, bottomTrailingRadius: 3, topTrailingRadius: 9
                    ),
                    lineWidth: 2.5
                )
                .frame(maxWidth: 38)
                .frame(height: max(Self.minBarHeight, Self.maxBarHeight * share))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .padding(.bottom, 2.5)
    }

    /// Only the kinds on show. Full-speed runs that are not the best need no name.
    @ViewBuilder
    private var legend: some View {
        let entries = [(ScoresAttempt.Kind.best, "Best"), (.practice, "Practice")]
            .filter { entry in attempts.contains { $0.kind == entry.0 } }
        if !entries.isEmpty {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) { legendEntries(entries) }
                VStack(alignment: .leading, spacing: 4) { legendEntries(entries) }
            }
        }
    }

    private func legendEntries(_ entries: [(ScoresAttempt.Kind, String)]) -> some View {
        ForEach(entries, id: \.1) { kind, name in
            HStack(spacing: 6) {
                mark(kind, shape: RoundedRectangle(cornerRadius: 4), lineWidth: 2)
                    .frame(width: 14, height: 14)
                Text(name)
                    .font(ToyboxType.rubik(13, weight: .bold))
                    .foregroundStyle(theme.mutedText)
            }
        }
    }

    /// Dashed here means "not counted for Best", the one exception to dashed = unavailable.
    @ViewBuilder
    private func mark(_ kind: ScoresAttempt.Kind, shape: some InsettableShape, lineWidth: CGFloat) -> some View {
        switch kind {
        case .practice:
            shape.strokeBorder(theme.unavailableOutline, style: StrokeStyle(lineWidth: lineWidth, dash: [5, 4]))
        case .best, .fullSpeed:
            shape.fill(kind == .best ? ToyboxCandy.sun.color : theme.progress)
                .overlay { shape.strokeBorder(theme.outline, lineWidth: lineWidth) }
        }
    }
}
