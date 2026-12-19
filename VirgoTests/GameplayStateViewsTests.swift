//
//  GameplayStateViewsTests.swift
//  VirgoTests
//
//  HPA-1018 Step 6 — loading card, inline alert bars and the fatal empty state.
//

import SwiftUI
import Testing
@testable import Virgo

#if os(macOS)
@Suite("Gameplay state views", .serialized)
@MainActor
struct GameplayStateViewsTests {
    @Test("loading card shows the chart-ready copy over the static loading bar")
    func loadingCardRendersCopyAndLoadingBar() throws {
        let viewport = CGSize(width: 420, height: 240)
        let card = GameplayLoadingCard()
            .frame(width: viewport.width, height: viewport.height)
            .toyboxSurface()

        let labels = hostedAccessibilityLabels(of: card, viewport: viewport).labels
        #expect(labels.contains("Getting the chart ready…"), "labels: \(labels)")
        #expect(labels.contains("Loading chart"), "labels: \(labels)")

        let frames = hostedAccessibilityFramesAndWindow(of: card, viewport: viewport).frames
        #expect(
            frames.contains {
                $0.identifier == "gameplayLoadingCard" && $0.label == "Getting the chart ready…"
            },
            "frames: \(frames.map { "\($0.identifier)|\($0.label)" })"
        )
        let bar = try #require(frames.first { $0.label == "Loading chart" })
        #expect(abs(bar.frame.width - 260) <= 1)
        #expect(abs(bar.frame.height - 18) <= 1)

        let node = try #require(
            hostedAccessibilityNode(of: card, viewport: viewport, targetLabel: "Loading chart")
        )
        #expect(node.value == nil || node.value?.isEmpty == true, "loading bar must not announce a value")
    }

    @Test("fatal sheet uses the Toybox empty state with its retained identifiers")
    func fatalSheetUsesToyboxEmptyState() throws {
        let gameplayView = GameplayView(
            chart: Chart(difficulty: .easy),
            metronome: MetronomeEngine(),
            onDismiss: {}
        )
        let withAction = gameplayView.rhythmFatalSheet(message: "Notation exploded", onDismiss: {})
            .frame(width: 1_280, height: 832)
        let actionFrames = hostedAccessibilityFramesAndWindow(
            of: withAction,
            viewport: CGSize(width: 1_280, height: 832)
        ).frames
        let actionLabels = actionFrames.map(\.label)
        #expect(actionLabels.contains("This chart can't be shown"), "labels: \(actionLabels)")
        #expect(actionLabels.contains("Notation exploded"), "labels: \(actionLabels)")
        #expect(actionLabels.contains("Back to songs"), "labels: \(actionLabels)")
        let actionCard = try #require(actionFrames.first { $0.identifier == "rhythmFatalPracticeMessage" })
        let actionButton = try #require(actionFrames.first { $0.identifier == "rhythmFatalBackButton" })
        #expect(actionButton.ancestorIdentifiers.contains("rhythmFatalPracticeMessage"))
        #expect(
            actionFrames.first { $0.label == "Notation exploded" }?
                .ancestorIdentifiers.contains("rhythmFatalPracticeMessage") == true
        )
        #expect(actionCard.ancestorIdentifiers.isEmpty == true)

        let withoutAction = gameplayView.rhythmFatalSheet(message: "Notation exploded")
            .frame(width: 1_280, height: 832)
        let noAction = hostedAccessibilityFramesAndWindow(
            of: withoutAction,
            viewport: CGSize(width: 1_280, height: 832)
        )
        #expect(!noAction.frames.map(\.label).contains("Back to songs"))
        #expect(!noAction.frames.map(\.identifier).contains("rhythmFatalBackButton"))
        #expect(noAction.frames.contains { $0.identifier == "rhythmFatalPracticeMessage" })
    }

    @Test("fatal gameplay root contains the fatal card and action")
    func fatalGameplayRootExposesCardAndActionIdentifiers() throws {
        let diagnostic = try PersistedRhythmDiagnostic(
            code: .unsupportedTimeSignature,
            severity: .timingFatal
        )
        let metadata = try ChartRhythmMetadata(
            timeSignature: nil,
            feel: .straight,
            measureLengthOverrides: [],
            bgmStartAnchor: nil,
            timingStatus: .fatal,
            diagnostics: [diagnostic]
        )
        let chart = Chart(difficulty: .easy)
        try chart.setRhythmMetadata(metadata)
        let view = GameplayView(chart: chart, metronome: MetronomeEngine(), onDismiss: {})
            .environmentObject(GameplayViewModelTestSupport.makeSettings())

        let viewport = CGSize(width: 1_280, height: 832)
        let frames = hostedAccessibilityFramesAndWindow(of: view, viewport: viewport).frames
        let root = try #require(frames.first { $0.identifier == "gameplayRoot" })
        let card = try #require(frames.first { $0.identifier == "rhythmFatalPracticeMessage" })
        let action = try #require(frames.first { $0.identifier == "rhythmFatalBackButton" })
        #expect(root.ancestorIdentifiers.isEmpty)
        #expect(card.ancestorIdentifiers.contains("gameplayRoot"))
        #expect(action.ancestorIdentifiers.contains("rhythmFatalPracticeMessage"))
        #expect(action.ancestorIdentifiers.contains("gameplayRoot"))
        let title = try #require(frames.first { $0.label == "This chart can't be shown" })
        let message = try #require(
            frames.first { $0.label == "Unsupported chart timing: The chart time signature is not supported." }
        )
        #expect(title.ancestorIdentifiers.contains("rhythmFatalPracticeMessage"))
        #expect(title.ancestorIdentifiers.contains("gameplayRoot"))
        #expect(message.ancestorIdentifiers.contains("rhythmFatalPracticeMessage"))
        #expect(message.ancestorIdentifiers.contains("gameplayRoot"))
        #expect(frames.map(\.label).contains("Back to songs"))
    }

    @Test("alert bars expose identifiers, copy and actions")
    func alertBarsExposeIdentifiersCopyAndActions() throws {
        let viewport = CGSize(width: 1_100, height: 260)
        var resumeCount = 0
        var dismissCount = 0
        let canvas = VStack(spacing: 16) {
            GameplayMIDIAlertBar(
                message: "Your selected MIDI device disconnected. Reconnect it, then resume when ready.",
                offersResume: true,
                onResume: { resumeCount += 1 }
            )
            GameplayMIDIAlertBar(
                message: "Select your MIDI device before starting.",
                offersResume: false,
                onResume: { resumeCount += 100 }
            )
            GameplayBGMAlertBar(
                errorMessage: "Failed to load BGM: UI test injected failure",
                onDismiss: { dismissCount += 1 }
            )
        }
        .padding(20)
        .frame(width: viewport.width, height: viewport.height, alignment: .top)
        .toyboxSurface()

        let frames = hostedAccessibilityFramesAndWindow(of: canvas, viewport: viewport).frames
        let identifiers = frames.map(\.identifier)
        let labels = frames.map(\.label)
        #expect(identifiers.filter { $0 == "gameplayMIDIAlertBar" }.count == 2)
        #expect(identifiers.contains("gameplayBGMAlertBar"))
        for label in [
            "MIDI kit disconnected.", "MIDI device needed.", "Resume",
            "Background music unavailable.",
            "Failed to load BGM: UI test injected failure Playing with the metronome only.",
            "Dismiss"
        ] {
            #expect(labels.contains(label), "missing '\(label)'; got \(labels)")
        }

        let session = HostedAccessibilitySession(of: canvas, viewport: viewport)
        defer { session.close() }
        _ = session.labels()
        #expect(session.press(targetLabel: "Resume").accepted)
        #expect(resumeCount == 1, "only the Resume-offering bar should wire its action")
        #expect(session.press(targetLabel: "Dismiss").accepted)
        #expect(dismissCount == 1)
    }

    @Test("gameplay canvas stacks MIDI and BGM alert bars above the sheet card")
    func gameplayCanvasStacksAlertBarsAboveCard() async throws {
        try await TestSetup.withTestSetup {
            let vm = await GameplayViewModelTestSupport.makePreparedViewModel()
            defer { vm.cleanup() }
            vm.isShowingMIDIDeviceAlert = true
            vm.midiDeviceAlertMessage = "Your selected MIDI device disconnected. Reconnect it, then resume when ready."
            vm.midiAlertOffersResume = true
            vm.bgmLoadingError = "Failed to load BGM: UI test injected failure"

            let view = GameplayView(chart: vm.chart, metronome: vm.metronome, initialViewModel: vm)
                .environmentObject(vm.practiceSettings)
            let viewport = CGSize(width: 1_280, height: 832)
            let frames = hostedAccessibilityFramesAndWindow(of: view, viewport: viewport).frames
            let midi = try #require(frames.first { $0.identifier == "gameplayMIDIAlertBar" })
            let bgm = try #require(frames.first { $0.identifier == "gameplayBGMAlertBar" })
            let card = try #require(frames.first { $0.identifier == "gameplaySheetCard" })
            // macOS AX frames use a bottom-left origin: larger maxY is higher.
            #expect(midi.frame.maxY > bgm.frame.maxY, "MIDI bar must sit above the BGM bar")
            #expect(bgm.frame.minY > card.frame.maxY, "BGM bar must sit above the sheet card")
            let labels = frames.map(\.label)
            #expect(labels.contains("MIDI kit disconnected."))
            #expect(labels.contains("Resume"))
            #expect(labels.contains("Background music unavailable."))
            #expect(labels.contains("Dismiss"))

            let session = HostedAccessibilitySession(of: view, viewport: viewport)
            defer { session.close() }
            _ = session.labels()
            #expect(session.press(targetLabel: "Dismiss").accepted)
            #expect(vm.bgmLoadingError == nil, "Dismiss must clear bgmLoadingError")
        }
    }
}
#endif
