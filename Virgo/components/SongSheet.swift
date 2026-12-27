//
//  SongSheet.swift
//  Virgo
//
//  The Toybox song sheet (VIRGO-39). Draws copied `SongSheetContent` values —
//  never a `Song` or `Chart` — one `SongSheetChartRow` per chart, the preview
//  ring, Close and "Delete song…". One scores sheet for the whole song sheet.
//  The confirm/deleting/failure states arrive with the delete task.
//

import SwiftData
import SwiftUI

// MARK: - Scores sheet state

/// Which chart's scores are open — one scores sheet for the whole song sheet,
/// not one per row. Injectable so tests can assert the presented target
/// without depending on a real second presentation.
@MainActor
final class SongSheetScoresState: ObservableObject {
    @Published var chart: Chart?
}

// MARK: - Scores sheet content

/// The presented scores sheet: today's `ChartScoresView` with a Done button
/// that closes it. The Done button belongs to this sheet — NOT to
/// `ChartScoresView`, which the Scores tab presents with Back.
struct SongSheetScores: View {
    let chart: Chart
    let onDone: () -> Void

    var body: some View {
        NavigationStack {
            ChartScoresView(chart: chart)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done", action: onDone)
                            .accessibilityIdentifier("chartScoresDoneButton")
                    }
                }
        }
    }
}

// MARK: - Sheet

@MainActor
struct SongSheet: View {
    /// The copied values and the chart references they pair with, built once
    /// when the song is tapped. Drawing reads `prepared.content` alone; the
    /// references only play, open scores and start timing checks.
    private let prepared: SongSheetPrepared
    private let previewState: ToyboxPreviewState
    private let style: ToyboxSheetStyle
    private let isCompactWidth: Bool
    private let onPlay: (Chart) -> Void
    private let onPreviewTap: () -> Void
    private let onClose: () -> Void
    private let onDelete: () -> Void
    /// Per-row loader override (tests); `nil` gives each row its own loader.
    private let rowLoaderOverride: ((Chart) -> ChartPracticeStateLoader?)?

    @StateObject private var scores: SongSheetScoresState
    @Environment(\.colorScheme) private var colorScheme

    init(
        prepared: SongSheetPrepared,
        previewState: ToyboxPreviewState,
        style: ToyboxSheetStyle,
        isCompactWidth: Bool,
        onPlay: @escaping (Chart) -> Void,
        onPreviewTap: @escaping () -> Void,
        onClose: @escaping () -> Void,
        onDelete: @escaping () -> Void,
        scores: SongSheetScoresState? = nil,
        rowLoaderOverride: ((Chart) -> ChartPracticeStateLoader?)? = nil
    ) {
        self.prepared = prepared
        self.previewState = previewState
        self.style = style
        self.isCompactWidth = isCompactWidth
        self.onPlay = onPlay
        self.onPreviewTap = onPreviewTap
        self.onClose = onClose
        self.onDelete = onDelete
        self.rowLoaderOverride = rowLoaderOverride
        // Created here (not as a default argument): default expressions
        // evaluate nonisolated, and the state holder is MainActor-isolated.
        self._scores = StateObject(wrappedValue: scores ?? SongSheetScoresState())
    }

    var body: some View {
        card()
            .sheet(item: $scores.chart) { chart in
                SongSheetScores(chart: chart, onDone: { scores.chart = nil })
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(prepared.content.accessibilityTitle)
            .accessibilityAddTraits(.isHeader)
    }

    /// Floating keeps the card chrome (outline + hard shadow) and caps at the
    /// shared sheet width; filled spans the sheet with no card at all. The
    /// content hugs the card when it fits and scrolls INSIDE it when it does
    /// not (or directly, when filled), so the outline and shadow stay put.
    @ViewBuilder
    private func card() -> some View {
        if style == .floating {
            ToyboxCard(
                cornerRadius: ToyboxMetrics.sheetRadius,
                shadowOffset: ToyboxMetrics.sheetShadow,
                padding: ToyboxMetrics.sheetPadding
            ) {
                ViewThatFits(in: .vertical) {
                    sheetContent.fixedSize(horizontal: false, vertical: true)
                    ScrollView {
                        sheetContent
                    }
                }
            }
            .frame(maxWidth: ToyboxMetrics.sheetMaxCardWidth)
        } else {
            ScrollView {
                sheetContent
            }
        }
    }

    private var sheetContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            SongSheetHeader(
                content: prepared.content,
                previewState: previewState,
                isCompactWidth: isCompactWidth,
                onPreviewTap: onPreviewTap,
                onClose: onClose
            )
            rows
            ToyboxDestructiveButton("Delete song…", action: onDelete)
        }
    }

    private var rows: some View {
        // Pairs built once by `SongSheetPrepared` — matched by index, so no
        // model is read here to draw or to find a row's chart.
        VStack(spacing: 12) {
            ForEach(Array(zip(prepared.content.charts, prepared.charts)), id: \.0.id) { entry, chart in
                SongSheetChartRow(
                    entry: entry,
                    chart: chart,
                    onPlay: { onPlay(chart) },
                    onScores: { scores.chart = chart },
                    loader: rowLoaderOverride?(chart)
                )
            }
        }
    }
}

// MARK: - Header

/// The song sheet header: drum ring with the preview badge, title, artist and
/// the wrapping neutral chips, with the round Close at the top-trailing
/// corner. Regular width uses the 104pt ring and the 36pt title; compact
/// width keeps the regular 84pt ring and a 26pt title.
struct SongSheetHeader: View {
    let content: SongSheetContent
    let previewState: ToyboxPreviewState
    let isCompactWidth: Bool
    let onPreviewTap: () -> Void
    let onClose: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    /// The same wording as the song card's preview control. The sheet shows
    /// only the pause badge while playing, with no elapsed time.
    private var previewLabel: String {
        switch previewState {
        case .idle: "Preview \(content.title)"
        case .playing: "Pause preview of \(content.title)"
        case .disabled: "No preview for \(content.title)"
        }
    }

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        HStack(alignment: .top, spacing: 16) {
            ToyboxDrumRing(
                bpmText: content.bpmText,
                tint: content.tint,
                size: isCompactWidth ? .regular : .large,
                preview: ToyboxPreviewAction(
                    state: previewState,
                    accessibilityLabel: previewLabel,
                    action: onPreviewTap
                )
            )
            VStack(alignment: .leading, spacing: 8) {
                Text(content.title)
                    .font(ToyboxType.rubik(isCompactWidth ? 26 : 36, weight: .black))
                    .foregroundStyle(theme.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(content.artist)
                    .font(ToyboxType.rubik(16, weight: .medium))
                    .foregroundStyle(theme.mutedText)
                ToyboxFlowLayout(spacing: 8) {
                    ForEach(content.headerChips, id: \.self) { chip in
                        ToyboxChip(chip)
                    }
                }
            }
            Spacer(minLength: 0)
            ToyboxRoundIconButton(
                systemImage: "xmark",
                accessibilityLabel: "Close \(content.title)",
                diameter: 48,
                action: onClose
            )
            .accessibilityIdentifier("songSheetCloseButton")
        }
    }
}
