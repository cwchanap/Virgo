//
//  GameplayStateGalleryTests.swift
//  VirgoTests
//
//  HPA-1018 Step 7 — hosted Light/Dark state gallery: accessible frames for
//  every gameplay state (plus optional PNGs via VIRGO_SCREENSHOT_DIR), and a
//  layout-jump gate pinning the sheet card's outline edges.
//

import SwiftUI
import Testing
import Foundation
@testable import Virgo

#if os(macOS)

@Suite("Gameplay state gallery", .serialized)
@MainActor
struct GameplayStateGalleryTests {
    @Test("playing state renders the Perfect judgment and combo 1")
    func playingState() async throws {
        try await TestSetup.withTestSetup {
            for scheme in gallerySchemes {
                try await assertGalleryState(
                    state: "playing",
                    scheme: scheme,
                    expectation: GalleryExpectation(
                        identifiers: galleryChromeIdentifiers + ["gameplayJudgment"],
                        labels: ["Go back", "1× Combo", "Perfect"],
                        elementLabels: [
                            GalleryElementLabel(identifier: "gameplayJudgment", label: "Perfect")
                        ],
                        absentIdentifiers: [
                            "gameplayLoadingCard", "gameplayMIDIAlertBar", "gameplayBGMAlertBar"
                        ]
                    ),
                    makeFixture: {
                        let viewModel = await makeGalleryPreparedViewModel()
                        viewModel.isPlaying = true
                        let target = try #require(viewModel.cachedRhythmNoteTargets.first)
                        viewModel.recordHit(result: galleryTimelineResult(
                            target: target,
                            accuracy: .perfect,
                            hitSeconds: target.targetSecondsAtOneX
                        ))
                        viewModel.updateContinuousVisualsForTesting(
                            elapsedTime: target.targetSecondsAtOneX
                        )
                        #expect(viewModel.latestJudgment?.toyboxLabel == "Perfect")
                        #expect(viewModel.liveScoreSnapshot.currentCombo == 1)
                        return GalleryFixture(viewModel: viewModel)
                    }
                )
            }
        }
    }

    @Test("loading state renders the card over persistent chrome with disabled controls")
    func loadingState() async throws {
        try await TestSetup.withTestSetup {
            for scheme in gallerySchemes {
                try await assertGalleryState(
                    state: "loading",
                    scheme: scheme,
                    expectation: GalleryExpectation(
                        identifiers: galleryChromeIdentifiers + ["gameplayLoadingCard"],
                        labels: [
                            "Go back", "0× Combo", "Getting the chart ready…", "Loading chart"
                        ],
                        elementLabels: [
                            GalleryElementLabel(
                                identifier: "gameplayLoadingCard",
                                label: "Getting the chart ready…"
                            )
                        ],
                        disabledIdentifiers: [
                            "gameplayMainRestartButton",
                            "gameplayMainPlayPauseButton",
                            "gameplaySkipToEndButton"
                        ],
                        absentIdentifiers: [
                            "gameplayJudgment", "gameplayMIDIAlertBar", "gameplayBGMAlertBar"
                        ]
                    ),
                    makeFixture: {
                        let viewModel = GameplayViewModelTestSupport.makeViewModel()
                        #expect(!viewModel.isGameplayPrepared)
                        return GalleryFixture(viewModel: viewModel)
                    }
                )
            }
        }
    }

    @Test("notation failure renders the fatal empty state with its reason")
    func notationFailureState() async throws {
        try await TestSetup.withTestSetup {
            for scheme in gallerySchemes {
                try await assertGalleryState(
                    state: "notation-failed",
                    scheme: scheme,
                    expectation: GalleryExpectation(
                        identifiers: [
                            "gameplayRoot", "rhythmFatalPracticeMessage", "rhythmFatalBackButton"
                        ],
                        labels: [
                            "This chart can't be shown",
                            galleryNotationFailureMessage,
                            "Back to songs"
                        ],
                        absentIdentifiers: [
                            "gameplaySheetCard", "gameplayLoadingCard",
                            "gameplayMIDIAlertBar", "gameplayBGMAlertBar"
                        ]
                    ),
                    makeFixture: {
                        let viewModel = await makeGalleryPreparedViewModel()
                        viewModel.installPreparedNotation(.failed(GameplayNotationPreparationFailure(
                            detail: "gallery: deliberate engraving failure",
                            userMessage: galleryNotationFailureMessage
                        )))
                        #expect(viewModel.practiceUnavailableMessage == galleryNotationFailureMessage)
                        return GalleryFixture(viewModel: viewModel)
                    }
                )
            }
        }
    }

    @Test("MIDI disconnect mid-song renders the disconnected alert bar with Resume")
    func midiLostMidSongState() async throws {
        try await TestSetup.withTestSetup {
            for scheme in gallerySchemes {
                try await assertGalleryState(
                    state: "midi-lost",
                    scheme: scheme,
                    expectation: GalleryExpectation(
                        identifiers: galleryChromeIdentifiers + ["gameplayMIDIAlertBar"],
                        labels: [
                            "Go back",
                            "MIDI kit disconnected.",
                            "Your selected MIDI device disconnected. Reconnect it, then resume when ready.",
                            "Resume"
                        ],
                        absentIdentifiers: [
                            "gameplayLoadingCard", "gameplayJudgment", "gameplayBGMAlertBar"
                        ]
                    ),
                    makeFixture: {
                        let (settingsManager, userDefaults, suiteName) =
                            TestInputSettingsManager.makeIsolated(
                                suiteName: "GameplayStateGalleryTests.midiLost.\(UUID().uuidString)"
                            )
                        let viewModel = await makeGatedGalleryViewModel(
                            settingsManager: settingsManager
                        )
                        viewModel.startPlayback()
                        #expect(viewModel.isPlaying)
                        viewModel.handleSelectedMIDISourceDisconnect()
                        #expect(viewModel.isPlaying == false)
                        #expect(viewModel.isShowingMIDIDeviceAlert)
                        #expect(viewModel.midiAlertOffersResume)
                        return GalleryFixture(viewModel: viewModel, tearDown: {
                            userDefaults.removePersistentDomain(forName: suiteName)
                        })
                    }
                )
            }
        }
    }

    @Test("BGM load failure renders the background-music alert bar with Dismiss")
    func bgmUnavailableState() async throws {
        try await TestSetup.withTestSetup {
            for scheme in gallerySchemes {
                try await assertGalleryState(
                    state: "bgm-unavailable",
                    scheme: scheme,
                    expectation: GalleryExpectation(
                        identifiers: galleryChromeIdentifiers + ["gameplayBGMAlertBar"],
                        labels: [
                            "Go back",
                            "Background music unavailable.",
                            galleryBGMFailureMessage + " Playing with the metronome only.",
                            "Dismiss"
                        ],
                        absentIdentifiers: [
                            "gameplayLoadingCard", "gameplayJudgment", "gameplayMIDIAlertBar"
                        ]
                    ),
                    makeFixture: {
                        let viewModel = await makeGalleryPreparedViewModel()
                        viewModel.bgmLoadingError = galleryBGMFailureMessage
                        return GalleryFixture(viewModel: viewModel)
                    }
                )
            }
        }
    }

    @Test("combo break renders the broken sticker and Miss judgment pop")
    func comboBreakState() async throws {
        try await TestSetup.withTestSetup {
            for scheme in gallerySchemes {
                try await assertGalleryState(
                    state: "combo-break",
                    scheme: scheme,
                    expectation: GalleryExpectation(
                        identifiers: galleryChromeIdentifiers + ["gameplayJudgment"],
                        labels: ["Go back", "0× Combo break", "Miss"],
                        elementLabels: [
                            GalleryElementLabel(identifier: "gameplayJudgment", label: "Miss")
                        ],
                        absentIdentifiers: [
                            "gameplayLoadingCard", "gameplayMIDIAlertBar", "gameplayBGMAlertBar"
                        ]
                    ),
                    makeFixture: {
                        let viewModel = await makeGalleryPreparedViewModel()
                        viewModel.isPlaying = true
                        let target = try #require(viewModel.cachedRhythmNoteTargets.first)
                        let elapsed = target.targetSecondsAtOneX
                            + TimingAccuracy.good.toleranceMs / 1_000 + 0.01
                        viewModel.updateContinuousVisualsForTesting(elapsedTime: elapsed)
                        #expect(viewModel.latestJudgment?.toyboxLabel == "Miss")
                        #expect(viewModel.liveScoreSnapshot.currentCombo == 0)
                        #expect(viewModel.liveScoreSnapshot.missCount >= 1)
                        return GalleryFixture(viewModel: viewModel)
                    }
                )
            }
        }
    }

    @Test("loading and ready sheet cards keep identical outline edge rows")
    func loadingAndReadyCardsDoNotJump() async throws {
        try await TestSetup.withTestSetup {
            let loadingViewModel = GameplayViewModelTestSupport.makeViewModel()
            defer { loadingViewModel.cleanup() }
            let loading = try rasterizeHostedView(
                galleryView(loadingViewModel, scheme: .light),
                size: galleryViewport,
                colorScheme: .light
            )

            let readyViewModel = await makeGalleryPreparedViewModel()
            defer { readyViewModel.cleanup() }
            let ready = try rasterizeHostedView(
                galleryView(readyViewModel, scheme: .light),
                size: galleryViewport,
                colorScheme: .light
            )

            let loadingEdges = try #require(
                cardOutlineEdges(in: loading),
                "loading raster exposes no card outline edge rows"
            )
            let readyEdges = try #require(
                cardOutlineEdges(in: ready),
                "ready raster exposes no card outline edge rows"
            )
            #expect(
                loadingEdges.top == readyEdges.top,
                "card top edge jumped: loading \(loadingEdges.top), ready \(readyEdges.top)"
            )
            #expect(
                loadingEdges.bottom == readyEdges.bottom,
                "card bottom edge jumped: loading \(loadingEdges.bottom), ready \(readyEdges.bottom)"
            )
        }
    }
}

// MARK: - Gallery fixtures and helpers

private let galleryViewport = CGSize(width: 1_280, height: 832)
private let gallerySchemes: [ColorScheme] = [.light, .dark]
private let galleryChromeIdentifiers = [
    "gameplayRoot",
    "gameplayBackButton",
    "gameplaySheetCard",
    "gameplayMainRestartButton",
    "gameplayMainPlayPauseButton",
    "gameplaySkipToEndButton"
]
private let galleryNotationFailureMessage =
    "The notation engraving could not be prepared for this gallery render."
private let galleryBGMFailureMessage =
    "Failed to load BGM: The fixture audio file could not be opened."

private struct GalleryFixture {
    let viewModel: GameplayViewModel
    var tearDown: () -> Void = {}
}

private struct GalleryElementLabel {
    let identifier: String
    let label: String
}

private struct GalleryExpectation {
    var identifiers: [String]
    var labels: [String]
    var elementLabels: [GalleryElementLabel] = []
    var disabledIdentifiers: [String] = []
    var absentIdentifiers: [String] = []
}

private final class GalleryMIDISourceProvider: MIDISourceProviding {
    var sources: [MIDISourceDescriptor]

    init(_ sources: [MIDISourceDescriptor]) {
        self.sources = sources
    }

    func currentSources() -> [MIDISourceDescriptor] {
        sources
    }
}

private final class GalleryMIDISourceChangeListener: MIDISourceChangeListening {
    func start(_ onChange: @escaping () -> Void) -> Bool { true }
    func stop() {}
}

/// `VIRGO_SCREENSHOT_DIR` is passed as `TEST_RUNNER_VIRGO_SCREENSHOT_DIR` so
/// `xcodebuild` forwards it stripped of the prefix.
private var galleryScreenshotDirectory: URL? {
    guard let path = ProcessInfo.processInfo.environment["VIRGO_SCREENSHOT_DIR"],
          !path.isEmpty else {
        return nil
    }
    return URL(fileURLWithPath: path, isDirectory: true)
}

@MainActor
private func galleryView(_ viewModel: GameplayViewModel, scheme: ColorScheme) -> some View {
    GameplayView(
        chart: viewModel.chart,
        metronome: viewModel.metronome,
        initialViewModel: viewModel,
        onDismiss: {}
    )
    .environmentObject(viewModel.practiceSettings)
    .environment(\.colorScheme, scheme)
}

@MainActor
private func makeGalleryPreparedViewModel() async -> GameplayViewModel {
    let viewModel = await GameplayViewModelTestSupport.makePreparedViewModel()
    viewModel.updateRowWidth(GameplaySheetMetrics.rowWidth(containerWidth: galleryViewport.width))
    return viewModel
}

@MainActor
private func makeGatedGalleryViewModel(settingsManager: InputSettingsManager) async -> GameplayViewModel {
    settingsManager.setSelectedMIDISource(id: "coremidi:2", displayName: "TD-17")
    settingsManager.setMidiMapping(38, for: .snare)
    let provider = GalleryMIDISourceProvider([
        MIDISourceDescriptor(id: "coremidi:2", displayName: "TD-17", isConnected: true)
    ])
    let registry = MIDIDeviceRegistry(
        settingsManager: settingsManager,
        sourceProvider: provider,
        sourceChangeListener: GalleryMIDISourceChangeListener()
    )
    let manager = InputManager(
        settingsManager: settingsManager,
        deviceRegistry: registry,
        diagnosticsStore: MIDIDiagnosticsStore(),
        learnSession: MIDILearnSession(settingsManager: settingsManager)
    )
    manager.requiresMIDISourceForGameplay = true
    manager.reloadMappingsFromSettings()

    let viewModel = GameplayViewModel(
        chart: GameplayViewModelTestSupport.makeChart(
            noteCount: 4, interval: .eighth, measureOffset: 0.125
        ),
        metronome: GameplayViewModelTestSupport.makeMetronome(),
        practiceSettings: GameplayViewModelTestSupport.makeSettings()
    )
    viewModel.inputManager = manager
    await viewModel.loadChartData()
    await viewModel.setupGameplay()
    viewModel.updateRowWidth(GameplaySheetMetrics.rowWidth(containerWidth: galleryViewport.width))
    return viewModel
}

private func galleryTimelineResult(
    target: RhythmNoteTarget,
    accuracy: TimingAccuracy,
    hitSeconds: Double
) -> NoteMatchResult {
    NoteMatchResult(
        hitInput: InputHit(
            drumType: target.drumType,
            velocity: 1.0,
            timestamp: Date(timeIntervalSinceReferenceDate: 1_000)
        ),
        timingAccuracy: accuracy,
        timingError: 0,
        matchedEventID: target.eventID,
        matchedTargetPosition: target.position,
        matchedTargetSeconds: target.targetSecondsAtOneX,
        hitSongSeconds: hitSeconds,
        hitPosition: target.position
    )
}

@MainActor
private func assertGalleryState(
    state: String,
    scheme: ColorScheme,
    expectation: GalleryExpectation,
    makeFixture: @MainActor () async throws -> GalleryFixture
) async throws {
    let fixture = try await makeFixture()
    defer {
        fixture.viewModel.cleanup()
        fixture.tearDown()
    }
    let view = galleryView(fixture.viewModel, scheme: scheme)
    let snapshot = hostedAccessibilityFramesAndWindow(of: view, viewport: galleryViewport)
    assertGalleryFrames(snapshot, state: state, scheme: scheme, expectation: expectation)

    try await writeGalleryScreenshotIfRequested(
        state: state,
        scheme: scheme,
        makeFixture: makeFixture
    )
}

@MainActor
private func writeGalleryScreenshotIfRequested(
    state: String,
    scheme: ColorScheme,
    makeFixture: @MainActor () async throws -> GalleryFixture
) async throws {
    guard let directory = galleryScreenshotDirectory else { return }
    // A fresh fixture keeps the screenshot host independent of any .onDisappear
    // cleanup the accessibility probe's window teardown may have triggered.
    let fixture = try await makeFixture()
    defer {
        fixture.viewModel.cleanup()
        fixture.tearDown()
    }
    let slug = scheme == .dark ? "dark" : "light"
    let outputURL = directory.appendingPathComponent("gameplay-\(state)-\(slug).png")
    let bitmap = try rasterizeHostedView(
        galleryView(fixture.viewModel, scheme: scheme),
        size: galleryViewport,
        colorScheme: scheme,
        outputURL: outputURL
    )
    #expect(bitmap.width == Int(galleryViewport.width))
    #expect(bitmap.height == Int(galleryViewport.height))
    let data = try #require(try? Data(contentsOf: outputURL), "missing gallery PNG at \(outputURL.path)")
    #expect(data.count > 8, "gallery PNG at \(outputURL.path) is empty")
}

private func assertGalleryFrames(
    _ snapshot: (frames: [HostedAccessibilityElementFrameInfo], windowFrame: CGRect),
    state: String,
    scheme: ColorScheme,
    expectation: GalleryExpectation
) {
    let context = "\(state) \(scheme == .dark ? "dark" : "light")"
    let frames = snapshot.frames
    let window = snapshot.windowFrame
    for identifier in expectation.identifiers {
        guard let element = frames.first(where: { $0.identifier == identifier }) else {
            Issue.record("\(context): missing identifier '\(identifier)'; got \(frameDump(frames))")
            continue
        }
        assertFrameContained(element, in: window, context: "\(context): '\(identifier)'")
        if expectation.disabledIdentifiers.contains(identifier) {
            #expect(
                element.isEnabled == false,
                "\(context): '\(identifier)' enabled state \(String(describing: element.isEnabled))"
            )
        }
    }
    for label in expectation.labels {
        let matches = frames.filter { $0.label == label }
        guard !matches.isEmpty else {
            Issue.record("\(context): missing label '\(label)'; got \(frames.map(\.label))")
            continue
        }
        for element in matches {
            assertFrameContained(element, in: window, context: "\(context): '\(label)'")
        }
    }
    for expected in expectation.elementLabels {
        guard let element = frames.first(where: { $0.identifier == expected.identifier }) else {
            Issue.record(
                "\(context): missing element '\(expected.identifier)' labelled '\(expected.label)'"
            )
            continue
        }
        #expect(
            element.label == expected.label,
            "\(context): '\(expected.identifier)' label '\(element.label)' != '\(expected.label)'"
        )
        assertFrameContained(element, in: window, context: "\(context): '\(expected.identifier)'")
    }
    for identifier in expectation.absentIdentifiers {
        #expect(
            !frames.contains { $0.identifier == identifier },
            "\(context): unexpected identifier '\(identifier)'"
        )
    }
}

private func assertFrameContained(
    _ element: HostedAccessibilityElementFrameInfo,
    in window: CGRect,
    context: String
) {
    let frame = element.frame
    let contained = frame.minX >= window.minX - 1 && frame.maxX <= window.maxX + 1
        && frame.minY >= window.minY - 1 && frame.maxY <= window.maxY + 1
    #expect(contained, "\(context): frame \(frame) escapes window \(window)")
}

private func frameDump(_ frames: [HostedAccessibilityElementFrameInfo]) -> String {
    frames.map { "\($0.identifier)|\($0.label)" }.joined(separator: ", ")
}

/// Top and bottom outline edge rows of the sheet card in a Light raster.
/// In Light the card outline and its hard shadow share `#17131F`, so the
/// bottom-most matching row is the shadow's outer edge — a constant offset
/// from the card itself, which still catches any card layout jump. The column
/// at x = 640 must match and the row must be mostly outline so header or
/// notation ink cannot be mistaken for a card edge.
private func cardOutlineEdges(in bitmap: RasterBitmap) -> (top: Int, bottom: Int)? {
    guard bitmap.width == Int(galleryViewport.width),
          bitmap.height == Int(galleryViewport.height) else { return nil }
    let outline = RasterPixel(red: 0x17, green: 0x13, blue: 0x1F, alpha: 0xFF)
    let sampleX = Int(galleryViewport.width / 2)
    func isOutline(_ pixel: RasterPixel) -> Bool {
        abs(Int(pixel.red) - Int(outline.red))
            + abs(Int(pixel.green) - Int(outline.green))
            + abs(Int(pixel.blue) - Int(outline.blue)) <= 12
    }
    let edgeRows = (0..<bitmap.height).filter { y in
        let rowStart = y * bitmap.width
        guard isOutline(bitmap.pixel(at: rowStart + sampleX)) else { return false }
        let rowMatches = (0..<bitmap.width).reduce(0) { total, x in
            total + (isOutline(bitmap.pixel(at: rowStart + x)) ? 1 : 0)
        }
        return rowMatches > bitmap.width / 2
    }
    guard let top = edgeRows.first, let bottom = edgeRows.last, top < bottom else { return nil }
    return (top, bottom)
}

#endif
