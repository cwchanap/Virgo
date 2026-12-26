// Virgo/design/Toybox/ToyboxMetrics.swift
import CoreGraphics

/// Exact Toybox shape/metric constants from the foundations mockup. Values are
/// spec-pinned; do not tune them per component.
enum ToyboxMetrics {
    // MARK: Outlines

    static let outlineWidth: CGFloat = 3
    static let sliderTrackOutlineWidth: CGFloat = 2.5
    static let previewBadgeOutlineWidth: CGFloat = 2.5
    static let dashedOutlineWidth: CGFloat = 2
    /// The regular badge on the 84pt song-card ring; the large ring's badge is
    /// `previewBadgeLargeDiameter` (VIRGO-39 header).
    static let previewBadgeDiameter: CGFloat = 31
    static let previewBadgeLargeDiameter: CGFloat = 38

    // MARK: Radii

    static let cardRadius: CGFloat = 26
    static let smallCardRadius: CGFloat = 22
    static let pillRadius: CGFloat = 24
    static let segmentedShellRadius: CGFloat = 28
    static let segmentRadius: CGFloat = 22
    static let chipRadius: CGFloat = 11
    static let stickerRadius: CGFloat = 16
    static let statTileRadius: CGFloat = 16
    static let confirmCardRadius: CGFloat = 28
    static let swatchRadius: CGFloat = 18
    /// The shared Toybox sheet's card radius (VIRGO-39).
    static let sheetRadius: CGFloat = 32

    // MARK: Heights / sizes

    static let minTouchTarget: CGFloat = 44
    static let pillHeight: CGFloat = 48
    static let segmentHeight: CGFloat = 44
    static let segmentedInset: CGFloat = 4
    static let segmentedGap: CGFloat = 4
    static let sliderTrackHeight: CGFloat = 18
    static let sliderTrackRadius: CGFloat = 9
    static let knobSide: CGFloat = 30
    static let knobRadius: CGFloat = 15
    static let togglePillHeight: CGFloat = 52
    static let togglePillRadius: CGFloat = 26
    static let chipHeight: CGFloat = 32
    static let statTileHeight: CGFloat = 60
    static let virgoStickerHeight: CGFloat = 52
    static let difficultyPadSize: CGFloat = 38
    static let difficultyPadCompactSize: CGFloat = 30
    static let drumRingOuter: CGFloat = 84
    static let drumRingInner: CGFloat = 53
    /// Large song-sheet header ring (VIRGO-39): opt-in; compact width keeps
    /// the regular 84pt ring.
    static let drumRingLargeOuter: CGFloat = 104
    static let drumRingLargeInner: CGFloat = 66
    static let drumRingCompactOuter: CGFloat = 56
    static let drumRingCompactInner: CGFloat = 35
    static let drumRingRowOuter: CGFloat = 48
    static let drumRingRowInner: CGFloat = 30
    static let confirmCardWidth: CGFloat = 440

    // MARK: Hard shadow offsets (x == y, no blur — `shadow(radius:)` is never used)

    static let cardShadow: CGFloat = 6
    static let smallShadow: CGFloat = 4
    static let sheetShadow: CGFloat = 10
    static let confirmShadow: CGFloat = 8
    static let knobShadow: CGFloat = 2
    static let noShadow: CGFloat = 0

    // MARK: Layout

    static let splitBreakpoint: CGFloat = 800
    static let defaultListWidth: CGFloat = 392
    static let defaultColumnSpacing: CGFloat = 26
    /// Shared sheet layout (VIRGO-39): regular width (floating or filled)
    /// caps the card at 680pt with 26pt padding on all sides (enough for the
    /// whole 10pt shadow); filled at compact width gives 16pt padding on all
    /// sides and spans the sheet.
    static let sheetMaxCardWidth: CGFloat = 680
    static let sheetPadding: CGFloat = 26
    static let sheetCompactPadding: CGFloat = 16

    // MARK: Dock (HPA-1014 shell reference board)

    static let dockCornerRadius: CGFloat = 36
    /// 3pt outline + 5pt inner breathing = 8pt from the card edge to a button.
    static let dockPadding: CGFloat = 8
    static let dockGap: CGFloat = 4
    static let dockButtonHeight: CGFloat = 52
    static let dockButtonRadius: CGFloat = 26
    static let dockIconButtonWidth: CGFloat = 64
    static let dockIconTileSize: CGFloat = 34
    static let dockIconSize: CGFloat = 21
    static let dockIconLabelGap: CGFloat = 10
    static let dockLabelLeadingPadding: CGFloat = 9
    static let dockLabelTrailingPadding: CGFloat = 18
    /// Card bottom edge sits this far above the safe-area edge.
    static let dockBottomOffset: CGFloat = 20
}
