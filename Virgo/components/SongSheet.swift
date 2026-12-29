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

    #if os(macOS)
    /// Sized so the best-score header plus at least three attempt rows fit in
    /// a content-sized macOS sheet (see the body comment).
    private static let contentMinHeight: CGFloat = 300
    #endif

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
        #if os(macOS)
        // CI's macOS scores-sheet screenshots (VIRGO-39) showed the best-score
        // header and the Done button with nothing between them: a `List` has no
        // intrinsic height, so a content-sized macOS sheet hugs the header and
        // gives the list nothing. The minimum keeps the header plus at least
        // three attempt rows visible; more attempts scroll inside the list.
        // iPad needs nothing — its sheet has a fixed form height.
        .frame(minHeight: Self.contentMinHeight)
        #endif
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
    /// The delete work itself: stops the clip and deletes through
    /// `ServerSongService`, returning success. The sheet owns the confirm,
    /// the deleting state and the inline failure.
    private let onDelete: () async -> Bool
    /// Per-row loader override (tests); `nil` gives each row its own loader.
    private let rowLoaderOverride: ((Chart) -> ChartPracticeStateLoader?)?

    @StateObject private var scores: SongSheetScoresState
    /// The delete confirm is presented.
    @State private var isConfirmPresented = false
    /// A delete is running: the sheet cannot close and everything else is inert.
    @State private var isDeleting = false
    /// The last delete failed — the inline alert bar above the button.
    @State private var deleteFailed = false
    @Environment(\.colorScheme) private var colorScheme

    init(
        prepared: SongSheetPrepared,
        previewState: ToyboxPreviewState,
        style: ToyboxSheetStyle,
        isCompactWidth: Bool,
        onPlay: @escaping (Chart) -> Void,
        onPreviewTap: @escaping () -> Void,
        onClose: @escaping () -> Void,
        onDelete: @escaping () async -> Bool,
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
            // Decision 3: the sheet cannot close while it deletes. Close is
            // inert (the content is disabled below) and the system's own
            // dismissal — swipe down, macOS Escape — is blocked; the macOS
            // Escape hook closes through the normal path only when not
            // deleting. While the confirm is up, Escape belongs to the
            // confirm: its dismissal bubbles here from the confirm's window
            // and must only dismiss that confirm, not the sheet with it.
            .interactiveDismissDisabled(isDeleting || isConfirmPresented)
            #if os(macOS)
            .onExitCommand {
                guard !isDeleting, !isConfirmPresented else { return }
                onClose()
            }
            #endif
            .toyboxConfirmation(
                isPresented: $isConfirmPresented,
                title: "Delete \(prepared.content.title)?",
                message: Self.confirmMessage,
                confirmLabel: "Delete",
                cancelLabel: "Cancel",
                confirmSystemImage: "trash",
                confirmAccessibilityIdentifier: "songSheetDeleteConfirmButton",
                cancelAccessibilityIdentifier: "songSheetDeleteCancelButton",
                onConfirm: { Task { await performDelete() } }
            )
            .accessibilityElement(children: .contain)
            .accessibilityLabel(prepared.content.accessibilityTitle)
            .accessibilityAddTraits(.isHeader)
    }

    /// Decision 4's exact confirm wording.
    private static let confirmMessage =
        "This removes the song’s charts and audio from this device and permanently deletes its scores."

    /// Exactly one delete runs: the sheet's own guard rejects a re-entry —
    /// the service's guard reports its second call as a failure, so it must
    /// not be relied on. The failure alert clears when a delete starts;
    /// success closes through the normal close path.
    private func performDelete() async {
        guard !isDeleting else { return }
        isDeleting = true
        deleteFailed = false
        let success = await onDelete()
        isDeleting = false
        if success {
            onClose()
        } else {
            deleteFailed = true
        }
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
                isDeleting: isDeleting,
                onPreviewTap: onPreviewTap,
                onClose: onClose
            )
            rows
            deleteSection
        }
        // While deleting everything else in the sheet is inert: Close, the
        // preview ring, every row control and the Delete control itself.
        .disabled(isDeleting)
    }

    /// The inline failure alert sits ABOVE the delete control; the control
    /// itself is the destructive button, or a spinner with "Deleting…".
    @ViewBuilder
    private var deleteSection: some View {
        if deleteFailed {
            ToyboxAlertBar(
                title: "Couldn’t delete \(prepared.content.title).",
                message: "The song is still here. Try again."
            )
            // Contained so the bar's own layout frame is queryable — the
            // step-5 UI tests and the artifact geometry assert it by this
            // identifier.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("songSheetDeleteAlert")
        }
        deleteControl
    }

    @ViewBuilder
    private var deleteControl: some View {
        if isDeleting {
            let theme = ToyboxTheme.resolve(colorScheme)
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.regular)
                    // The system accent washes into the dark card — the theme
                    // ink keeps the spinner visible in both schemes.
                    .tint(theme.ink)
                Text("Deleting…")
                    .font(ToyboxType.rubik(14, weight: .extraBold))
                    .foregroundStyle(theme.ink)
            }
            .frame(minWidth: ToyboxMetrics.minTouchTarget, minHeight: ToyboxMetrics.minTouchTarget)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Deleting…")
        } else {
            ToyboxDestructiveButton("Delete song…") { isConfirmPresented = true }
                .accessibilityIdentifier("songSheetDeleteButton")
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
    /// While deleting the sheet's content is disabled; the ring must look it.
    let isDeleting: Bool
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
            // The ring keeps its rim at full colour through its own disabled
            // Button by design, so while deleting it gets the same 0.45 dim a
            // disabled row gets (`SongRowButtonStyle`) — ring and badge.
            .opacity(isDeleting ? 0.45 : 1)
            VStack(alignment: .leading, spacing: 8) {
                Text(content.title)
                    .font(ToyboxType.rubik(isCompactWidth ? 26 : 36, weight: .black))
                    .foregroundStyle(theme.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .accessibilityIdentifier("songSheetTitle")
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
