//
//  GameplayJudgmentPopTests.swift
//  VirgoTests
//
//  HPA-1018 Step 3 — hosted judgment pop placement, clamping, accuracy labels
//  and notation-clearance coverage.
//

#if os(macOS)
import Testing
import Foundation
import SwiftUI
import DrumNotation
@testable import Virgo

@Suite("Gameplay judgment pop", .serialized)
@MainActor
struct GameplayJudgmentPopTests {
    private let viewport = CGSize(width: 1_024, height: 768)

    private func timelineResult(
        target: RhythmNoteTarget,
        accuracy: TimingAccuracy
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
            hitSongSeconds: 0,
            hitPosition: target.position
        )
    }

    private func makePreparedSheet() async -> (GameplayViewModel, GameplayView) {
        let viewModel = await GameplayViewModelTestSupport.makePreparedViewModel()
        let gameplayView = GameplayView(
            chart: viewModel.chart,
            metronome: viewModel.metronome,
            initialViewModel: viewModel
        )
        viewModel.updateRowWidth(viewport.width)
        return (viewModel, gameplayView)
    }

    private func hostedSheet(_ gameplayView: GameplayView) -> some View {
        GeometryReader { proxy in
            gameplayView.sheetMusicView(
                geometry: proxy,
                colors: .dark,
                cardColor: ToyboxTheme.dark.card
            )
        }
    }

    private func sheetRect(
        of element: HostedAccessibilityElementFrameInfo,
        in window: CGRect
    ) -> CGRect {
        CGRect(
            x: element.frame.minX - window.minX,
            y: window.maxY - element.frame.maxY,
            width: element.frame.width,
            height: element.frame.height
        )
    }

    private func overlappingBeamAndStemInk(
        in engraving: EngravedNotation,
        pillRect: CGRect
    ) -> [CGRect] {
        let beams = engraving.beams.map(\.paintedBounds)
        let stems = engraving.stems.map(\.paintedBounds)
        return (beams + stems).filter {
            $0.maxX > pillRect.minX - 1 && $0.minX < pillRect.maxX + 1
        }
    }

    private struct MixedFixtureSheet {
        let viewModel: GameplayViewModel
        let gameplayView: GameplayView
        let engraving: EngravedNotation
    }

    private func makeMixedFixtureSheet() async throws -> MixedFixtureSheet {
        let rendered = try DrumTabFixtureHarness.render(
            DrumTabFixtureCatalog.mixedEighthSixteenth
        )
        let viewModel = GameplayViewModel(
            chart: rendered.chart,
            metronome: GameplayViewModelTestSupport.makeMetronome()
        )
        await viewModel.loadChartData()
        await viewModel.setupGameplay(loadPersistedSpeed: false)
        viewModel.isPlaying = true
        let target = try #require(viewModel.cachedRhythmNoteTargets.first)
        let gameplayView = GameplayView(
            chart: viewModel.chart,
            metronome: viewModel.metronome,
            initialViewModel: viewModel
        )
        viewModel.updateRowWidth(viewport.width)
        viewModel.recordHit(result: timelineResult(target: target, accuracy: .perfect))
        viewModel.updateContinuousVisualsForTesting(elapsedTime: 0)
        let engraving = try #require(viewModel.cachedEngravedNotation)
        return MixedFixtureSheet(
            viewModel: viewModel,
            gameplayView: gameplayView,
            engraving: engraving
        )
    }

    private func assertPillClearsRowInk(
        _ pop: HostedAccessibilityElementFrameInfo,
        window: CGRect,
        engraving: EngravedNotation,
        playheadX: CGFloat,
        rowIndex: Int
    ) throws {
        let pillRect = sheetRect(of: pop, in: window)
        #expect(pillRect.minY >= -1, "pop escapes the sheet top: \(pillRect)")
        #expect(
            pillRect.maxY <= engraving.contentHeight + 1,
            "pop escapes the sheet content height: \(pillRect)"
        )
        let nextHead = try #require(
            engraving.noteHeads
                .filter { $0.rowIndex == rowIndex && $0.position.x > playheadX + 0.5 }
                .min { $0.position.x < $1.position.x }
        )
        #expect(
            !pillRect.intersects(nextHead.paintedBounds),
            "pop \(pillRect) covers next notehead \(nextHead.paintedBounds)"
        )
        let overlappingInk = overlappingBeamAndStemInk(in: engraving, pillRect: pillRect)
        #expect(!overlappingInk.isEmpty, "fixture must have beam/stem ink under the pop's x-range")
        for ink in overlappingInk {
            #expect(
                !pillRect.insetBy(dx: 0.5, dy: 0.5).intersects(ink),
                "pop \(pillRect) covers beam/stem ink \(ink)"
            )
        }
    }

    @Test("the judgment pop renders its label beside the playhead and clears on reset")
    func judgmentPopRendersBesidePlayhead() async throws {
        try await TestSetup.withTestSetup {
            let (viewModel, gameplayView) = await makePreparedSheet()
            defer { viewModel.cleanup() }
            viewModel.isPlaying = true
            let target = try #require(viewModel.cachedRhythmNoteTargets.first)
            viewModel.recordHit(result: timelineResult(target: target, accuracy: .perfect))
            viewModel.updateContinuousVisualsForTesting(elapsedTime: 0)

            let shown = hostedAccessibilityFramesAndWindow(
                of: hostedSheet(gameplayView),
                viewport: viewport
            )
            let pop = try #require(
                shown.frames.first { $0.identifier == "gameplayJudgment" },
                "no gameplayJudgment: \(shown.frames.map { "\($0.identifier)|\($0.label)" })"
            )
            #expect(pop.label == "Perfect")
            #expect(abs(pop.frame.height - 28) <= 1)
            #expect(pop.frame.width > 28)
            let position = try #require(viewModel.purpleBarPosition)
            let contentWidth = gameplayView.sheetContentWidth(viewModel: viewModel, colors: .dark)
            let expectedLeading = max(
                0,
                min(CGFloat(position.x) + 17, contentWidth - pop.frame.width)
            )
            let leading = pop.frame.minX - shown.windowFrame.minX
            let trailing = pop.frame.maxX - shown.windowFrame.minX
            let popDiagnostics = "leading \(leading), expected \(expectedLeading), "
                + "trailing \(trailing), pop \(pop.frame), window \(shown.windowFrame), "
                + "contentWidth \(contentWidth), position \(position), "
                + "rowWidth \(viewModel.cachedLayoutRowWidth), "
                + "engravingWidth \(viewModel.cachedEngravedNotation?.contentWidth ?? -1)"
            #expect(abs(leading - expectedLeading) <= 2, "\(popDiagnostics)")
            #expect(trailing <= contentWidth + 1.5, "\(popDiagnostics)")
            let sheetTop = shown.windowFrame.maxY - pop.frame.maxY
            #expect(sheetTop >= -1, "pop must stay inside the sheet top; got \(sheetTop)")

            viewModel.resetScoring()
            let cleared = hostedAccessibilityFramesAndWindow(
                of: hostedSheet(gameplayView),
                viewport: viewport
            )
            #expect(!cleared.frames.contains { $0.identifier == "gameplayJudgment" })
        }
    }

    @Test("the judgment pop clamps its trailing edge inside the content width")
    func judgmentPopClampsAtRightEdge() async throws {
        try await TestSetup.withTestSetup {
            let (viewModel, gameplayView) = await makePreparedSheet()
            defer { viewModel.cleanup() }
            viewModel.isPlaying = true
            let target = try #require(viewModel.cachedRhythmNoteTargets.first)
            viewModel.recordHit(result: timelineResult(target: target, accuracy: .perfect))
            viewModel.updateContinuousVisualsForTesting(elapsedTime: 0)
            let position = try #require(viewModel.purpleBarPosition)
            let contentWidth = gameplayView.sheetContentWidth(viewModel: viewModel, colors: .dark)
            viewModel.purpleBarPosition = (x: Double(contentWidth - 6), y: position.y)

            let shown = hostedAccessibilityFramesAndWindow(
                of: hostedSheet(gameplayView),
                viewport: viewport
            )
            let pop = try #require(
                shown.frames.first { $0.identifier == "gameplayJudgment" },
                "no gameplayJudgment after right-edge clamp"
            )
            let leading = pop.frame.minX - shown.windowFrame.minX
            let trailing = pop.frame.maxX - shown.windowFrame.minX
            let expectedLeading = contentWidth - pop.frame.width
            let popDiagnostics = "leading \(leading), trailing \(trailing), "
                + "expectedLeading \(expectedLeading), pop \(pop.frame), "
                + "window \(shown.windowFrame), contentWidth \(contentWidth), "
                + "rowWidth \(viewModel.cachedLayoutRowWidth), "
                + "engravingWidth \(viewModel.cachedEngravedNotation?.contentWidth ?? -1)"
            #expect(
                abs(leading - expectedLeading) <= 2,
                "right-edge pop leading \(leading) != clamped \(expectedLeading); \(popDiagnostics)"
            )
            #expect(
                abs(trailing - contentWidth) <= 2 && trailing <= contentWidth + 1.5,
                "right-edge pop trailing \(trailing) must stay inside \(contentWidth); \(popDiagnostics)"
            )
        }
    }

    @Test(
        "the judgment pop renders every accuracy label",
        arguments: [TimingAccuracy.perfect, .great, .good, .miss]
    )
    func judgmentPopRendersEveryAccuracyLabel(_ accuracy: TimingAccuracy) async throws {
        try await TestSetup.withTestSetup {
            let (viewModel, gameplayView) = await makePreparedSheet()
            defer { viewModel.cleanup() }
            viewModel.isPlaying = true
            let target = try #require(viewModel.cachedRhythmNoteTargets.first)
            viewModel.recordHit(result: timelineResult(target: target, accuracy: accuracy))
            viewModel.updateContinuousVisualsForTesting(elapsedTime: 0)

            let shown = hostedAccessibilityFramesAndWindow(
                of: hostedSheet(gameplayView),
                viewport: viewport
            )
            let pop = try #require(
                shown.frames.first { $0.identifier == "gameplayJudgment" },
                "no gameplayJudgment for \(accuracy.toyboxLabel)"
            )
            #expect(pop.label == accuracy.toyboxLabel)
            #expect(abs(pop.frame.height - 28) <= 1)
        }
    }

    @Test("judgment pop clears the next hi-hat notehead and beam/stem ink")
    func judgmentPopClearsMixedEighthSixteenthInk() async throws {
        try await TestSetup.withTestSetup {
            let fixture = try await makeMixedFixtureSheet()
            defer { fixture.viewModel.cleanup() }
            let shown = hostedAccessibilityFramesAndWindow(
                of: hostedSheet(fixture.gameplayView),
                viewport: viewport
            )
            let pop = try #require(shown.frames.first { $0.identifier == "gameplayJudgment" })
            let playhead = try #require(fixture.viewModel.purpleBarPosition)
            try assertPillClearsRowInk(
                pop,
                window: shown.windowFrame,
                engraving: fixture.engraving,
                playheadX: CGFloat(playhead.x),
                rowIndex: fixture.viewModel.currentRow
            )
        }
    }

    @Test("judgment pop stays vertically stable as the playhead crosses beam boundaries")
    func judgmentPopStaysStableAcrossBeamBoundaries() async throws {
        try await TestSetup.withTestSetup {
            let fixture = try await makeMixedFixtureSheet()
            defer { fixture.viewModel.cleanup() }
            let viewModel = fixture.viewModel
            let engraving = fixture.engraving
            let playhead = try #require(viewModel.purpleBarPosition)
            let row = viewModel.currentRow
            let beam = try #require(
                engraving.beams.min { $0.paintedBounds.minX < $1.paintedBounds.minX }
            )
            let measure = try #require(engraving.measures.first { $0.rowIndex == row })
            let positions: [CGFloat] = [
                measure.xOffset + 20,
                beam.paintedBounds.minX - 12,
                beam.paintedBounds.midX,
                beam.paintedBounds.maxX + 15,
                measure.xOffset + measure.width - 20
            ]
            let rowInk = GameplayJudgmentPopGeometry.rowInkRects(in: engraving, rowIndex: row)
            var stableTop: CGFloat?
            for x in positions {
                viewModel.purpleBarPosition = (x: Double(x), y: playhead.y)
                let shown = hostedAccessibilityFramesAndWindow(
                    of: hostedSheet(fixture.gameplayView),
                    viewport: viewport
                )
                let pop = try #require(
                    shown.frames.first { $0.identifier == "gameplayJudgment" },
                    "no gameplayJudgment at x=\(x)"
                )
                let pillRect = sheetRect(of: pop, in: shown.windowFrame)
                if let stableTop {
                    #expect(
                        abs(pillRect.minY - stableTop) <= 1,
                        "pop jumped at x=\(x): \(stableTop) → \(pillRect.minY)"
                    )
                } else {
                    stableTop = pillRect.minY
                }
                #expect(pillRect.minY >= -1)
                #expect(pillRect.maxY <= engraving.contentHeight + 1)
                for ink in rowInk {
                    #expect(
                        !pillRect.insetBy(dx: 0.5, dy: 0.5).intersects(ink),
                        "pop \(pillRect) covers row ink \(ink) at x=\(x)"
                    )
                }
            }
        }
    }
}

#endif
