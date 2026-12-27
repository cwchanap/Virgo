//
//  SessionResultsPieces.swift
//  Virgo
//
//  Drawings only the session results screen uses.
//

import SwiftUI

// MARK: - Accuracy ring

struct SessionResultsAccuracyRing: View {
    @Environment(\.colorScheme) private var colorScheme

    /// 0 to 1.
    let share: Double
    let text: String
    let diameter: CGFloat

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let band = diameter * 0.14
        ZStack {
            Circle()
                .fill(theme.neutralChip)
            Circle()
                .inset(by: band / 2)
                .trim(from: 0, to: ToyboxProgressMath.clamped(share))
                .stroke(theme.progress, lineWidth: band)
                .rotationEffect(.degrees(-90))
            Circle()
                // Ink, not outline: the board draws the ring bright in Dark.
                .strokeBorder(theme.ink, lineWidth: max(ToyboxMetrics.outlineWidth, diameter * 0.02))
            Circle()
                .fill(theme.card)
                .strokeBorder(theme.ink, lineWidth: ToyboxMetrics.outlineWidth)
                .padding(band)
            VStack(spacing: 0) {
                Text(text)
                    .font(ToyboxType.rubik(diameter * 0.26, weight: .black))
                    .monospacedDigit()
                    .foregroundStyle(theme.ink)
                    // It fills the hole already, so larger text settings only grow the label.
                    .dynamicTypeSize(...DynamicTypeSize.large)
                Text("Accuracy")
                    .toyboxUppercaseLabel(
                        ToyboxType.rubik(max(8, diameter * 0.052), weight: .extraBold),
                        tracking: ToyboxType.statLabelTracking
                    )
                    .foregroundStyle(theme.mutedText)
                    // The hole is narrower at the label's height.
                    .frame(maxWidth: diameter * 0.52)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .frame(width: diameter * 0.6, height: diameter * 0.5)
        }
        .frame(width: diameter, height: diameter)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Accuracy, \(text)")
    }
}

// MARK: - Hit breakdown

struct SessionResultsHitBreakdown: View {
    @Environment(\.colorScheme) private var colorScheme

    let content: SessionResultsContent

    private static let judgments: [TimingAccuracy] = [.perfect, .great, .good, .miss]

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        ToyboxCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("Hit breakdown")
                        .font(ToyboxType.cardTitle)
                        .foregroundStyle(theme.ink)
                    Text(content.noteTotalText)
                        .font(ToyboxType.caption)
                        .foregroundStyle(theme.mutedText)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                Grid(horizontalSpacing: 14, verticalSpacing: 14) {
                    ForEach(Self.judgments, id: \.self) { row($0, theme: theme) }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func row(_ judgment: TimingAccuracy, theme: ToyboxTheme) -> some View {
        GridRow {
            RoundedRectangle(cornerRadius: 6)
                .fill(judgment.toyboxColor)
                .frame(width: 20, height: 20)
                .accessibilityHidden(true)
            // The name reads the whole row, so VoiceOver stops once per judgment.
            Text(judgment.toyboxLabel)
                .font(ToyboxType.button)
                .foregroundStyle(theme.ink)
                .fixedSize()
                .gridColumnAlignment(.leading)
                .accessibilityLabel(
                    "\(judgment.toyboxLabel), \(content.count(of: judgment).formatted()) of \(content.noteTotalText)"
                )
            ToyboxProgressBar(
                value: content.share(of: judgment),
                label: judgment.toyboxLabel,
                fill: judgment.toyboxColor,
                minimumFill: 12
            )
            .accessibilityHidden(true)
            Text(content.count(of: judgment).formatted())
                .font(ToyboxType.rubik(18, weight: .black))
                .monospacedDigit()
                .foregroundStyle(theme.ink)
                .fixedSize()
                .gridColumnAlignment(.trailing)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Timing

struct SessionResultsTimingCard: View {
    @Environment(\.colorScheme) private var colorScheme

    private static let barHeight: CGFloat = 34

    let content: SessionResultsContent

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        ToyboxCard {
            VStack(spacing: 12) {
                // On narrow windows the number gets smaller, then "on average" gives way.
                ViewThatFits(in: .horizontal) {
                    if content.hasTimedHits {
                        averageRow(theme, isExplained: true)
                        averageRow(theme, size: 24, isExplained: true)
                    }
                    averageRow(theme, isExplained: false)
                }
                splitBar(theme)
                // Without room for both, "hits" gives way before a digit does.
                ViewThatFits(in: .horizontal) {
                    splitRow(theme, early: content.earlyText, late: content.lateText)
                    splitRow(
                        theme,
                        early: content.score.earlyCount.formatted(),
                        late: content.score.lateCount.formatted()
                    )
                    .minimumScaleFactor(0.5)
                }
            }
            .lineLimit(1)
            .foregroundStyle(theme.ink)
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(content.timingSentence)
    }

    private func averageRow(_ theme: ToyboxTheme, size: CGFloat = 30, isExplained: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("Timing")
                .font(ToyboxType.cardTitle)
                .layoutPriority(1)
            Spacer(minLength: 0)
            Text(content.averageTimingText)
                .font(ToyboxType.rubik(size, weight: .black))
                .minimumScaleFactor(0.5)
            if isExplained {
                Text("on average")
                    .font(ToyboxType.caption)
                    .foregroundStyle(theme.mutedText)
            }
        }
    }

    private func splitRow(_ theme: ToyboxTheme, early: String, late: String) -> some View {
        HStack(spacing: 4) {
            Text("Early")
            Text(early).foregroundStyle(theme.mutedText)
            Spacer(minLength: 8)
            Text(late).foregroundStyle(theme.mutedText)
            Text("Late")
        }
        .font(ToyboxType.rubik(14, weight: .extraBold))
    }

    /// Early against late hits; an empty track when no hit was off the beat.
    private func splitBar(_ theme: ToyboxTheme) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                theme.card
                if let earlyShare = content.earlyShare {
                    theme.progress
                    theme.neutralChip
                        .frame(width: proxy.size.width * earlyShare)
                    if earlyShare > 0, earlyShare < 1 {
                        theme.outline
                            .frame(width: ToyboxMetrics.outlineWidth)
                            .offset(x: proxy.size.width * earlyShare)
                    }
                }
            }
        }
        .frame(height: Self.barHeight)
        .clipShape(Capsule(style: .circular))
        .overlay(Capsule(style: .circular).strokeBorder(theme.outline, lineWidth: ToyboxMetrics.outlineWidth))
    }
}
