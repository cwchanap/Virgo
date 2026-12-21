//
//  GameplayPlayheadLayer.swift
//  Virgo
//
//  HPA-1018 Step 1 — notation colors as plain values. The gameplay sheet
//  resolves its palette once in `GameplayView.body` and passes these values
//  down, so no drawing loop reads the environment. Step 2 — the measure wash
//  and ink playhead leaves, which observe playback state themselves.
//

import SwiftUI
import DrumNotation

/// Resolved colors for the gameplay notation sheet, carried as plain values.
struct GameplayNotationColors: Equatable {
    /// Heads, stems, beams, bars, clef, meter, feel marks, warnings, playhead.
    let ink: Color
    /// Decorative staff-line furniture tier.
    let staffLines: Color
    /// Pale grape wash behind the current measure.
    let measureWash: Color

    static let light = GameplayNotationColors(
        ink: Color(hex: 0x17131F),
        staffLines: Color(hex: 0x8E879C),
        measureWash: Color(hex: 0xB79CFF).opacity(0.34)
    )

    static let dark = GameplayNotationColors(
        ink: Color(hex: 0xF7F3FF),
        staffLines: Color(hex: 0x8177A0),
        measureWash: Color(hex: 0xB79CFF).opacity(0.24)
    )

    static func resolve(_ scheme: ColorScheme) -> Self {
        switch scheme {
        case .dark: return .dark
        case .light: return .light
        @unknown default: return .light
        }
    }

    var drumNotationAppearance: DrumNotationAppearance {
        DrumNotationAppearance(foreground: ink, staffLines: staffLines)
    }
}

/// The current measure's highlight band in sheet coordinates.
enum GameplayPlayheadBand {
    /// The band extends this far past the row's furniture bounds on each side.
    static let verticalPadding: CGFloat = 8

    /// The band for `measureIndex`: the measure's x-range and its row's
    /// `paintedBounds` padded by `verticalPadding`. Returns nil when no
    /// engraving, measure or row exists (the legacy fallback).
    static func rect(
        engraving: EngravedNotation?,
        measuresByIndex: [Int: EngravedMeasure],
        measureIndex: Int
    ) -> CGRect? {
        guard let engraving,
              let measure = measuresByIndex[measureIndex],
              let row = engraving.row(at: measure.rowIndex) else {
            return nil
        }
        let rowBounds = row.paintedBounds
        return CGRect(
            x: measure.xOffset,
            y: rowBounds.minY - verticalPadding,
            width: measure.width,
            height: rowBounds.height + verticalPadding * 2
        )
    }
}

/// Wash leaf: reads playback state in its own body so the sheet itself never
/// observes playhead movement.
struct GameplayMeasureWashLayer: View {
    let viewModel: GameplayViewModel
    let colors: GameplayNotationColors

    var body: some View {
        if viewModel.purpleBarPosition != nil,
           let band = GameplayPlayheadBand.rect(
               engraving: viewModel.cachedEngravedNotation,
               measuresByIndex: viewModel.cachedNotationMeasuresByIndex,
               measureIndex: viewModel.currentMeasureIndex
           ) {
            RoundedRectangle(cornerRadius: GameplayPlayheadMark.washCornerRadius)
                .fill(colors.measureWash)
                .frame(width: band.width, height: band.height)
                .position(x: band.midX, y: band.midY)
        }
    }
}

/// Playhead leaf: reads playback state and the latest judgment in its own
/// body so the sheet itself never observes playhead movement or hit state.
struct GameplayPlayheadLayer: View {
    let viewModel: GameplayViewModel
    let colors: GameplayNotationColors
    let width: CGFloat
    let viewportWidth: CGFloat
    let viewportHeight: CGFloat
    let horizontalScrollOffset: CGFloat?
    let verticalScrollOffset: CGFloat?

    var body: some View {
        if let position = viewModel.purpleBarPosition {
            let engraving = viewModel.cachedEngravedNotation
            let band = GameplayPlayheadBand.rect(
                engraving: engraving,
                measuresByIndex: viewModel.cachedNotationMeasuresByIndex,
                measureIndex: viewModel.currentMeasureIndex
            )
            ZStack(alignment: .topLeading) {
                GameplayPlayheadMark(position: position, band: band, colors: colors)
                if let judgment = viewModel.latestJudgment {
                    GameplayJudgmentPop(
                        accuracy: judgment,
                        position: position,
                        band: band,
                        contentWidth: width,
                        viewportWidth: viewportWidth,
                        viewportHeight: viewportHeight,
                        horizontalScrollOffset: horizontalScrollOffset,
                        verticalScrollOffset: verticalScrollOffset,
                        contentHeight: engraving?.contentHeight,
                        rowInkRects: viewModel.cachedNotationRowInkRectsByRow[viewModel.currentRow] ?? []
                    )
                }
            }
        }
    }
}

/// Placement geometry for the judgment pop. Horizontal placement prefers 17pt
/// right of the playhead clamped inside the content width. Vertical placement
/// is row-wide so the pill never jumps while the playhead crosses a beam or
/// notehead. If that placement cannot keep `inkGap` clear inside a short
/// viewport, nearby horizontal gaps are tried; when no clear placement exists,
/// staying visible takes precedence over clearing the ink.
enum GameplayJudgmentPopGeometry {
    static let height: CGFloat = 28
    static let horizontalGap: CGFloat = 17
    /// Clearance kept between the pill and any notation ink it could cover.
    static let inkGap: CGFloat = 4
    /// Vertical headroom a row needs above its topmost ink for the above-ink
    /// pill; row scroll anchors pull up by this much so auto-scroll never
    /// clips the pill at the viewport top.
    static let rowAnchorHeadroom: CGFloat = height + inkGap

    struct PlacementInput {
        let pillSize: CGSize
        let fallbackStaffTop: CGFloat
        /// `EngravedNotation.contentHeight`; nil on the legacy no-engraving path.
        let contentHeight: CGFloat?
        /// Precomputed row ink rects from `GameplayNotationInstall`.
        let rowInkRects: [CGRect]
        /// The tracked vertical viewport range in sheet coordinates; nil keeps
        /// the content-height clamp on systems without scroll tracking.
        let visibleVerticalRange: ClosedRange<CGFloat>?
    }

    /// Leading edge: 17pt right of the playhead, clamped inside the visible
    /// horizontal range (defaulting to the whole content width).
    static func leadingX(
        playheadX: CGFloat,
        pillWidth: CGFloat,
        contentWidth: CGFloat,
        visibleHorizontalRange: ClosedRange<CGFloat>? = nil
    ) -> CGFloat {
        let lowerBound = visibleHorizontalRange?.lowerBound ?? 0
        let upperBound = visibleHorizontalRange?.upperBound ?? contentWidth
        return max(lowerBound, min(playheadX + horizontalGap, upperBound - pillWidth))
    }

    /// The horizontal viewport range in sheet coordinates when scrolling is
    /// actually tracked; nil preserves the content-width clamp on systems
    /// without scroll-geometry tracking.
    static func visibleHorizontalRange(
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        horizontalScrollOffset: CGFloat?
    ) -> ClosedRange<CGFloat>? {
        guard let horizontalScrollOffset else { return nil }
        let visibleMinX = max(0, min(horizontalScrollOffset, contentWidth))
        let visibleMaxX = max(
            visibleMinX,
            min(contentWidth, horizontalScrollOffset + viewportWidth)
        )
        return visibleMinX...visibleMaxX
    }

    /// The vertical viewport range in sheet coordinates when scrolling is
    /// actually tracked; nil preserves the content-height clamp on systems
    /// without scroll-geometry tracking.
    static func visibleVerticalRange(
        contentHeight: CGFloat?,
        viewportHeight: CGFloat,
        verticalScrollOffset: CGFloat?
    ) -> ClosedRange<CGFloat>? {
        guard let contentHeight, let verticalScrollOffset else { return nil }
        let visibleMinY = max(0, min(verticalScrollOffset, contentHeight))
        let visibleMaxY = max(
            visibleMinY,
            min(contentHeight, verticalScrollOffset + viewportHeight)
        )
        return visibleMinY...visibleMaxY
    }

    /// Top edge in sheet coordinates. With no engraving the legacy fallback
    /// sits just above the staff top. With an engraving, the row's full ink
    /// extents decide the slot, so the result is stable across the row. When
    /// scroll tracking is available, slots outside the visible vertical range
    /// are rejected and the fallback gap search starts at the viewport top.
    static func topY(_ input: PlacementInput) -> CGFloat {
        let pillHeight = max(input.pillSize.height, height)
        let fallbackStaffTop = input.fallbackStaffTop
        guard let contentHeight = input.contentHeight else {
            return max(0, fallbackStaffTop - pillHeight - inkGap)
        }
        let rowInk = input.rowInkRects
        let minTop = input.visibleVerticalRange?.lowerBound ?? 0
        let contentMaxTop = max(0, contentHeight - pillHeight)
        let maxTop: CGFloat
        if let visibleVerticalRange = input.visibleVerticalRange {
            maxTop = min(contentMaxTop, max(minTop, visibleVerticalRange.upperBound - pillHeight))
        } else {
            maxTop = contentMaxTop
        }
        guard !rowInk.isEmpty else {
            return min(max(minTop, fallbackStaffTop - pillHeight - inkGap), maxTop)
        }
        let inkTop = rowInk.map(\.minY).min() ?? fallbackStaffTop
        let inkBottom = rowInk.map(\.maxY).max() ?? fallbackStaffTop
        let above = inkTop - inkGap - pillHeight
        if above >= minTop && above <= maxTop {
            return above
        }
        let below = inkBottom + inkGap
        if below >= minTop && below <= maxTop {
            return below
        }
        return firstClearTop(overlapping: rowInk, height: pillHeight, minTop: minTop, maxTop: maxTop)
    }

    /// Single-pass grouping of `rowInkRects(in:rowIndex:)` for every row,
    /// computed once when an engraving is installed so playhead ticks never
    /// rescan the engraving's primitives.
    static func rowInkRectsByRow(in engraving: EngravedNotation) -> [Int: [CGRect]] {
        var rectsByRow: [Int: [CGRect]] = [:]
        func add(_ rect: CGRect, to row: Int) {
            guard !rect.isNull, !rect.isEmpty else { return }
            rectsByRow[row, default: []].append(rect)
        }
        for row in engraving.rows {
            add(row.paintedBounds, to: row.index)
        }
        addRowIndexedPrimitives(engraving, add: add)
        addNoteLinkedPrimitives(engraving, add: add)
        return rectsByRow
    }

    private static func addRowIndexedPrimitives(
        _ engraving: EngravedNotation,
        add: (CGRect, Int) -> Void
    ) {
        for head in engraving.noteHeads { add(head.paintedBounds, head.rowIndex) }
        for rest in engraving.rests { add(rest.paintedBounds, rest.rowIndex) }
        for ledger in engraving.ledgerLines { add(ledger.paintedBounds, ledger.rowIndex) }
        for dot in engraving.rhythmDots { add(dot.paintedBounds, dot.rowIndex) }
        for control in engraving.controls { add(control.paintedBounds, control.rowIndex) }
        for tuplet in engraving.tuplets { add(tuplet.paintedBounds, tuplet.rowIndex) }
    }

    private static func addNoteLinkedPrimitives(
        _ engraving: EngravedNotation,
        add: (CGRect, Int) -> Void
    ) {
        let noteRows = Dictionary(
            engraving.noteHeads.map { ($0.noteID, $0.rowIndex) },
            uniquingKeysWith: { _, last in last }
        )
        for stem in engraving.stems {
            for row in Set(stem.noteIDs.compactMap { noteRows[$0] }) {
                add(stem.paintedBounds, row)
            }
        }
        for beam in engraving.beams {
            for row in Set(beam.noteIDs.compactMap { noteRows[$0] }) {
                add(beam.paintedBounds, row)
            }
        }
        for flag in engraving.flags {
            if let row = noteRows[flag.noteID] { add(flag.paintedBounds, row) }
        }
        for articulation in engraving.articulations {
            if let row = noteRows[articulation.noteID] { add(articulation.paintedBounds, row) }
        }
    }

    /// Reference per-row ink scan: furniture plus every primitive that can sit
    /// above, below or across the staff. Stems/beams/flags/articulations
    /// carry note IDs rather than a row index, so they resolve through the
    /// note heads' row map. Tests compare the install-time grouping against
    /// this scan; placement reads the cache.
    static func rowInkRects(in engraving: EngravedNotation, rowIndex: Int) -> [CGRect] {
        var rects: [CGRect] = []
        if let row = engraving.row(at: rowIndex) {
            rects.append(row.paintedBounds)
        }
        rects.append(contentsOf: engraving.noteHeads.filter { $0.rowIndex == rowIndex }.map(\.paintedBounds))
        rects.append(contentsOf: engraving.rests.filter { $0.rowIndex == rowIndex }.map(\.paintedBounds))
        rects.append(contentsOf: engraving.ledgerLines.filter { $0.rowIndex == rowIndex }.map(\.paintedBounds))
        rects.append(contentsOf: engraving.rhythmDots.filter { $0.rowIndex == rowIndex }.map(\.paintedBounds))
        rects.append(contentsOf: engraving.controls.filter { $0.rowIndex == rowIndex }.map(\.paintedBounds))
        rects.append(contentsOf: engraving.tuplets.filter { $0.rowIndex == rowIndex }.map(\.paintedBounds))
        let noteRows = Dictionary(
            engraving.noteHeads.map { ($0.noteID, $0.rowIndex) },
            uniquingKeysWith: { _, last in last }
        )
        func belongsToRow(_ noteIDs: [Int]) -> Bool {
            noteIDs.contains { noteRows[$0] == rowIndex }
        }
        rects.append(contentsOf: engraving.stems.filter { belongsToRow($0.noteIDs) }.map(\.paintedBounds))
        rects.append(contentsOf: engraving.beams.filter { belongsToRow($0.noteIDs) }.map(\.paintedBounds))
        rects.append(contentsOf: engraving.flags.filter { noteRows[$0.noteID] == rowIndex }.map(\.paintedBounds))
        rects.append(
            contentsOf: engraving.articulations.filter { noteRows[$0.noteID] == rowIndex }.map(\.paintedBounds)
        )
        return rects.filter { !$0.isNull && !$0.isEmpty }
    }

    /// Last resort when neither above nor below the row's ink fits: pick the
    /// first vertical gap tall enough, or the visible clamp when none exists.
    private static func firstClearTop(
        overlapping: [CGRect],
        height: CGFloat,
        minTop: CGFloat,
        maxTop: CGFloat
    ) -> CGFloat {
        let blocked = overlapping
            .map { ($0.minY - inkGap, $0.maxY + inkGap) }
            .sorted { $0.0 < $1.0 }
        var cursor = minTop
        for interval in blocked {
            if interval.0 - cursor >= height {
                return min(cursor, maxTop)
            }
            cursor = max(cursor, interval.1)
        }
        if maxTop - cursor >= height {
            return cursor
        }
        return min(max(cursor, 0), maxTop)
    }
}

extension GameplayJudgmentPopGeometry {
    /// Origin in sheet coordinates. The preferred leading edge stays beside
    /// the playhead. Dense rows can leave no clear vertical slot there in a
    /// short viewport, so a colliding placement searches nearby horizontal
    /// gaps and recomputes the vertical slot against only the ink that overlaps
    /// each candidate. Untracked scroll viewports keep the legacy preferred
    /// clamp rather than moving the pill somewhere visibility cannot prove.
    static func origin(
        playheadX: CGFloat,
        contentWidth: CGFloat,
        visibleHorizontalRange: ClosedRange<CGFloat>?,
        verticalInput: PlacementInput
    ) -> CGPoint {
        let preferredX = leadingX(
            playheadX: playheadX,
            pillWidth: verticalInput.pillSize.width,
            contentWidth: contentWidth,
            visibleHorizontalRange: visibleHorizontalRange
        )
        let preferredY = topY(verticalInput)
        let preferred = CGPoint(x: preferredX, y: preferredY)
        let preferredRect = pillRect(at: preferred, pillSize: verticalInput.pillSize)
        guard verticalInput.rowInkRects.contains(where: { $0.intersects(clearanceRect(preferredRect)) }),
              let visibleHorizontalRange,
              verticalInput.visibleVerticalRange != nil else {
            return preferred
        }
        return horizontalFallbackOrigin(
            preferredX: preferredX,
            contentWidth: contentWidth,
            visibleHorizontalRange: visibleHorizontalRange,
            verticalInput: verticalInput
        ) ?? preferred
    }

    private static func horizontalFallbackOrigin(
        preferredX: CGFloat,
        contentWidth: CGFloat,
        visibleHorizontalRange: ClosedRange<CGFloat>,
        verticalInput: PlacementInput
    ) -> CGPoint? {
        let pillWidth = verticalInput.pillSize.width
        let lowerBound = max(0, visibleHorizontalRange.lowerBound)
        let upperBound = min(contentWidth, visibleHorizontalRange.upperBound) - pillWidth
        guard lowerBound <= upperBound else { return nil }

        var candidates = [lowerBound, upperBound]
        for rect in verticalInput.rowInkRects {
            candidates.append(rect.minX - pillWidth - inkGap)
            candidates.append(rect.maxX + inkGap)
        }
        let orderedCandidates = candidates
            .map { min(max($0, lowerBound), upperBound) }
            .sorted {
                let lhsDistance = abs($0 - preferredX)
                let rhsDistance = abs($1 - preferredX)
                return lhsDistance == rhsDistance ? $0 < $1 : lhsDistance < rhsDistance
            }

        for candidateX in orderedCandidates {
            let localInk = verticalInput.rowInkRects.filter {
                $0.maxX > candidateX - inkGap && $0.minX < candidateX + pillWidth + inkGap
            }
            let localInput = PlacementInput(
                pillSize: verticalInput.pillSize,
                fallbackStaffTop: verticalInput.fallbackStaffTop,
                contentHeight: verticalInput.contentHeight,
                rowInkRects: localInk,
                visibleVerticalRange: verticalInput.visibleVerticalRange
            )
            let candidate = CGPoint(x: candidateX, y: topY(localInput))
            let candidateRect = pillRect(at: candidate, pillSize: verticalInput.pillSize)
            if verticalInput.rowInkRects.allSatisfy({ !$0.intersects(clearanceRect(candidateRect)) }) {
                return candidate
            }
        }
        return nil
    }

    private static func clearanceRect(_ rect: CGRect) -> CGRect {
        rect.insetBy(dx: -inkGap, dy: -inkGap)
    }

    private static func pillRect(at origin: CGPoint, pillSize: CGSize) -> CGRect {
        CGRect(x: origin.x, y: origin.y, width: pillSize.width, height: max(pillSize.height, height))
    }
}

/// Judgment pop beside the playhead: a 28pt pill in the hit's candy fill with
/// a `textOnCandy` label, preferring 17pt right of the playhead and staying
/// clear of the row's notation ink inside the sheet. Local to gameplay
/// (`ToyboxJudgmentBadge` is the 44pt results-sized badge).
private struct GameplayJudgmentPop: View {
    static let height: CGFloat = GameplayJudgmentPopGeometry.height
    static let cornerRadius: CGFloat = 14
    static let horizontalPadding: CGFloat = 12
    /// 0.02em at 14pt, matching the board.
    static let letterTracking: CGFloat = 0.28

    @Environment(\.colorScheme) private var colorScheme
    let accuracy: TimingAccuracy
    let position: (x: Double, y: Double)
    let band: CGRect?
    let contentWidth: CGFloat
    let viewportWidth: CGFloat
    let viewportHeight: CGFloat
    let horizontalScrollOffset: CGFloat?
    let verticalScrollOffset: CGFloat?
    let contentHeight: CGFloat?
    let rowInkRects: [CGRect]

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let fallbackStaffTop = band?.minY ?? CGFloat(position.y) - GameplayLayout.staffHeight / 2
        GameplayJudgmentPopPlacement(
            playheadX: CGFloat(position.x),
            fallbackStaffTop: fallbackStaffTop,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            viewportHeight: viewportHeight,
            horizontalScrollOffset: horizontalScrollOffset,
            verticalScrollOffset: verticalScrollOffset,
            contentHeight: contentHeight,
            rowInkRects: rowInkRects
        ) {
            Text(accuracy.toyboxLabel)
                .font(ToyboxType.rubik(14, weight: .black))
                .tracking(Self.letterTracking)
                .foregroundStyle(theme.textOnCandy)
                .padding(.horizontal, Self.horizontalPadding)
                // minHeight, not fixed height: 28pt at default sizes, growing
                // with scaled text instead of clipping it.
                .frame(minHeight: Self.height)
                .background(
                    RoundedRectangle(cornerRadius: Self.cornerRadius)
                        .fill(accuracy.toyboxColor)
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(accuracy.toyboxLabel)
                .accessibilityIdentifier("gameplayJudgment")
        }
    }
}

/// Places the pill at its measured intrinsic size using
/// `GameplayJudgmentPopGeometry`.
private struct GameplayJudgmentPopPlacement: Layout {
    let playheadX: CGFloat
    let fallbackStaffTop: CGFloat
    let contentWidth: CGFloat
    let viewportWidth: CGFloat
    let viewportHeight: CGFloat
    let horizontalScrollOffset: CGFloat?
    let verticalScrollOffset: CGFloat?
    let contentHeight: CGFloat?
    let rowInkRects: [CGRect]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        guard let pill = subviews.first else { return }
        let pillSize = pill.sizeThatFits(.unspecified)
        let visibleHorizontalRange = GameplayJudgmentPopGeometry.visibleHorizontalRange(
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            horizontalScrollOffset: horizontalScrollOffset
        )
        let visibleVerticalRange = GameplayJudgmentPopGeometry.visibleVerticalRange(
            contentHeight: contentHeight,
            viewportHeight: viewportHeight,
            verticalScrollOffset: verticalScrollOffset
        )
        let origin = GameplayJudgmentPopGeometry.origin(
            playheadX: playheadX,
            contentWidth: contentWidth,
            visibleHorizontalRange: visibleHorizontalRange,
            verticalInput: GameplayJudgmentPopGeometry.PlacementInput(
                pillSize: pillSize,
                fallbackStaffTop: fallbackStaffTop,
                contentHeight: contentHeight,
                rowInkRects: rowInkRects,
                visibleVerticalRange: visibleVerticalRange
            )
        )
        pill.place(
            at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
            anchor: .topLeading,
            proposal: ProposedViewSize(pillSize)
        )
    }
}

/// The ink playhead mark as a pure value view: an opaque round-capped line
/// spanning the band and a dot at its top.
struct GameplayPlayheadMark: View {
    static let lineWidth: CGFloat = 5
    static let dotRadius: CGFloat = 9
    /// The board SVG centers the dot 2pt above the band top.
    static let dotCenterOffsetY: CGFloat = -2
    static let washCornerRadius: CGFloat = 16

    let position: (x: Double, y: Double)
    let band: CGRect?
    let colors: GameplayNotationColors

    var body: some View {
        let x = CGFloat(position.x)
        let lineTop = band?.minY ?? CGFloat(position.y) - GameplayLayout.staffHeight / 2
        let lineBottom = band?.maxY ?? CGFloat(position.y) + GameplayLayout.staffHeight / 2
        ZStack(alignment: .topLeading) {
            Path { path in
                path.move(to: CGPoint(x: x, y: lineTop))
                path.addLine(to: CGPoint(x: x, y: lineBottom))
            }
            .stroke(
                colors.ink,
                style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round)
            )
            Circle()
                .fill(colors.ink)
                .frame(width: Self.dotRadius * 2, height: Self.dotRadius * 2)
                .position(x: x, y: lineTop + Self.dotCenterOffsetY)
        }
    }
}
