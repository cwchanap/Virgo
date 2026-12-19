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

    var body: some View {
        if let position = viewModel.purpleBarPosition {
            let band = GameplayPlayheadBand.rect(
                engraving: viewModel.cachedEngravedNotation,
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
                        engraving: viewModel.cachedEngravedNotation,
                        rowIndex: viewModel.currentRow
                    )
                }
            }
        }
    }
}

/// Placement geometry for the judgment pop. Horizontal placement stays 17pt
/// right of the playhead clamped inside the content width. Vertically the
/// board keeps the pill above the notation ink, so the pill prefers the space
/// above the row's ink (clear of every notehead, beam, stem and staff rect
/// whose x-range overlaps it), falls back below the row's ink when the sheet
/// top leaves no room above, and always stays inside the sheet bounds.
enum GameplayJudgmentPopGeometry {
    static let height: CGFloat = 28
    static let horizontalGap: CGFloat = 17
    /// Clearance kept between the pill and any notation ink it could cover.
    static let inkGap: CGFloat = 4

    struct PlacementInput {
        let playheadX: CGFloat
        let pillSize: CGSize
        let contentWidth: CGFloat
        let fallbackStaffTop: CGFloat
        let engraving: EngravedNotation?
        let rowIndex: Int
    }

    /// Leading edge: 17pt right of the playhead, clamped inside `contentWidth`.
    static func leadingX(
        playheadX: CGFloat,
        pillWidth: CGFloat,
        contentWidth: CGFloat
    ) -> CGFloat {
        max(0, min(playheadX + horizontalGap, contentWidth - pillWidth))
    }

    /// Top edge in sheet coordinates. With no engraving the legacy fallback
    /// sits just above the staff top. With an engraving, the pill clears the
    /// ink whose horizontal span overlaps its own, preferring above; `topY`
    /// is always clamped into `[0, contentHeight - height]`.
    static func topY(_ input: PlacementInput) -> CGFloat {
        let pillSize = input.pillSize
        let playheadX = input.playheadX
        let contentWidth = input.contentWidth
        let fallbackStaffTop = input.fallbackStaffTop
        let rowIndex = input.rowIndex
        let pillHeight = max(pillSize.height, height)
        guard let engraving = input.engraving else {
            return max(0, fallbackStaffTop - pillHeight - inkGap)
        }
        let leading = leadingX(
            playheadX: playheadX,
            pillWidth: pillSize.width,
            contentWidth: contentWidth
        )
        let overlapping = rowInkRects(in: engraving, rowIndex: rowIndex).filter {
            $0.maxX > leading - inkGap && $0.minX < leading + pillSize.width + inkGap
        }
        let contentHeight = engraving.contentHeight
        let maxTop = max(0, contentHeight - pillHeight)
        guard !overlapping.isEmpty else {
            return min(max(0, fallbackStaffTop - pillHeight - inkGap), maxTop)
        }
        let inkTop = overlapping.map(\.minY).min() ?? fallbackStaffTop
        let inkBottom = overlapping.map(\.maxY).max() ?? fallbackStaffTop
        let above = inkTop - inkGap - pillHeight
        if above >= 0 && above <= maxTop {
            return above
        }
        let below = inkBottom + inkGap
        if below >= 0 && below <= maxTop {
            return below
        }
        return firstClearTop(overlapping: overlapping, height: pillHeight, maxTop: maxTop)
    }

    /// Painted ink of `rowIndex`: furniture plus every primitive that can sit
    /// above, below or across the staff. Stems/beams/flags/articulations
    /// carry note IDs rather than a row index, so they resolve through the
    /// note heads' row map.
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

    /// Last resort when neither above nor below the row's ink fits inside the
    /// sheet: pick the first vertical gap tall enough, clamped to the sheet.
    private static func firstClearTop(
        overlapping: [CGRect],
        height: CGFloat,
        maxTop: CGFloat
    ) -> CGFloat {
        let blocked = overlapping
            .map { ($0.minY - inkGap, $0.maxY + inkGap) }
            .sorted { $0.0 < $1.0 }
        var cursor: CGFloat = 0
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

/// Judgment pop beside the playhead: a 28pt pill in the hit's candy fill with
/// a `textOnCandy` label, 17pt right of the playhead, vertically clear of the
/// row's notation ink and clamped inside the sheet. Local to gameplay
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
    let engraving: EngravedNotation?
    let rowIndex: Int

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let fallbackStaffTop = band?.minY ?? CGFloat(position.y) - GameplayLayout.staffHeight / 2
        GameplayJudgmentPopPlacement(
            playheadX: CGFloat(position.x),
            fallbackStaffTop: fallbackStaffTop,
            contentWidth: contentWidth,
            engraving: engraving,
            rowIndex: rowIndex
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
    let engraving: EngravedNotation?
    let rowIndex: Int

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
        let x = GameplayJudgmentPopGeometry.leadingX(
            playheadX: playheadX,
            pillWidth: pillSize.width,
            contentWidth: contentWidth
        )
        let y = GameplayJudgmentPopGeometry.topY(
            GameplayJudgmentPopGeometry.PlacementInput(
                playheadX: playheadX,
                pillSize: pillSize,
                contentWidth: contentWidth,
                fallbackStaffTop: fallbackStaffTop,
                engraving: engraving,
                rowIndex: rowIndex
            )
        )
        pill.place(
            at: CGPoint(x: bounds.minX + x, y: bounds.minY + y),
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
