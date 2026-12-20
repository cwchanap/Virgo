import CoreGraphics
import DrumNotation

/// Per-row scroll-anchor geometry derived once from an installed
/// engraving and carried on `GameplayNotationInstall.rowAnchorTops`, so
/// the playback-observed sheet reads scalar/array anchor geometry instead
/// of rescanning every engraved primitive on each view invalidation.
enum GameplayRowAnchorGeometry {
    /// One `scrollTo("row_i", anchor: .top)` target per engraved row, in
    /// sheet coordinates: the row's nominal band top pulled up to that
    /// row's own topmost ink. A single shared `firstRowTop` cannot express
    /// this — a later row's above-band ink resolves to a negative shared
    /// offset, and a `max(0, …)` clamp discards it, landing that row's
    /// anchor on its band top and clipping the overhang.
    ///
    /// Every primitive contributes its exact package-painted `minY` — no
    /// app-side glyph-size guesses. Each row keeps its own top even when
    /// tops decrease: a later row's ink can reach above an earlier row's
    /// anchor, and clamping to the previous top would put that row's
    /// anchor below its own ink. The anchor column therefore uses
    /// independently positioned targets, not stacked extents — a `VStack`
    /// cannot encode a decreasing top with a non-negative extent. Rows
    /// always carry furniture bounds, so every engraved row resolves a
    /// top. The top also reserves `GameplayJudgmentPopGeometry.rowAnchorHeadroom`
    /// above the row's ink so the above-ink judgment pill stays fully visible
    /// when `scrollTo("row_i", anchor: .top)` pins the row to the viewport top.
    static func anchorTops(for engraving: EngravedNotation) -> [CGFloat] {
        var inkTopByRow: [Int: CGFloat] = [:]
        for (row, minY) in inkTopCandidates(engraving) {
            inkTopByRow[row] = min(inkTopByRow[row] ?? .infinity, minY)
        }
        let popHeadroom = GameplayJudgmentPopGeometry.rowAnchorHeadroom
        return engraving.rows.map { row in
            let bandTop = max(0, row.staffCenterY - engraving.style.rowHeight / 2)
            let inkTop = inkTopByRow[row.index] ?? bandTop
            // Whole-point anchors avoid a fractional anchor sitting exactly on
            // the scroll canvas's max offset (NSScrollView/raster hosts round
            // the content height); flooring only ever pulls the anchor higher,
            // keeping it at-or-above the row's ink and pill top.
            return max(0, min(bandTop, inkTop - popHeadroom).rounded(.down))
        }
    }

    /// Extra headroom beyond the default anchor reserve required by a taller
    /// (Dynamic Type scaled) judgment pill. The stored anchors already include
    /// `GameplayJudgmentPopGeometry.rowAnchorHeadroom` for the default pill.
    static func extraHeadroom(forPillHeight pillHeight: CGFloat) -> CGFloat {
        max(0, pillHeight - GameplayJudgmentPopGeometry.height)
    }

    /// Pulls stored row anchors up by the extra scaled pill headroom, keeping
    /// every anchor clamped to `[0, base anchor]` (and therefore still <= band
    /// top and <= that row's topmost ink). Default-size pills return the base
    /// anchors unchanged.
    static func adjustedAnchorTops(
        _ rowAnchorTops: [CGFloat],
        pillHeight: CGFloat
    ) -> [CGFloat] {
        let extra = extraHeadroom(forPillHeight: pillHeight)
        guard extra > 0 else { return rowAnchorTops }
        return rowAnchorTops.map { max(0, ($0 - extra).rounded(.down)) }
    }

    /// Per-row topmost Y over the contributing primitive families: rows
    /// and the `rowIndex`-keyed families directly; stems, beams, flags,
    /// and articulations join through the note heads' row assignment.
    /// Measure bars are excluded — they stay within their row's staff
    /// band, which the band-top clamp already honors.
    private static func inkTopCandidates(
        _ engraving: EngravedNotation
    ) -> [(row: Int, minY: CGFloat)] {
        var tops: [(Int, CGFloat)] = []
        tops += engraving.rows.map { ($0.index, $0.paintedBounds.minY) }
        tops += engraving.noteHeads.map { ($0.rowIndex, $0.paintedBounds.minY) }
        tops += engraving.rests.map { ($0.rowIndex, $0.paintedBounds.minY) }
        tops += engraving.ledgerLines.map { ($0.rowIndex, $0.paintedBounds.minY) }
        tops += engraving.rhythmDots.map { ($0.rowIndex, $0.paintedBounds.minY) }
        tops += engraving.controls.map { ($0.rowIndex, $0.paintedBounds.minY) }
        tops += engraving.tuplets.map { ($0.rowIndex, $0.paintedBounds.minY) }
        let noteRow = Dictionary(
            engraving.noteHeads.map { ($0.noteID, $0.rowIndex) },
            uniquingKeysWith: { existing, _ in existing }
        )
        tops += engraving.stems.compactMap { stem in
            stem.noteIDs.lazy.compactMap { noteRow[$0] }.first
                .map { ($0, stem.paintedBounds.minY) }
        }
        tops += engraving.beams.compactMap { beam in
            beam.noteIDs.lazy.compactMap { noteRow[$0] }.first
                .map { ($0, beam.paintedBounds.minY) }
        }
        tops += engraving.flags.compactMap { flag in
            noteRow[flag.noteID].map { ($0, flag.paintedBounds.minY) }
        }
        tops += engraving.articulations.compactMap { articulation in
            noteRow[articulation.noteID].map { ($0, articulation.paintedBounds.minY) }
        }
        return tops
    }
}
