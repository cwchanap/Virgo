//
//  GameplayView.swift
//  Virgo
//
//  Created by Chan Wai Chan on 30/6/2025.
//

import SwiftUI
import AVFoundation
import Combine

@MainActor
struct GameplayView: View {
    // MARK: - Dependencies
    /// Shared practice settings service - single source of truth injected via environment
    @EnvironmentObject private var practiceSettings: PracticeSettingsService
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
    @State private var cachedFallbackTrack: DrumTrack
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

    /// Creates a binding for isPlaying when viewModel exists, or returns a constant false binding
    private var isPlayingBinding: Binding<Bool> {
        guard let viewModel = viewModel else {
            return .constant(false)
        }
        return Binding(
            get: { viewModel.isPlaying },
            set: { viewModel.isPlaying = $0 }
        )
    }

    private var isGameplayReady: Bool {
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
                rhythmFatalSheet(
                    message: fatalPracticeMessage,
                    onDismiss: dismissFatalPractice
                )
                .accessibilityIdentifier("gameplayRoot")
            } else {
                Group {
                    if isGameplayReady {
                        VStack(spacing: 16) {
                            // Header with track info and controls
                            GameplayHeaderView(
                                track: viewModel?.track ?? cachedFallbackTrack,
                                isPlaying: isPlayingBinding,
                                viewModel: viewModel,
                                onDismiss: dismissGameplay,
                                onPlayPause: { viewModel?.togglePlayback() },
                                onRestart: { viewModel?.restartPlayback() }
                            )
                            .background(Palette.stage)

                            // Main sheet music area - now the primary scrollable content
                            sheetCard(colors: colors, theme: theme)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)

                            // Bottom controls
                            controlsView
                        }
                        .padding(.top, 20)
                        .padding(.horizontal, GameplaySheetMetrics.horizontalMargin)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("gameplayRoot")
                    } else {
                        Palette.stage
                            .overlay(Text("Loading...").foregroundColor(Palette.chalk))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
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
        .surface(.ink)
        .foregroundColor(Palette.chalk)
        .colorScheme(.dark)
        .onDisappear {
            viewModel?.cleanup()
        }
        .sheet(isPresented: Binding(
            get: { viewModel?.isShowingSessionResults ?? false },
            set: { viewModel?.isShowingSessionResults = $0 }
        )) {
            if let vm = viewModel {
                SessionResultsView(
                    highScore: vm.scorePersistence.bestScore(for: chart),
                    recordResult: vm.sessionRecordResult,
                    scoreSnapshot: vm.sessionScoreSnapshot,
                    onPlayAgain: {
                        vm.isShowingSessionResults = false
                        vm.restartPlayback()
                        vm.togglePlayback()
                    },
                    onDone: {
                        vm.isShowingSessionResults = false
                        dismissGameplay()
                    }
                )
            }
        }
        .alert("MIDI Device Required", isPresented: Binding(
            get: { viewModel?.isShowingMIDIDeviceAlert ?? false },
            set: { viewModel?.isShowingMIDIDeviceAlert = $0 }
        )) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(viewModel?.midiDeviceAlertMessage ?? "")
        }
        .alert("Background Music Unavailable", isPresented: Binding(
            get: { viewModel?.bgmLoadingError != nil },
            set: { if !$0 { viewModel?.bgmLoadingError = nil } }
        )) {
            Button("OK", role: .cancel) { }
        } message: {
            // `bgmLoadingError` is only non-nil when this alert presents, so the
            // empty default never renders. Tells the user gameplay fell back to
            // metronome-only instead of dropping the BGM failure silently.
            Text((viewModel?.bgmLoadingError ?? "") + "\n\nPlaying with the metronome only.")
        }
    }

    /// The outlined sheet card: the bare sheet content inset by the card
    /// padding (plus the outline, since `strokeBorder` takes no layout width)
    /// and clipped to the card shape.
    private func sheetCard(colors: GameplayNotationColors, theme: ToyboxTheme) -> some View {
        let shape = RoundedRectangle(cornerRadius: ToyboxMetrics.cardRadius, style: .circular)
        return GeometryReader { inner in
            sheetMusicView(geometry: inner, colors: colors, cardColor: theme.card)
        }
        .padding(.top, GameplaySheetMetrics.cardTopPadding + ToyboxMetrics.outlineWidth)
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
