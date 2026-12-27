//
//  GameplaySheetMusicView.swift
//  Virgo
//
//  HPA-166 Task 7 — production mounts the package renderer: the installed
//  `EngravedNotation` goes straight into `DrumNotationView`, the app-owned
//  feel/warning annotations layer above it, and the playhead + row anchors
//  read package row geometry. The legacy furniture fallback (staff lines,
//  bars, clef/meter) remains only for charts with no timeline notation; a
//  `.failed` preparation surfaces the practice-unavailable sheet instead.
//

import SwiftUI
import DrumNotation

/// Tracks scrolling through the scroll-geometry API: a GeometryReader
/// preference never re-measures on macOS because AppKit scrolling moves the
/// clip view, not the SwiftUI layout. Older systems keep the pre-existing
/// behavior (no scroll tracking, pill still clamps to the content bounds).
private struct GameplaySheetScrollTracker: ViewModifier {
    static var isTrackingAvailable: Bool {
        if #available(iOS 18.0, *) {
            return true
        }
        return false
    }

    @Binding var horizontalOffset: CGFloat
    @Binding var verticalOffset: CGFloat

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollGeometryChange(for: CGPoint.self) { geometry in
                geometry.contentOffset
            } action: { _, newOffset in
                if horizontalOffset != newOffset.x { horizontalOffset = newOffset.x }
                if verticalOffset != newOffset.y { verticalOffset = newOffset.y }
            }
        } else {
            content
        }
    }
}

/// Pure sheet-card dimensions shared by the root card and the row-width seed.
enum GameplaySheetMetrics {
    /// Root horizontal margin on each side of the sheet card.
    static let horizontalMargin: CGFloat = 28
    /// Card padding above the sheet content, before the outline inset.
    static let cardTopPadding: CGFloat = 14
    /// Card padding on each side of the sheet content, before the outline inset.
    static let cardHorizontalPadding: CGFloat = 30

    /// Row width available to the sheet content: the board's
    /// `w − 2·28 − 2·(30 + 3)`; 1280 → 1158.
    static func rowWidth(containerWidth: CGFloat) -> CGFloat {
        containerWidth - 2 * horizontalMargin
            - 2 * (cardHorizontalPadding + ToyboxMetrics.outlineWidth)
    }
}

/// Immutable values needed to render the complete static notation sheet.
///
/// The generation is the identity of this projection. The engraving and
/// presentation are copy-on-write values, so capturing them here is O(1).
struct GameplayStaticNotationInput: Equatable {
    let engraving: EngravedNotation?
    let presentation: GameplayNotationPresentation?
    /// Per-row scroll-anchor tops for the installed engraving — derived
    /// once at install; ignored when `usesEngravedNotation` is false.
    let engravedRowAnchorTops: [CGFloat]
    let legacyMeasurePositions: [GameplayLayout.MeasurePosition]
    let legacyContentHeight: CGFloat
    let timeSignature: TimeSignature
    let hasRenderableContent: Bool
    let generation: UInt64
    /// Resolved sheet palette; compared with `generation` so a Light/Dark
    /// switch repaints the `.equatable()` static sheet.
    let colors: GameplayNotationColors

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.generation == rhs.generation && lhs.colors == rhs.colors
    }

    /// Engraved notation drives the sheet only when an install is present —
    /// `hasRenderableContent` is the install state resolved once per
    /// generation (cleared installations and `.failed` leave it false).
    var usesEngravedNotation: Bool { hasRenderableContent && engraving != nil }

    var measurePositions: [GameplayLayout.MeasurePosition] {
        guard usesEngravedNotation, let engraving else { return legacyMeasurePositions }
        return engraving.measures.map { measure in
            GameplayLayout.MeasurePosition(
                row: measure.rowIndex,
                xOffset: measure.xOffset,
                measureIndex: measure.index
            )
        }
    }

    /// Sheet row count: the engraving's rows when installed, else the legacy
    /// fallback positions' rows.
    var rowCount: Int {
        if usesEngravedNotation, let engraving { return engraving.rows.count }
        return (legacyMeasurePositions.map { $0.row }.max() ?? 0) + 1
    }

    var contentWidth: CGFloat {
        engraving?.contentWidth ?? GameplayLayout.maxRowWidth
    }

    /// Sheet height: the engraving's declared `contentHeight` already covers
    /// its normalized ink and the last row's anchor extent — no app-side
    /// inset applies.
    var contentHeight: CGFloat {
        engraving?.contentHeight ?? legacyContentHeight
    }

    /// The deepest row anchor's top edge in sheet coordinates — the offset
    /// `scrollTo("row_N", anchor: .top)` targets for the final row. Tops
    /// may decrease row-over-row (a later row's topmost ink can sit above
    /// an earlier row's anchor), so the deepest is the max, not `.last`.
    var lastRowAnchorTop: CGFloat {
        if usesEngravedNotation { return engravedRowAnchorTops.max() ?? 0 }
        return rowCount > 0 ? legacyRowAnchorTop(rowCount - 1) : 0
    }

    /// Scroll-canvas height: the sheet content, extended when needed so the
    /// deepest row anchor can still reach the viewport top. The scroll view
    /// clamps the offset at `canvas − viewport`, so the last band top only
    /// arrives when the canvas runs a full viewport height below it —
    /// `contentHeight` alone ends at the sheet's own bottom.
    func scrollContentHeight(viewportHeight: CGFloat) -> CGFloat {
        max(contentHeight, lastRowAnchorTop + max(0, viewportHeight))
    }

    /// Per-row scroll-anchor tops in sheet coordinates: `row_i`'s top edge.
    /// Engraved sheets read the install-derived array
    /// (`GameplayNotationInstall.rowAnchorTops`), while the fallback
    /// derives each top from the legacy staff formula (three staff spaces
    /// above line 5, one row pitch per row). Every anchor sits at-or-above
    /// its own row's topmost ink — stems, flags, and above-staff note
    /// positions can paint above a row's band top, and
    /// `scrollTo("row_i", anchor: .top)` clips anything that starts above
    /// the anchor.
    var rowAnchorTops: [CGFloat] {
        if usesEngravedNotation { return engravedRowAnchorTops }
        return (0..<rowCount).map(legacyRowAnchorTop)
    }

    /// Legacy fallback: three staff spaces above line 5 of the first row,
    /// one row pitch per row.
    private func legacyRowAnchorTop(_ row: Int) -> CGFloat {
        let first = max(
            0,
            GameplayLayout.StaffLinePosition.line5.absoluteY(for: 0)
                - 3 * GameplayLayout.staffLineSpacing
        )
        let pitch = GameplayLayout.rowHeight + GameplayLayout.rowVerticalSpacing
        return first + CGFloat(row) * pitch
    }
}

extension GameplayView {
    @ViewBuilder
    func sheetMusicView(
        geometry: GeometryProxy,
        colors: GameplayNotationColors,
        cardColor: Color
    ) -> some View {
        if let viewModel, let message = viewModel.practiceUnavailableMessage {
            rhythmFatalSheet(message: message)
        } else if let viewModel = viewModel, viewModel.isGameplayPrepared {
            let staticInput = staticNotationInput(viewModel: viewModel, colors: colors)

            // The inner reader reports the ScrollView's own viewport size —
            // `geometry` spans the header and controls too — so the scroll
            // canvas extends exactly one real viewport below the last anchor.
            GeometryReader { sheetProxy in
                ScrollViewReader { proxy in
                    ScrollView([.horizontal, .vertical], showsIndicators: false) {
                        sheetScrollContent(
                            viewModel: viewModel,
                            colors: colors,
                            staticInput: staticInput,
                            viewportSize: sheetProxy.size
                        )
                    }
                    .modifier(GameplaySheetScrollTracker(
                        horizontalOffset: $sheetHorizontalScrollOffset,
                        verticalOffset: $sheetVerticalScrollOffset
                    ))
                    .background(cardColor)
                    .onChange(of: viewModel.currentRow) { _, newRow in
                        guard shouldAutoScrollSheet(
                            viewModel: viewModel,
                            isPlaying: viewModel.isPlaying
                        ) else { return }
                        withAnimation(.easeInOut(duration: 0.25)) {
                            proxy.scrollTo("row_\(newRow)", anchor: .top)
                        }
                    }
                    .onChange(of: viewModel.isPlaying) { _, nowPlaying in
                        guard shouldAutoScrollSheet(
                            viewModel: viewModel,
                            isPlaying: nowPlaying
                        ) else { return }
                        withAnimation(.easeInOut(duration: 0.25)) {
                            proxy.scrollTo("row_\(viewModel.currentRow)", anchor: .top)
                        }
                    }
                    .onChange(of: viewModel.sessionResults == nil) { _, resultsClosed in
                        // Auto-scroll runs only during playback, so a Play again that
                        // could not start would still show the last row.
                        guard resultsClosed, !viewModel.isPlaying else { return }
                        proxy.scrollTo("row_0", anchor: .top)
                    }
                    .onAppear {
                        viewModel.updateRowWidth(geometry.size.width)
                        restoreActiveSheetRow(viewModel: viewModel, proxy: proxy)
                    }
                    .onChange(of: geometry.size.width) { _, newWidth in
                        viewModel.updateRowWidth(newWidth)
                    }
                }
            }
        } else {
            GameplayLoadingCard()
        }
    }

    /// The scroll canvas content: measure wash, static notation, playhead.
    /// Sized to fill a narrower viewport because macOS 26 centers scroll
    /// content smaller than the scroll view, shifting sparse sheets.
    func sheetScrollContent(
        viewModel: GameplayViewModel,
        colors: GameplayNotationColors,
        staticInput: GameplayStaticNotationInput,
        viewportSize: CGSize
    ) -> some View {
        ZStack(alignment: .topLeading) {
            GameplayMeasureWashLayer(viewModel: viewModel, colors: colors)
            GameplayStaticNotationView(input: staticInput)
                .equatable()
            GameplayPlayheadLayer(
                viewModel: viewModel,
                colors: colors,
                width: staticInput.contentWidth,
                viewportWidth: viewportSize.width,
                viewportHeight: viewportSize.height,
                horizontalScrollOffset: GameplaySheetScrollTracker.isTrackingAvailable
                    ? sheetHorizontalScrollOffset
                    : nil,
                verticalScrollOffset: GameplaySheetScrollTracker.isTrackingAvailable
                    ? sheetVerticalScrollOffset
                    : nil
            )
        }
        .frame(
            width: max(staticInput.contentWidth, viewportSize.width),
            height: staticInput.scrollContentHeight(viewportHeight: viewportSize.height),
            alignment: .topLeading
        )
    }

    func staticNotationInput(
        viewModel: GameplayViewModel,
        colors: GameplayNotationColors
    ) -> GameplayStaticNotationInput {
        GameplayStaticNotationInput(
            engraving: viewModel.cachedEngravedNotation,
            presentation: viewModel.notationPresentation,
            engravedRowAnchorTops: viewModel.cachedNotationRowAnchorTops,
            legacyMeasurePositions: viewModel.cachedMeasurePositions,
            legacyContentHeight: viewModel.cachedLegacyContentHeight,
            timeSignature: viewModel.track?.timeSignature ?? .fourFour,
            hasRenderableContent: viewModel.cachedNotationHasRenderableContent,
            generation: viewModel.installedNotationGeneration,
            colors: colors
        )
    }

    func rhythmFatalSheet(message: String, onDismiss: (() -> Void)? = nil) -> some View {
        ToyboxEmptyStateCard(
            title: "This chart can't be shown",
            message: message,
            systemImage: "exclamationmark.triangle",
            actionLabel: onDismiss == nil ? nil : "Back to songs",
            actionStyle: .primary,
            actionAccessibilityIdentifier: onDismiss == nil ? nil : "rhythmFatalBackButton",
            onAction: onDismiss
        )
        .frame(maxWidth: 520)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rhythmFatalPracticeMessage")
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .toyboxSurface()
    }

    func restoreActiveSheetRow(viewModel: GameplayViewModel, proxy: ScrollViewProxy) {
        guard viewModel.currentRow > 0,
              hasScrollableSheetContent(viewModel: viewModel) else { return }
        proxy.scrollTo("row_\(viewModel.currentRow)", anchor: .top)
    }

    func hasScrollableSheetContent(viewModel: GameplayViewModel) -> Bool {
        viewModel.cachedNotationHasPlayableContent
            || !viewModel.cachedNotationHasRenderableContent
    }

    func shouldAutoScrollSheet(viewModel: GameplayViewModel, isPlaying: Bool) -> Bool {
        isPlaying && hasScrollableSheetContent(viewModel: viewModel)
    }

    // These value-based wrappers remain useful to the raster and layout tests.
    // The mounted gameplay sheet uses `GameplayStaticNotationView` above, so
    // none of these wrappers are evaluated by the playback-observed container.
    func staticSheetMusicContent(
        viewModel: GameplayViewModel,
        colors: GameplayNotationColors
    ) -> some View {
        GameplayStaticNotationLayers(
            input: staticNotationInput(viewModel: viewModel, colors: colors)
        )
    }

    /// Row-anchor column probe over the installed input's package-derived
    /// anchor geometry.
    func rowAnchorColumn(
        viewModel: GameplayViewModel,
        colors: GameplayNotationColors
    ) -> some View {
        let input = staticNotationInput(viewModel: viewModel, colors: colors)
        return GameplayRowAnchorColumn(rowAnchorTops: input.rowAnchorTops)
    }

    /// The installed engraving's printed rests — every engraved rest is
    /// printed by construction.
    func printedNotationRests(viewModel: GameplayViewModel) -> [EngravedRest] {
        viewModel.cachedEngravedNotation?.rests ?? []
    }

    func usesEngravedNotation(
        viewModel: GameplayViewModel,
        colors: GameplayNotationColors
    ) -> Bool {
        staticNotationInput(viewModel: viewModel, colors: colors).usesEngravedNotation
    }

    func sheetMeasurePositions(
        viewModel: GameplayViewModel,
        colors: GameplayNotationColors
    ) -> [GameplayLayout.MeasurePosition] {
        staticNotationInput(viewModel: viewModel, colors: colors).measurePositions
    }

    func sheetContentHeight(
        viewModel: GameplayViewModel,
        colors: GameplayNotationColors
    ) -> CGFloat {
        staticNotationInput(viewModel: viewModel, colors: colors).contentHeight
    }

    func sheetContentWidth(
        viewModel: GameplayViewModel,
        colors: GameplayNotationColors
    ) -> CGFloat {
        staticNotationInput(viewModel: viewModel, colors: colors).contentWidth
    }
}

private struct GameplayStaticNotationView: View, Equatable {
    let input: GameplayStaticNotationInput

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.input.generation == rhs.input.generation
            && lhs.input.colors == rhs.input.colors
    }

    var body: some View {
        GameplayStaticNotationLayers(input: input)
    }
}

private struct GameplayStaticNotationLayers: View {
    let input: GameplayStaticNotationInput

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let engraving = input.engraving, input.usesEngravedNotation {
                // The package view paints every primitive at the engraving's
                // final normalized sheet coordinates — no app translation,
                // no gameplay clock.
                DrumNotationView(
                    layout: engraving,
                    appearance: input.colors.drumNotationAppearance,
                    accessibilityLabels: input.presentation?.accessibilityLabels ?? [:]
                )
                // App-owned localized annotations layer above the package
                // sheet at the same topLeading origin.
                GameplayNotationAnnotationOverlay(
                    annotations: input.presentation?.annotations ?? .empty,
                    ink: input.colors.ink
                )
            } else {
                // No engraving is installed — no timeline snapshot, or the
                // last preparation failed — so the legacy furniture
                // fallback (staff lines, bars, clef/meter) is unchanged.
                StaffLinesBackgroundView(
                    measurePositions: input.legacyMeasurePositions,
                    width: input.contentWidth,
                    colors: input.colors
                )
                GameplayBarLinesView(
                    measurePositions: input.legacyMeasurePositions,
                    timeSignature: input.timeSignature,
                    colors: input.colors
                )
                GameplayClefsAndTimeSignaturesView(
                    measurePositions: input.legacyMeasurePositions,
                    timeSignature: input.timeSignature,
                    colors: input.colors
                )
            }

            GameplayRowAnchorColumn(rowAnchorTops: input.rowAnchorTops)
        }
    }
}

/// Legacy-fallback bar lines: one `barLineWidth` bar per measure start plus
/// the thin+thick double bar closing the last measure — the furniture tier
/// used when no engraving is installed.
private struct GameplayBarLinesView: View {
    let measurePositions: [GameplayLayout.MeasurePosition]
    let timeSignature: TimeSignature
    let colors: GameplayNotationColors

    var body: some View {
        ZStack {
            ForEach(measurePositions, id: \.measureIndex) { position in
                let centerY = GameplayLayout.StaffLinePosition.line3.absoluteY(for: position.row)
                Rectangle()
                    .frame(width: GameplayLayout.barLineWidth, height: GameplayLayout.staffHeight)
                    .foregroundColor(colors.ink.opacity(0.8))
                    .position(x: position.xOffset, y: centerY)
            }

            if let lastPosition = measurePositions.last {
                let measureWidth = GameplayLayout.measureWidth(for: timeSignature)
                let endX = lastPosition.xOffset + measureWidth
                let centerY = GameplayLayout.StaffLinePosition.line3.absoluteY(for: lastPosition.row)
                HStack(spacing: GameplayLayout.doubleBarLineSpacing) {
                    Rectangle()
                        .frame(
                            width: GameplayLayout.doubleBarLineWidths.thin,
                            height: GameplayLayout.staffHeight
                        )
                        .foregroundColor(colors.ink)
                    Rectangle()
                        .frame(
                            width: GameplayLayout.doubleBarLineWidths.thick,
                            height: GameplayLayout.staffHeight
                        )
                        .foregroundColor(colors.ink)
                }
                .position(x: endX, y: centerY)
            }
        }
    }
}

/// Legacy-fallback clef + meter furniture, drawn per distinct row.
private struct GameplayClefsAndTimeSignaturesView: View {
    let measurePositions: [GameplayLayout.MeasurePosition]
    let timeSignature: TimeSignature
    let colors: GameplayNotationColors

    var body: some View {
        let rows = Set(measurePositions.map { $0.row })
        return ZStack {
            ForEach(Array(rows), id: \.self) { row in
                Group {
                    DrumClefSymbol()
                        .frame(width: GameplayLayout.clefWidth, height: GameplayLayout.staffHeight)
                        .foregroundColor(colors.ink)
                        .position(
                            x: GameplayLayout.clefX,
                            y: GameplayLayout.StaffLinePosition.line3.absoluteY(for: row)
                        )

                    TimeSignatureSymbol(timeSignature: timeSignature, ink: colors.ink)
                        .frame(width: GameplayLayout.timeSignatureWidth, height: GameplayLayout.staffHeight)
                        .foregroundColor(colors.ink)
                        .position(
                            x: GameplayLayout.timeSignatureX,
                            y: GameplayLayout.StaffLinePosition.line3.absoluteY(for: row)
                        )
                }
            }
        }
    }
}

/// Invisible `ScrollViewReader` anchors `row_0…row_N`, each at its row's
/// own top edge. Anchor geometry is caller-supplied: install-derived
/// per-row tops for engraved sheets, the legacy staff formula for the
/// fallback sheet.
///
/// Each row is an overlaid spacer-plus-target pair — a `Color.clear`
/// spacer of `rowAnchorTops[row]` height above a 1pt target carrying the
/// `row_i` id. `scrollTo` reads layout geometry (an `.offset`-shifted
/// target still reports y=0), and a stacked `VStack` can only land
/// `row_i` at `tops[i]` when tops never decrease — but a later row's
/// topmost ink can sit above an earlier row's anchor, so per-row tops
/// must be allowed to decrease. Overlaying the pairs in a `ZStack` gives
/// each one an independent y=0 origin.
private struct GameplayRowAnchorColumn: View {
    /// `row_i`'s top edge in sheet coordinates (default-size pill reserve).
    let rowAnchorTops: [CGFloat]
    /// Tracks the judgment pill's Dynamic Type scale; the extra height above
    /// the default 28pt pill is pulled off each anchor so auto-scroll keeps a
    /// taller pill above the row's ink inside the viewport.
    @ScaledMetric(relativeTo: .body) private var scaledPillHeight: CGFloat =
        GameplayJudgmentPopGeometry.height

    var body: some View {
        let tops = GameplayRowAnchorGeometry.adjustedAnchorTops(
            rowAnchorTops,
            pillHeight: scaledPillHeight
        )
        ZStack(alignment: .topLeading) {
            ForEach(0..<max(tops.count, 1), id: \.self) { row in
                VStack(spacing: 0) {
                    Color.clear.frame(
                        width: 1,
                        height: tops.indices.contains(row) ? tops[row] : 0
                    )
                    Color.clear
                        .frame(width: 1, height: 1)
                        .id("row_\(row)")
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(false)
    }
}
