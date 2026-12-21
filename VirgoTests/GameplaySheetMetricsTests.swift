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

    @Test("install caches per-row ink matching the reference scan")
    func installCachesRowInkRects() async throws {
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
            let engraving = try #require(viewModel.cachedEngravedNotation)
            let cached = viewModel.cachedNotationRowInkRectsByRow
            #expect(!cached.isEmpty)
            for row in engraving.rows {
                #expect(
                    cached[row.index] == GameplayJudgmentPopGeometry.rowInkRects(
                        in: engraving,
                        rowIndex: row.index
                    ),
                    "cached row \(row.index) ink differs from reference scan"
                )
            }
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
        let ink = GameplayJudgmentPopGeometry.rowInkRects(in: engraving, rowIndex: head.rowIndex)
        let top = GameplayJudgmentPopGeometry.topY(
            GameplayJudgmentPopGeometry.PlacementInput(
                pillSize: pillSize,
                fallbackStaffTop: 92,
                contentHeight: engraving.contentHeight,
                rowInkRects: ink,
                visibleVerticalRange: nil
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
        #expect(!ink.isEmpty)
        for rect in ink {
            #expect(!rect.intersects(pill), "pill \(pill) intersects row ink \(rect)")
        }

        let legacyTop = GameplayJudgmentPopGeometry.topY(
            GameplayJudgmentPopGeometry.PlacementInput(
                pillSize: pillSize,
                fallbackStaffTop: 110,
                contentHeight: nil,
                rowInkRects: [],
                visibleVerticalRange: nil
            )
        )
        #expect(legacyTop == 110 - 28 - GameplayJudgmentPopGeometry.inkGap)
        #expect(
            GameplayJudgmentPopGeometry.leadingX(playheadX: 880, pillWidth: 76, contentWidth: 900)
                == 824
        )
    }

    @Test("judgment pop keeps content-width clamping without scroll tracking")
    func judgmentPopKeepsContentWidthClampingWithoutScrollTracking() throws {
        let untrackedRange: ClosedRange<CGFloat>? = GameplayJudgmentPopGeometry.visibleHorizontalRange(
            contentWidth: 900,
            viewportWidth: 270,
            horizontalScrollOffset: nil
        )
        #expect(untrackedRange == nil)
        #expect(
            GameplayJudgmentPopGeometry.leadingX(
                playheadX: 650,
                pillWidth: 76,
                contentWidth: 900,
                visibleHorizontalRange: untrackedRange
            ) == 667
        )
        let trackedRange = try #require(GameplayJudgmentPopGeometry.visibleHorizontalRange(
            contentWidth: 900,
            viewportWidth: 270,
            horizontalScrollOffset: 500
        ))
        #expect(trackedRange == 500...770)
    }

    @Test("judgment pop rejects vertically offscreen slots when scroll tracking is available")
    func judgmentPopUsesVisibleVerticalRange() throws {
        let rowInkRects = [
            CGRect(x: 0, y: 8, width: 20, height: 20),
            CGRect(x: 0, y: 100, width: 20, height: 172)
        ]
        let visibleRange = try #require(GameplayJudgmentPopGeometry.visibleVerticalRange(
            contentHeight: 500,
            viewportHeight: 289,
            verticalScrollOffset: 0
        ))
        #expect(visibleRange == 0...289)

        func pillTop(in range: ClosedRange<CGFloat>?) -> CGFloat {
            GameplayJudgmentPopGeometry.topY(
                GameplayJudgmentPopGeometry.PlacementInput(
                    pillSize: CGSize(width: 76, height: 28),
                    fallbackStaffTop: 100,
                    contentHeight: 500,
                    rowInkRects: rowInkRects,
                    visibleVerticalRange: range
                )
            )
        }

        // Untracked placement keeps the old below-ink slot at y 276, which the
        // 0...289 viewport cannot contain. Tracking rejects it and uses the
        // first clear visible gap at y 32.
        #expect(pillTop(in: nil) == 276)
        #expect(pillTop(in: visibleRange) == 32)

        let scrolledRange = try #require(GameplayJudgmentPopGeometry.visibleVerticalRange(
            contentHeight: 500,
            viewportHeight: 289,
            verticalScrollOffset: 300
        ))
        #expect(scrolledRange == 300...500)
        #expect(pillTop(in: scrolledRange) == 300)
        #expect(GameplayJudgmentPopGeometry.visibleVerticalRange(
            contentHeight: 500,
            viewportHeight: 289,
            verticalScrollOffset: nil
        ) == nil)
    }

    @Test("judgment pop uses a horizontal ink gap when the playhead slot is blocked")
    func judgmentPopUsesHorizontalFallbackGap() {
        let pillSize = CGSize(width: 58.5, height: 28)
        let rowInk = [
            CGRect(x: 0, y: 99.5, width: 900, height: 81),
            CGRect(x: 288, y: 14, width: 32, height: 286)
        ]
        let origin = GameplayJudgmentPopGeometry.origin(
            playheadX: 298,
            contentWidth: 900,
            visibleHorizontalRange: 0...900,
            verticalInput: GameplayJudgmentPopGeometry.PlacementInput(
                pillSize: pillSize,
                fallbackStaffTop: 99.5,
                contentHeight: 500,
                rowInkRects: rowInk,
                visibleVerticalRange: 0...231
            )
        )

        #expect(abs(origin.x - 324) < 0.001)
        #expect(abs(origin.y - 67.5) < 0.001)
        let pill = CGRect(x: origin.x, y: origin.y, width: pillSize.width, height: pillSize.height)
        let clearance = pill.insetBy(
            dx: -GameplayJudgmentPopGeometry.inkGap,
            dy: -GameplayJudgmentPopGeometry.inkGap
        )
        for rect in rowInk {
            #expect(!rect.intersects(clearance), "pill clearance \(clearance) intersects row ink \(rect)")
        }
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
            #expect(abs((card.minX - result.windowFrame.minX) - 61) <= 1)
            #expect(abs((result.windowFrame.maxX - card.maxX) - 61) <= 1)
            #expect(abs(card.width - 1_158) <= 2)
        }
    }
    #endif
}
