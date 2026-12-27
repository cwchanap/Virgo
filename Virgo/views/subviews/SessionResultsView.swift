//
//  SessionResultsView.swift
//  Virgo
//
//  Session results, shown in place of gameplay when a run ends.
//

import SwiftUI

struct SessionResultsView: View {
    @Environment(\.colorScheme) private var colorScheme
    @AccessibilityFocusState private var isTitleFocused: Bool

    let content: SessionResultsContent
    let onPlayAgain: () -> Void
    let onDone: () -> Void

    /// One breakpoint for the cards; `compact` is the one-column layout at phone-like widths.
    private enum Arrangement {
        case twoColumns
        case oneColumn
        case compact

        init(width: CGFloat) {
            self = width >= 1000 ? .twoColumns : (width >= 700 ? .oneColumn : .compact)
        }

        var margin: CGFloat {
            switch self {
            case .twoColumns: return 44
            case .oneColumn: return 28
            case .compact: return 16
            }
        }

        var spacing: CGFloat { self == .compact ? 16 : 22 }
        var ringDiameter: CGFloat {
            switch self {
            case .twoColumns: return 230
            case .oneColumn: return 172
            case .compact: return 104
            }
        }
        /// Text grows with the system setting up to this size; beyond it, rows get wider than the window.
        var largestText: DynamicTypeSize { self == .compact ? .xxxLarge : .accessibility2 }
    }

    private static let maxContentSize = CGSize(width: 1360, height: 700)
    private static let scoreCardWidth: CGFloat = 400

    private var theme: ToyboxTheme { ToyboxTheme.resolve(colorScheme) }

    var body: some View {
        GeometryReader { window in
            let arrangement = Arrangement(width: window.size.width)
            VStack(spacing: 0) {
                GeometryReader { area in
                    ScrollView {
                        scrollContent(arrangement, areaHeight: area.size.height)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
                buttons(arrangement, width: window.size.width)
            }
            .dynamicTypeSize(...arrangement.largestText)
        }
        .toyboxSurface()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sessionResults")
        .task { isTitleFocused = true }
    }

    /// Fills the area when there is room and scrolls when there is not.
    private func scrollContent(_ arrangement: Arrangement, areaHeight: CGFloat) -> some View {
        let fillHeight = max(0, areaHeight - 2 * arrangement.spacing)
        return VStack(spacing: arrangement.spacing) {
            header(arrangement)
            if !content.isSaved {
                ToyboxAlertBar(
                    title: "Score not saved",
                    message: "Something went wrong while saving. This result won't appear in Scores."
                )
            }
            switch arrangement {
            case .twoColumns:
                HStack(spacing: arrangement.spacing) {
                    scoreCard(arrangement)
                        .frame(width: Self.scoreCardWidth)
                    VStack(spacing: arrangement.spacing) { detailCards }
                }
            case .oneColumn, .compact:
                scoreCard(arrangement)
                detailCards
            }
        }
        .frame(
            maxWidth: Self.maxContentSize.width,
            minHeight: arrangement == .twoColumns ? min(fillHeight, Self.maxContentSize.height) : fillHeight
        )
        .padding(.horizontal, arrangement.margin)
        .padding(.vertical, arrangement.spacing)
        .frame(maxWidth: .infinity, minHeight: areaHeight)
    }

    // MARK: - Header

    /// The widest header that fits: first the chips, then the sticker drop to a lower line.
    private func header(_ arrangement: Arrangement) -> some View {
        ViewThatFits(in: .horizontal) {
            if arrangement == .twoColumns { headerRow(chipsBesideSong: true) }
            if arrangement != .compact { headerRow(chipsBesideSong: false) }
            stackedHeader
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func headerRow(chipsBesideSong: Bool) -> some View {
        HStack(spacing: 16) {
            bpmRing
            VStack(alignment: .leading, spacing: 4) {
                title
                if chipsBesideSong {
                    HStack(spacing: 8) {
                        songText
                        chips.fixedSize()
                    }
                } else {
                    songText
                    chips.fixedSize()
                }
            }
            Spacer(minLength: 8)
            sticker.fixedSize()
        }
    }

    private var stackedHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 16) {
                bpmRing
                VStack(alignment: .leading, spacing: 4) {
                    title
                    songText
                }
            }
            chips
            sticker
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
    }

    private var bpmRing: some View {
        ToyboxDrumRing(
            bpmText: content.bpmText,
            tint: ToyboxSongTint.candy(for: content.serverSongId),
            size: .compact
        )
    }

    private var title: some View {
        Text("Results")
            .font(ToyboxType.rubik(30, weight: .black))
            .foregroundStyle(theme.ink)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($isTitleFocused)
    }

    private var songText: some View {
        Text(content.songText)
            .font(ToyboxType.body)
            .foregroundStyle(theme.mutedText)
            .lineLimit(1)
            // A long name is cut; it must not decide which header fits.
            .frame(idealWidth: 250, alignment: .leading)
    }

    private var chips: some View {
        HStack(spacing: 8) {
            ToyboxChip(content.levelText, style: .candy(content.difficulty.toyboxCandy))
            ToyboxChip(content.speedText, style: .card)
        }
    }

    @ViewBuilder
    private var sticker: some View {
        if content.isNewBest {
            ToyboxSticker.celebration("New high score!")
                .textCase(.uppercase)
        }
    }

    // MARK: - Cards

    private func scoreCard(_ arrangement: Arrangement) -> some View {
        ToyboxCard {
            Group {
                switch arrangement {
                case .twoColumns:
                    VStack(spacing: 26) {
                        ring(arrangement)
                        scoreBlock(alignment: .center)
                    }
                case .oneColumn:
                    HStack(spacing: 48) {
                        ring(arrangement)
                        scoreBlock(alignment: .leading)
                    }
                case .compact:
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 20) {
                            ring(arrangement)
                            scoreBlock(alignment: .leading, fontSize: 38, showsPracticeChip: false)
                        }
                        practiceChip
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func ring(_ arrangement: Arrangement) -> some View {
        SessionResultsAccuracyRing(
            share: content.score.hitAccuracy / 100,
            text: content.score.hitAccuracyPercentText,
            diameter: arrangement.ringDiameter
        )
    }

    private func scoreBlock(
        alignment: HorizontalAlignment,
        fontSize: CGFloat = 68,
        showsPracticeChip: Bool = true
    ) -> some View {
        VStack(alignment: alignment, spacing: 4) {
            Text("Score")
                .toyboxUppercaseLabel(ToyboxType.label, tracking: ToyboxType.labelTracking)
                .foregroundStyle(theme.mutedText)
                .accessibilityHidden(true)
            Text(content.score.score.formatted())
                .font(ToyboxType.rubik(fontSize, weight: .black))
                .monospacedDigit()
                .foregroundStyle(theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.3)
                .accessibilityLabel("Score, \(content.score.score.formatted())")
            if let bestLine = content.bestLine {
                Text(bestLine)
                    .font(ToyboxType.body)
                    .foregroundStyle(theme.mutedText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            if showsPracticeChip { practiceChip }
        }
    }

    @ViewBuilder
    private var practiceChip: some View {
        if let practiceText = content.practiceText {
            ToyboxChip(practiceText, systemImage: "trophy")
        }
    }

    @ViewBuilder
    private var detailCards: some View {
        SessionResultsHitBreakdown(content: content)
        SessionResultsTimingCard(content: content)
        HStack(spacing: 16) {
            ToyboxStatTile(label: "Max combo", value: content.maxComboText, surface: .neutral, size: .large)
            ToyboxStatTile(
                label: "Timing",
                value: content.score.timingQualityPercentText,
                surface: .neutral,
                size: .large
            )
        }
    }

    // MARK: - Buttons

    private func buttons(_ arrangement: Arrangement, width: CGFloat) -> some View {
        let gap: CGFloat = arrangement == .compact ? 12 : 16
        // The compact pair shares the full width, 2 to 3.
        let compactWidth = max(0, width - 2 * arrangement.margin - gap)
        return HStack(spacing: gap) {
            ToyboxOutlineButton(
                "Done",
                minHeight: 64,
                minWidth: arrangement == .compact ? compactWidth * 0.4 : 180,
                action: onDone
            )
            ToyboxInkPillButton(
                "Play again",
                systemImage: "backward.end.fill",
                minWidth: arrangement == .compact ? compactWidth * 0.6 : 260,
                minHeight: 64,
                shadowOffset: ToyboxMetrics.cardShadow,
                action: onPlayAgain
            )
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, arrangement.margin)
        .padding(.bottom, arrangement == .compact ? 16 : 28)
    }
}
