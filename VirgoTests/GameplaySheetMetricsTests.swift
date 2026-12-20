//
//  GameplaySheetMetricsTests.swift
//  VirgoTests
//
//  HPA-1018 Step 2 — sheet card metrics, the playhead band helper, and
//  root-level row-width seeding.
//

import Testing
import SwiftUI
import DrumNotation
@testable import Virgo

@MainActor
@Suite("Gameplay sheet metrics and playhead band", .serialized)
struct GameplaySheetMetricsTests {
    @Test("row width subtracts root and card paddings")
    func rowWidthMatchesBoardWidth() {
        #expect(GameplaySheetMetrics.rowWidth(containerWidth: 1280) == 1158)
        #expect(GameplaySheetMetrics.rowWidth(containerWidth: 1024) == 902)
    }

    @Test("playhead band spans the measure and padded row bounds")
    func playheadBandMatchesEngraving() async throws {
        try await TestSetup.withTestSetup {
            let rendered = try DrumTabFixtureHarness.render(
                DrumTabFixtureCatalog.multiRowStableWidths
            )
            let viewModel = GameplayViewModel(
                chart: rendered.chart,
                metronome: GameplayViewModelTestHarness.createTestMetronome()
            )
            await viewModel.loadChartData()
            await viewModel.setupGameplay(loadPersistedSpeed: false)
            defer { viewModel.cleanup() }
            viewModel.updateRowWidth(1_024)

            let engraving = try #require(viewModel.cachedEngravedNotation)
            let measuresByIndex = viewModel.cachedNotationMeasuresByIndex
            try #require(!engraving.measures.isEmpty)

            for measure in engraving.measures {
                let row = try #require(engraving.row(at: measure.rowIndex))
                let band = try #require(GameplayPlayheadBand.rect(
                    engraving: engraving,
                    measuresByIndex: measuresByIndex,
                    measureIndex: measure.index
                ))
                #expect(band.minX == measure.xOffset)
                #expect(band.width == measure.width)
                #expect(band.minY < row.paintedBounds.minY)
                #expect(band.maxY > row.paintedBounds.maxY)
                #expect(abs(band.minY - (row.paintedBounds.minY - 8)) < 0.001)
                #expect(abs(band.maxY - (row.paintedBounds.maxY + 8)) < 0.001)
            }
            assertMissingBandCases(
                engraving: engraving,
                measuresByIndex: measuresByIndex
            )
        }
    }

    @Test("judgment pop geometry clears row ink and stays inside sheet bounds")
    func judgmentPopGeometryClearsInkAndStaysInBounds() throws {
        let rendered = try DrumTabFixtureHarness.render(
            DrumTabFixtureCatalog.mixedEighthSixteenth
        )
        let engraving = rendered.engraved
        let head = try #require(
            engraving.noteHeads.min { $0.position.x < $1.position.x }
        )
        let pillSize = CGSize(width: 76, height: 28)
        let top = GameplayJudgmentPopGeometry.topY(
            GameplayJudgmentPopGeometry.PlacementInput(
                pillSize: pillSize,
                fallbackStaffTop: 92,
                engraving: engraving,
                rowIndex: head.rowIndex
            )
        )
        let leading = GameplayJudgmentPopGeometry.leadingX(
            playheadX: head.position.x,
            pillWidth: pillSize.width,
            contentWidth: engraving.contentWidth
        )
        let pill = CGRect(x: leading, y: top, width: pillSize.width, height: pillSize.height)
        #expect(pill.minY >= -0.001)
        #expect(pill.maxY <= engraving.contentHeight + 0.001)
        let ink = GameplayJudgmentPopGeometry.rowInkRects(in: engraving, rowIndex: head.rowIndex)
        #expect(!ink.isEmpty)
        for rect in ink {
            #expect(!rect.intersects(pill), "pill \(pill) intersects row ink \(rect)")
        }

        let legacyTop = GameplayJudgmentPopGeometry.topY(
            GameplayJudgmentPopGeometry.PlacementInput(
                pillSize: pillSize,
                fallbackStaffTop: 110,
                engraving: nil,
                rowIndex: 0
            )
        )
        #expect(legacyTop == 110 - 28 - GameplayJudgmentPopGeometry.inkGap)
        #expect(
            GameplayJudgmentPopGeometry.leadingX(playheadX: 880, pillWidth: 76, contentWidth: 900)
                == 824
        )
    }

    private func assertMissingBandCases(
        engraving: EngravedNotation,
        measuresByIndex: [Int: EngravedMeasure]
    ) {
        let first = engraving.measures[0]
        let missingMeasure = (engraving.measures.map(\.index).max() ?? 0) + 1
        #expect(GameplayPlayheadBand.rect(
            engraving: engraving,
            measuresByIndex: measuresByIndex,
            measureIndex: missingMeasure
        ) == nil)
        #expect(GameplayPlayheadBand.rect(
            engraving: nil,
            measuresByIndex: measuresByIndex,
            measureIndex: first.index
        ) == nil)
        let missingRow = EngravedMeasure(
            index: first.index,
            rowIndex: engraving.rows.count + 1,
            xOffset: first.xOffset,
            width: first.width,
            startTick: first.startTick,
            durationTicks: first.durationTicks,
            meter: first.meter
        )
        #expect(GameplayPlayheadBand.rect(
            engraving: engraving,
            measuresByIndex: [first.index: missingRow],
            measureIndex: first.index
        ) == nil)
    }

    #if os(macOS)
    @Test("the gameplay root card seeds the sheet at the board row width")
    func rootCardRowWidth() async throws {
        try await TestSetup.withTestSetup {
            let viewModel = await GameplayViewModelTestSupport.makePreparedViewModel()
            defer { viewModel.cleanup() }
            let view = GameplayView(
                chart: viewModel.chart,
                metronome: viewModel.metronome,
                initialViewModel: viewModel
            )
            .environmentObject(viewModel.practiceSettings)

            let mounted = SwiftUITestUtilities.assertViewWithEnvironment(
                view,
                size: CGSize(width: 1_280, height: 832)
            )
            await SwiftUITestUtilities.waitForRenderStabilization(in: mounted)

            #expect(viewModel.cachedLayoutRowWidth == 1158)
        }
    }

    /// The card's accessibility frame is its inner sheet content: 61pt from
    /// each window edge (28pt root padding + 33pt card padding) and 1158pt
    /// wide at 1280 — the horizontal inset is applied once, at the root.
    @Test("the root applies the board horizontal inset once around the sheet content")
    func rootCardHorizontalInsetMatchesBoard() async throws {
        try await TestSetup.withTestSetup {
            let viewModel = await GameplayViewModelTestSupport.makePreparedViewModel()
            defer { viewModel.cleanup() }
            let view = GameplayView(
                chart: viewModel.chart,
                metronome: viewModel.metronome,
                initialViewModel: viewModel
            )
            .environmentObject(viewModel.practiceSettings)

            let result = hostedAccessibilityFramesAndWindow(
                of: view,
                viewport: CGSize(width: 1_280, height: 832)
            )
            let card = try #require(
                result.frames.first { $0.identifier == "gameplaySheetCard" }?.frame,
                "no gameplaySheetCard frame: \(result.frames.map(\.identifier))"
            )
            let cardDiagnostics = "card \(card), window \(result.windowFrame), "
                + "rowWidth \(viewModel.cachedLayoutRowWidth), "
                + "engravingWidth \(viewModel.cachedEngravedNotation?.contentWidth ?? -1), "
                + "screen \(NSScreen.main?.frame ?? .zero), "
                + "visible \(NSScreen.main?.visibleFrame ?? .zero)"
            #expect(abs((card.minX - result.windowFrame.minX) - 61) <= 1, "\(cardDiagnostics)")
            #expect(abs((result.windowFrame.maxX - card.maxX) - 61) <= 1, "\(cardDiagnostics)")
            #expect(abs(card.width - 1_158) <= 2, "\(cardDiagnostics)")
        }
    }
    #endif
}
