//
//  SongsResponsiveLayout.swift
//  Virgo
//
//  Layout decisions for the Songs tab: a multi-column card grid on wide
//  widths, compact rows when narrow, and how the header arranges itself. They
//  are pure functions of the available width so they can be unit-tested
//  without rendering.
//

import SwiftUI

enum SongsLayoutMode: Equatable {
    case rows
    case grid

    /// Minimum content width that warrants a multi-column card grid. Below this
    /// (e.g. iPad Split View / Slide Over) the compact row list is used.
    static let gridMinWidth: CGFloat = 700

    static func forWidth(_ width: CGFloat) -> SongsLayoutMode {
        width >= gridMinWidth ? .grid : .rows
    }
}

/// How the Songs header arranges its title, source switch and search field.
enum SongsHeaderLayout: Equatable {
    /// Title, switch and search side by side.
    case oneLine
    /// Title above the switch and search.
    case twoLines
    /// Compact title, full-width search, then the switch.
    case stacked

    static let oneLineMinWidth: CGFloat = 1040

    static func forWidth(_ width: CGFloat) -> SongsHeaderLayout {
        if width >= oneLineMinWidth { return .oneLine }
        return SongsLayoutMode.forWidth(width) == .grid ? .twoLines : .stacked
    }
}

enum SongsGrid {
    static let downloadedGap: CGFloat = 22
    /// Downloaded cards: 3 columns at 1280pt inside `sidePadding`.
    static let downloadedColumns: [GridItem] = [
        GridItem(.adaptive(minimum: 290), spacing: downloadedGap)
    ]
    /// Side padding of the header, the downloaded grid and the server list.
    static let sidePadding: CGFloat = 44
}
