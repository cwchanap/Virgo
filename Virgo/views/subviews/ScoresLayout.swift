//
//  ScoresLayout.swift
//  Virgo
//
//  Sizes of the Scores screen for the space above the dock.
//

import SwiftUI

struct ScoresLayout: Equatable {
    /// How the detail is arranged, by its own width.
    enum Arrangement {
        /// The sticker sits beside the switch, over the card's edge.
        case wide
        /// The sticker sits in the header.
        case medium
        /// The sticker sits under the switch, and the table has four columns.
        case compact
    }

    /// The list and the detail side by side.
    let isSplit: Bool
    /// A low window, such as the default Mac window.
    let isShort: Bool
    /// At the accessibility text sizes each attempt is a block instead of a table row.
    let hasLargeText: Bool
    private let width: CGFloat

    init(size: CGSize, hasLargeText: Bool = false) {
        width = size.width
        isSplit = size.width >= ToyboxMetrics.splitBreakpoint
        isShort = size.height < 560
        self.hasLargeText = hasLargeText
    }

    // MARK: - Screen

    var side: CGFloat { isSplit ? (width >= 1100 ? 44 : 28) : 16 }
    var top: CGFloat { isSplit ? (isShort ? 12 : 28) : 16 }
    var headerSpacing: CGFloat { isSplit ? (isShort ? 12 : 22) : 16 }
    var hasCompactHeader: Bool { !isSplit || isShort }

    var listWidth: CGFloat { isSplit ? min(392, max(300, width * 0.306)) : width - 2 * side }
    var columnSpacing: CGFloat { width >= 1100 ? 26 : 24 }

    // MARK: - Detail

    var detailWidth: CGFloat {
        width - 2 * side - (isSplit ? listWidth + columnSpacing : 0)
    }

    var arrangement: Arrangement {
        if hasLargeText || detailWidth < 600 { return .compact }
        // Without the list there is no room for the sticker outside the margin.
        return isSplit && detailWidth >= 760 ? .wide : .medium
    }

    var ringSize: ToyboxDrumRingSize { isSplit && !isShort ? .regular : .compact }
    var titleSize: CGFloat { detailWidth < 600 ? 24 : 30 }
    /// Inside the card: around the whole detail, or at narrow width around strip and table.
    var cardPadding: CGFloat { isSplit ? (isShort ? 16 : 22) : 12 }
    var detailSpacing: CGFloat { isSplit && isShort ? 12 : 16 }
    var historyWidth: CGFloat { max(0, detailWidth - 2 * cardPadding) }
}
