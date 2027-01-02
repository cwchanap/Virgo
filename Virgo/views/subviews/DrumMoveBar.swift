//
//  DrumMoveBar.swift
//  Virgo
//
//  Settings > Drum notation: which drum is moving, and where to.
//

import SwiftUI

struct DrumMoveBar: View {
    @Environment(\.colorScheme) private var colorScheme

    let move: DrumStaffMove
    /// On the left and right.
    let inset: CGFloat

    private var theme: ToyboxTheme { ToyboxTheme.resolve(colorScheme) }

    var body: some View {
        // By the width of the names themselves, so that they are always whole.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                Image(systemName: "arrow.up.and.down")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(theme.textOnCandy)
                    .frame(width: 40, height: 40)
                    .background(ToyboxCandy.sun.color, in: RoundedRectangle(cornerRadius: 13, style: .circular))
                oneLine
            }
            oneLine
            twoLines
        }
        .lineLimit(1)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, inset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(theme.neutralChip, in: RoundedRectangle(cornerRadius: 18, style: .circular))
    }

    private var oneLine: some View {
        HStack(spacing: 12) {
            ToyboxDrumPicture(drum: move.drum)
            Text(move.drum.displayName)
                .font(ToyboxType.button)
                .foregroundStyle(theme.ink)
            Text(move.position.displayName)
                .font(ToyboxType.rubik(14, weight: .bold))
                .foregroundStyle(theme.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: ToyboxMetrics.chipHeight)
                .background(
                    theme.card, in: RoundedRectangle(cornerRadius: ToyboxMetrics.chipRadius, style: .circular)
                )
        }
        // A stack shares its width between the names, and would cut one off although both fit.
        .fixedSize(horizontal: true, vertical: false)
    }

    /// No higher than the title row, whose place the bar takes.
    var twoLines: some View {
        HStack(spacing: 12) {
            ToyboxDrumPicture(drum: move.drum)
            VStack(alignment: .leading, spacing: 0) {
                Text(move.drum.displayName)
                    .font(ToyboxType.rubik(14, weight: .extraBold))
                Text(move.position.displayName)
                    .font(ToyboxType.rubik(14, weight: .bold))
            }
            .foregroundStyle(theme.ink)
        }
    }
}
