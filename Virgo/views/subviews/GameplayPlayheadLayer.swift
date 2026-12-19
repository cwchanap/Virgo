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

/// Playhead leaf: reads playback state in its own body so the sheet itself
/// never observes playhead movement.
struct GameplayPlayheadLayer: View {
    let viewModel: GameplayViewModel
    let colors: GameplayNotationColors

    var body: some View {
        if let position = viewModel.purpleBarPosition {
            let band = GameplayPlayheadBand.rect(
                engraving: viewModel.cachedEngravedNotation,
                measuresByIndex: viewModel.cachedNotationMeasuresByIndex,
                measureIndex: viewModel.currentMeasureIndex
            )
            GameplayPlayheadMark(position: position, band: band, colors: colors)
        }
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
