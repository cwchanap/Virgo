//
//  GameplayView.swift
//  Virgo
//
//  Created by Chan Wai Chan on 30/6/2025.
//

import SwiftUI
import AVFoundation
import Combine
import SwiftData

@MainActor
struct GameplayView: View {
    // MARK: - Dependencies
    /// Shared practice settings service - single source of truth injected via environment
    @EnvironmentObject var practiceSettings: PracticeSettingsService
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme

    let chart: Chart
    let metronome: MetronomeEngine
    private let usesInjectedViewModel: Bool
    private let initialPracticeState: ChartPracticeState
    private let onDismissOverride: (() -> Void)?

    // MARK: - ViewModel
    /// Consolidated state management - initialized lazily with environment dependencies
    @State var viewModel: GameplayViewModel?
    /// Cached fallback track to avoid constructing a new DrumTrack on every render
    @State var cachedFallbackTrack: DrumTrack
    @State var sheetHorizontalScrollOffset: CGFloat = 0
    @State var sheetVerticalScrollOffset: CGFloat = 0
    @ScaledMetric(relativeTo: .body) private var judgmentPillHeight: CGFloat =
        GameplayJudgmentPopGeometry.height
    @StateObject private var practiceStateLoader: ChartPracticeStateLoader

    var practiceState: ChartPracticeState {
        practiceStateLoader.state.isResolved ? practiceStateLoader.state : initialPracticeState
    }

    init(
        chart: Chart,
        metronome: MetronomeEngine,
        initialViewModel: GameplayViewModel? = nil,
        initialPracticeState: ChartPracticeState? = nil,
        onDismiss: (() -> Void)? = nil
    ) {
        let resolvedInitialPracticeState = initialPracticeState ?? ChartPracticeState.initial(chart: chart)
        self.chart = chart
        self.metronome = metronome
        self.usesInjectedViewModel = initialViewModel != nil
        self.initialPracticeState = resolvedInitialPracticeState
        self.onDismissOverride = onDismiss
        self._cachedFallbackTrack = State(initialValue: DrumTrack(chart: chart))
        self._viewModel = State(initialValue: initialViewModel)
        self._practiceStateLoader = StateObject(wrappedValue: ChartPracticeStateLoader(
            initialState: resolvedInitialPracticeState
        ))
    }

    var isGameplayReady: Bool {
        viewModel?.isGameplayPrepared == true
    }

    private var fatalPracticeMessage: String? {
        if practiceState.isResolved, !practiceState.isPracticeEnabled {
            return practiceState.reason ?? String(localized: "Unsupported chart timing")
        }
        // One practice-unavailable surface (HPA-166 Task 7): fatal rhythm
        // timing or a notation-preparation failure.
        return viewModel?.practiceUnavailableMessage
    }

    private func dismissGameplay() {
        if let onDismissOverride {
            onDismissOverride()
        } else {
            dismiss()
        }
    }

    func dismissFatalPractice() {
        guard fatalPracticeMessage != nil else { return }
        dismissGameplay()
    }

    @MainActor
    private func prepareGameplay(initialRowWidth: CGFloat) async {
        if usesInjectedViewModel || viewModel?.isGameplayPrepared == true {
            return
        }
        // Reset speed to default before creating ViewModel to prevent stale speed from previous chart
        practiceSettings.resetSpeed()
        // Initialize viewModel with environment dependencies
        if viewModel == nil {
            viewModel = GameplayViewModel(
                chart: chart,
                metronome: metronome,
                practiceSettings: practiceSettings,
                scorePersistence: ScorePersistenceService(modelContext: modelContext)
            )
        }
        // Check if the task was cancelled immediately after viewModel creation
        if Task.isCancelled {
            viewModel?.cleanup()
            viewModel = nil
            return
        }
        guard let vm = viewModel else { return }
        // Load SwiftData relationships asynchronously to avoid blocking main thread
        await vm.loadChartData()
        // Check cancellation after the async boundary to avoid setup with incomplete state
        guard !Task.isCancelled else { return }
        // Seed the sheet width before setupGameplay builds the first visible notation layout.
        vm.updateRowWidth(initialRowWidth)
        // setupGameplay loads the persisted speed for this chart (SC-06)
        await vm.setupGameplay()
        // Cancellation across the final async boundary means onDisappear already
        // ran cleanup; do not wire delegates or metronome subscriptions after that.
        guard !Task.isCancelled, vm.isGameplayPrepared else { return }
        // Setup InputManager delegate and metronome subscription after viewModel is ready
        vm.inputManager.delegate = vm.inputHandler
        vm.wireInputHandler()
        vm.setupMetronomeSubscription()
        Logger.userAction("Opened gameplay view for track: \(vm.track?.title ?? "Unknown")")
    }

    var body: some View {
        let colors = GameplayNotationColors.resolve(colorScheme)
        let theme = ToyboxTheme.resolve(colorScheme)
        GeometryReader { geometry in
            if let fatalPracticeMessage {
                ZStack {
                    // SwiftUI merges a lone nested `.contain` group into its
                    // parent; the hidden ground keeps the card container intact.
                    ToyboxTheme.resolve(colorScheme).ground
                        .ignoresSafeArea()
                        .accessibilityHidden(true)
                    rhythmFatalSheet(
                        message: fatalPracticeMessage,
                        onDismiss: dismissFatalPractice
                    )
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("gameplayRoot")
            } else {
                ZStack {
                    // Stays mounted under the results, so Play again starts at once.
                    // Bounded like the shell's slots: a wide hidden sheet must not
                    // widen the results.
                    ViewThatFits(in: .vertical) {
                        gameplayColumn(colors: colors, theme: theme, verticalSpaceConstrained: false)
                        gameplayColumn(colors: colors, theme: theme, verticalSpaceConstrained: true)
                    }
                    .frame(
                        minWidth: 0,
                        maxWidth: geometry.size.width,
                        minHeight: 0,
                        maxHeight: geometry.size.height,
                        alignment: .topLeading
                    )
                    .clipped()
                    .toyboxKeptMounted(isHidden: viewModel?.sessionResults != nil)

                    if let viewModel, let results = viewModel.sessionResults {
                        // Keeps the nested results container apart, as above.
                        theme.ground
                            .ignoresSafeArea()
                            .accessibilityHidden(true)
                        SessionResultsView(
                            content: results,
                            onPlayAgain: viewModel.playAgain,
                            onDone: dismissGameplay
                        )
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("gameplayRoot")
                .task(id: chart.timingFingerprint) {
                    await practiceStateLoader.load(chart: chart)
                    guard practiceStateLoader.state.isPracticeEnabled else { return }
                    let initialRowWidth = GameplaySheetMetrics.rowWidth(containerWidth: geometry.size.width)
                    await prepareGameplay(initialRowWidth: initialRowWidth)
                }
            }
        }
        #if os(iOS)
        .toolbar(.hidden, for: .navigationBar)
        #endif
        .toyboxSurface()
        .onDisappear {
            viewModel?.cleanup()
        }
    }

    /// One complete header/alerts/sheet/transport column. `ViewThatFits`
    /// measures both chrome variants against the real alert and width-dependent
    /// heights; the compact variant is only a fallback when the regular column
    /// cannot leave the first staff visible.
    private func gameplayColumn(
        colors: GameplayNotationColors,
        theme: ToyboxTheme,
        verticalSpaceConstrained: Bool
    ) -> some View {
        VStack(spacing: verticalSpaceConstrained ? 8 : 16) {
            // Header with track info and score (transport lives in the bottom bar)
            GameplayHeaderView(
                track: viewModel?.track ?? cachedFallbackTrack,
                viewModel: viewModel,
                verticalSpaceConstrained: verticalSpaceConstrained,
                onDismiss: dismissGameplay
            )

            if let viewModel, viewModel.isShowingMIDIDeviceAlert {
                GameplayMIDIAlertBar(
                    message: viewModel.midiDeviceAlertMessage,
                    offersResume: viewModel.midiAlertOffersResume,
                    onResume: { viewModel.togglePlayback() }
                )
            }

            if let viewModel, let bgmLoadingError = viewModel.bgmLoadingError {
                GameplayBGMAlertBar(
                    errorMessage: bgmLoadingError,
                    onDismiss: { viewModel.bgmLoadingError = nil }
                )
            }

            // Sheet card - mounted from the first frame; its content switches
            sheetCard(colors: colors, theme: theme, verticalSpaceConstrained: verticalSpaceConstrained)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Bottom controls
            controlsView(verticalSpaceConstrained: verticalSpaceConstrained)
        }
        .padding(.top, verticalSpaceConstrained ? 8 : 20)
        .padding(.horizontal, GameplaySheetMetrics.horizontalMargin)
    }

    /// Height the sheet viewport needs at scroll offset zero for the first
    /// staff's bottom line to remain visible. Engraved coordinates already
    /// include any normalization inset; the legacy fallback uses its staff
    /// formula. One extra point covers the stroked line edge.
    private var minimumFirstRowStaffViewportHeight: CGFloat {
        if let row = viewModel?.cachedEngravedNotation?.row(at: 0),
           let staffBottom = row.staffLineYs.max() {
            return staffBottom + 1
        }
        return GameplayLayout.StaffLinePosition.line1.absoluteY(for: 0) + 1
    }

    /// Height the sheet viewport needs at scroll offset zero for every first-row
    /// notehead below the staff to remain visible. Stems can extend farther and
    /// remain scrollable; the compact fallback only promises the playable heads.
    private var minimumFirstRowNoteViewportHeight: CGFloat {
        let staffMinimum = minimumFirstRowStaffViewportHeight
        guard let noteBottom = viewModel?.cachedEngravedNotation?.noteHeads
            .filter({ $0.rowIndex == 0 })
            .map(\.paintedBounds.maxY)
            .max() else {
            return staffMinimum
        }
        return max(staffMinimum, noteBottom + 1)
    }

    /// Height the sheet viewport needs for the first staff and the judgment
    /// pill below notes that paint under it (notably kick noteheads).
    private var minimumFirstRowSheetViewportHeight: CGFloat {
        let staffMinimum = minimumFirstRowStaffViewportHeight
        guard let rowInk = viewModel?.cachedNotationRowInkRectsByRow[0],
              let inkBottom = rowInk.map(\.maxY).max() else {
            return staffMinimum
        }
        return max(
            staffMinimum,
            inkBottom + GameplayJudgmentPopGeometry.inkGap + judgmentPillHeight
        )
    }

    /// The outlined sheet card: the bare sheet content inset by the card
    /// padding (plus the outline, since `strokeBorder` takes no layout width)
    /// and clipped to the card shape.
    private func sheetCard(
        colors: GameplayNotationColors,
        theme: ToyboxTheme,
        verticalSpaceConstrained: Bool
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: ToyboxMetrics.cardRadius, style: .circular)
        return GeometryReader { inner in
            if isGameplayReady {
                sheetMusicView(geometry: inner, colors: colors, cardColor: theme.card)
            } else {
                GameplayLoadingCard()
            }
        }
        .frame(minHeight: verticalSpaceConstrained
            ? minimumFirstRowNoteViewportHeight
            : minimumFirstRowSheetViewportHeight)
        .padding(
            .top,
            (verticalSpaceConstrained ? 4 : GameplaySheetMetrics.cardTopPadding)
                + ToyboxMetrics.outlineWidth
        )
        .padding(
            .horizontal,
            GameplaySheetMetrics.cardHorizontalPadding + ToyboxMetrics.outlineWidth
        )
        .clipShape(shape)
        .toyboxSlab(
            fill: theme.card,
            outlineWidth: ToyboxMetrics.outlineWidth,
            cornerRadius: ToyboxMetrics.cardRadius,
            shadowOffset: ToyboxMetrics.cardShadow
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("gameplaySheetCard")
    }
}

// MARK: - Stable Staff Lines Background View
struct StaffLinesBackgroundView: View {
    let measurePositions: [GameplayLayout.MeasurePosition]
    let width: CGFloat
    let colors: GameplayNotationColors
    private let rows: [Int]

    init(
        measurePositions: [GameplayLayout.MeasurePosition],
        width: CGFloat = GameplayLayout.maxRowWidth,
        colors: GameplayNotationColors
    ) {
        self.measurePositions = measurePositions
        self.width = width
        self.colors = colors
        self.rows = Array(Set(measurePositions.map { $0.row })).sorted()
    }

    var body: some View {
        ZStack {
            ForEach(rows, id: \.self) { row in
                ZStack {
                    ForEach(0..<GameplayLayout.staffLineCount, id: \.self) { lineIndex in
                        Rectangle()
                            .frame(width: width, height: 1)
                            .foregroundColor(colors.staffLines)
                            .position(
                                x: width / 2,
                                y: GameplayLayout.StaffLinePosition(rawValue: lineIndex)?.absoluteY(for: row) ?? 0
                            )
                    }
                }
            }
        }
    }
}
