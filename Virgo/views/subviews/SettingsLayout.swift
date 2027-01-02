//
//  SettingsLayout.swift
//  Virgo
//
//  Sizes of the Settings screen for the space above the dock.
//

import SwiftUI

struct SettingsLayout: Equatable {
    /// The list and the detail side by side.
    let isSplit: Bool
    /// A low window, such as the default Mac window.
    let isShort: Bool
    let hasLargeText: Bool
    private let width: CGFloat
    private let height: CGFloat

    init(size: CGSize, hasLargeText: Bool = false) {
        width = size.width
        height = size.height
        isSplit = size.width >= ToyboxMetrics.splitBreakpoint
        isShort = size.height < 560
        self.hasLargeText = hasLargeText
    }

    // MARK: - Screen

    var side: CGFloat { isSplit ? (width >= 1100 ? 44 : 28) : 16 }
    var top: CGFloat { isSplit ? (isShort ? 12 : 28) : 16 }
    var bottom: CGFloat { isSplit ? (isShort ? 18 : 30) : 12 }
    var headerSpacing: CGFloat { isSplit ? (isShort ? 12 : 22) : 16 }
    var hasCompactHeader: Bool { !isSplit || isShort }

    var listWidth: CGFloat { isSplit ? min(320, max(240, width / 4)) : width - 2 * side }
    var columnSpacing: CGFloat { width >= 1100 ? 26 : 24 }

    // MARK: - Detail

    var detailWidth: CGFloat { width - 2 * side - (isSplit ? listWidth + columnSpacing : 0) }
    /// Inside the card's outline. At narrow width the detail has no card.
    var cardPadding: CGFloat { isSplit ? (isShort ? 16 : 22) : 0 }
    var detailSpacing: CGFloat { isSplit && isShort ? 12 : 16 }
    var contentWidth: CGFloat {
        detailWidth - (isSplit ? 2 * (cardPadding + ToyboxMetrics.outlineWidth) : 0)
    }
    /// Under the staves, for the bar that names a moving drum. Two staves need a higher window than one.
    var hasRoomUnderStaves: Bool {
        // The headers, paddings and the bar itself.
        let others: CGFloat = 340
        let staves = DrumStaffGeometry.heights(width: contentWidth, textScale: 1).lowerBound
        return isSplit && height >= staves + others
    }
    /// A subtitle in large text needs the room of the content, which scrolls.
    var hasSubtitleInTitleRow: Bool { isSplit && !hasLargeText }
}
