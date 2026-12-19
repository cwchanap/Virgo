//
//  GameplaySheetMusicSmokeTests.swift
//  VirgoTests
//
//  HPA-166 Task 9 — production-mounted smoke evidence over real DTX
//  fixtures at controlled widths, and package↔mounted agreement for rows,
//  measure bars, controls, and the playhead.
//

import Testing
import SwiftUI
import Foundation
import DrumNotation
@testable import Virgo

#if os(macOS)
/// Counts pixels whose channels differ between two rasters — the mounting
/// differential: the production sheet paints over an opaque stage
/// background, so "ink" is "pixels the engraving changed". Shared by
/// `GameplaySheetMusicMountingTests` and the per-family smoke below.
func changedPixelCount(between lhs: RasterBitmap, and rhs: RasterBitmap) -> Int {
    guard lhs.pixelCount == rhs.pixelCount else { return .max }
    return (0..<lhs.pixelCount).count { index in
        let first = lhs.pixel(at: index)
        let second = rhs.pixel(at: index)
        return first.red != second.red || first.green != second.green
            || first.blue != second.blue || first.alpha != second.alpha
    }
}

/// One primitive family a smoke case strips from the installed engraving.
/// Each family's ink only reaches the raster through `DrumNotationView`,
/// so an identical raster proves that layer is not mounted (or the family
/// never paints). `.furniture` clears `rows` — staff lines, clef and meter
/// all hang off the row staff frame; bar descriptors have their own case,
/// but they resolve that frame through `rows`, so the furniture comparison
/// strips bars from both legs to keep the differential attributable.
enum MountedPrimitiveFamily: String, Sendable {
    case noteHeads, rests, stems, beams, flags, rhythmDots, controls, measureBars, furniture
}

/// One mounted smoke case: a real-DTX fixture, the primitive family to
/// strip, and the viewport width the hosted sheet engraves at.
enum MountedSmokeCase: String, CaseIterable, Sendable {
    /// Dense multi-row fixture at the 900pt-floor viewport.
    case denseHeads, denseBeams, denseStems, denseRests, denseBars, denseFurniture
    /// Same dense fixture at the wrap-changing wide width.
    case denseHeadsWideWrap, denseBeamsWideWrap
    /// Sparse high-resolution fixture: isolated flags and a rhythm dot.
    case sparseFlags, sparseRhythmDots
    /// Stop/choke/damp marks on the real control fixture.
    case controlMarks

    var fixture: DrumTabFixture {
        switch self {
        case .denseHeads, .denseBeams, .denseStems, .denseRests,
             .denseBars, .denseFurniture, .denseHeadsWideWrap, .denseBeamsWideWrap:
            return DrumTabFixtureCatalog.multiRowStableWidths
        case .sparseFlags, .sparseRhythmDots:
            return DrumTabFixtureCatalog.isolatedFlaggedNotes
        case .controlMarks:
            return DrumTabFixtureCatalog.stopChokeDamp
        }
    }

    var family: MountedPrimitiveFamily {
        switch self {
        case .denseHeads, .denseHeadsWideWrap: return .noteHeads
        case .denseBeams, .denseBeamsWideWrap: return .beams
        case .denseStems: return .stems
        case .denseRests: return .rests
        case .denseBars: return .measureBars
        case .denseFurniture: return .furniture
        case .sparseFlags: return .flags
        case .sparseRhythmDots: return .rhythmDots
        case .controlMarks: return .controls
        }
    }

    /// The hosted sheet's own `onAppear` reports the viewport width as the
    /// row width, so engraving at the wrap-changing width means hosting at
    /// that width. `GameplayLayout.maxRowWidth` (900) is the floor.
    var viewportWidth: CGFloat {
        switch self {
        case .denseHeadsWideWrap, .denseBeamsWideWrap: return 2_400
        default: return 1_024
        }
    }

    /// True when the case must verify the wide width actually repacked the
    /// dense fixture onto fewer rows before rasterizing — otherwise the
    /// "wrap-changed" evidence would be accidental.
    var expectsWrapChange: Bool {
        switch self {
        case .denseHeadsWideWrap, .denseBeamsWideWrap: return true
        default: return false
        }
    }
}

/// One controlled-width agreement scenario: a real-DTX fixture run through
/// the production preparation route at the 900pt floor and at a practical
/// wider width.
struct MountedWidthScenario: Sendable {
    let name: String
    let fixture: DrumTabFixture
    let expectControls: Bool
    /// Only the dense multi-row fixture is required to wrap onto fewer rows
    /// at the wide width; the sparse/control fixtures exercise the
    /// re-engrave path with agreement asserted either way.
    let expectFewerRowsAtWideWidth: Bool
}

/// Mounted smoke over the real production hierarchy. The rasterized view is
/// the same `GameplayView.sheetMusicView(geometry:)` branch `body` calls —
/// `ScrollView` → `GameplayStaticNotationView` → `GameplayStaticNotationLayers`
/// → `DrumNotationView` — so a family that stops reaching the raster fails
/// here even when every layout-level test stays green.
@Suite("Gameplay sheet music smoke", .serialized)
@MainActor
struct GameplaySheetMusicSmokeTests {
    /// Per-family mounted differential on real DTX fixtures: strip exactly
    /// one primitive family from the installed engraving and require the
    /// production sheet raster to change. Covers head/stem attachment,
    /// beam ink, flags, dots, rests, control marks, bars, and row furniture
    /// (staff lines + clef + meter) across dense, sparse, control-bearing,
    /// and wrap-changed examples.
    @Test(
        "sheetMusicView paints each package primitive family",
        arguments: MountedSmokeCase.allCases, [ColorScheme.light, .dark]
    )
    func sheetMusicViewPaintsPrimitiveFamilies(
        _ scenario: MountedSmokeCase,
        _ scheme: ColorScheme
    ) async throws {
        try await TestSetup.withTestSetup {
            let rendered = try DrumTabFixtureHarness.render(scenario.fixture)
            let viewModel = GameplayViewModel(
                chart: rendered.chart,
                metronome: GameplayViewModelTestHarness.createTestMetronome()
            )
            await viewModel.loadChartData()
            await viewModel.setupGameplay(loadPersistedSpeed: false)
            defer { viewModel.cleanup() }

            let size = CGSize(width: scenario.viewportWidth, height: 768)
            try installAtScenarioWidth(viewModel: viewModel, scenario: scenario)

            let engraving = try #require(viewModel.cachedEngravedNotation)
            try #require(
                scenario.primitiveCount(in: engraving) > 0,
                "fixture must render \(scenario.family.rawValue) for the differential to be non-vacuous"
            )
            let presentation = viewModel.notationPresentation
                ?? GameplayNotationPresentation(annotations: .empty, accessibilityLabels: [:])
            let gameplayView = GameplayView(
                chart: viewModel.chart,
                metronome: viewModel.metronome,
                initialViewModel: viewModel
            )

            let colors = GameplayNotationColors.resolve(scheme)
            let pair = scenario.comparisonPair(in: engraving)
            viewModel.installPreparedNotation(.ready(pair.baseline, presentation))
            let headful = try rasterizeSmokeSheet(gameplayView, colors: colors, scheme: scheme, size: size)
            viewModel.installPreparedNotation(.ready(pair.stripped, presentation))
            let stripped = try rasterizeSmokeSheet(gameplayView, colors: colors, scheme: scheme, size: size)

            #expect(
                changedPixelCount(between: headful, and: stripped) > 0,
                """
                \(scenario.rawValue): sheet rasterized identically without \
                \(scenario.family.rawValue) — that package layer is not mounted in production
                """
            )
        }
    }

    /// Pins the engraving to the scenario's viewport width. Wrap-change
    /// cases measure the repack (narrow first, then wide) so the
    /// differential is never vacuous; the others match the width the
    /// sheet's `onAppear` reports so the first raster cannot trigger a
    /// re-engrave mid-differential.
    private func installAtScenarioWidth(
        viewModel: GameplayViewModel,
        scenario: MountedSmokeCase
    ) throws {
        if scenario.expectsWrapChange {
            viewModel.updateRowWidth(1_024)
            let narrowRows = try #require(viewModel.cachedEngravedNotation).rows.count
            viewModel.updateRowWidth(scenario.viewportWidth)
            let wideRows = try #require(viewModel.cachedEngravedNotation).rows.count
            try #require(
                wideRows < narrowRows,
                "2400pt must repack the dense fixture onto fewer rows (\(wideRows) !< \(narrowRows))"
            )
        } else {
            viewModel.updateRowWidth(scenario.viewportWidth)
        }
    }

    /// The playhead bar mounts inside the sheet's `ScrollView` ZStack, so
    /// driving a note target must change the mounted raster — not just the
    /// view-model position the alignment tests assert.
    @Test(
        "sheetMusicView mounts the playhead bar",
        arguments: [ColorScheme.light, .dark]
    )
    func sheetMusicViewMountsPlayheadBar(_ scheme: ColorScheme) async throws {
        try await TestSetup.withTestSetup {
            let rendered = try DrumTabFixtureHarness.render(DrumTabFixtureCatalog.multiRowStableWidths)
            let viewModel = GameplayViewModel(
                chart: rendered.chart,
                metronome: GameplayViewModelTestHarness.createTestMetronome()
            )
            await viewModel.loadChartData()
            await viewModel.setupGameplay(loadPersistedSpeed: false)
            defer { viewModel.cleanup() }

            let size = CGSize(width: 1_024, height: 768)
            viewModel.updateRowWidth(size.width)
            let engraved = try #require(viewModel.cachedEngravedNotation)

            // The bar only changes the raster when it lands inside the
            // viewport: pick the latest-tick target on row 0.
            let rowZeroMeasures = Set(
                engraved.measures.filter { $0.rowIndex == 0 }.map(\.index)
            )
            let target = try #require(
                viewModel.cachedRhythmNoteTargets
                    .filter { rowZeroMeasures.contains($0.position.measureIndex) }
                    .max { $0.position.localTick < $1.position.localTick }
            )

            let gameplayView = GameplayView(
                chart: viewModel.chart,
                metronome: viewModel.metronome,
                initialViewModel: viewModel
            )
            let colors = GameplayNotationColors.resolve(scheme)
            let idle = try rasterizeSmokeSheet(gameplayView, colors: colors, scheme: scheme, size: size)
            viewModel.isPlaying = true
            viewModel.updateContinuousVisualsForTesting(elapsedTime: target.targetSecondsAtOneX)
            // Earlier row-0 notes auto-miss on this tick; clear the judgment pop
            // so this probe isolates the wash and playhead mark.
            viewModel.clearJudgment()
            let playing = try rasterizeSmokeSheet(gameplayView, colors: colors, scheme: scheme, size: size)
            try assertPlayheadProbe(
                idle: idle,
                playing: playing,
                viewModel: viewModel,
                scheme: scheme
            )
        }
    }

    /// Consolidated from GameplayNotationCoverageAdditionsTests: the legacy
    /// `GameplayBarLinesView` fallback branch (no renderable content) has no
    /// raster owner elsewhere.
    @Test("static sheet music renders legacy bar lines when layout has no renderable content")
    func staticSheetMusicRendersLegacyBarLinesForNonRenderableLayout() async throws {
        try await TestSetup.withTestSetup {
            let chart = GameplayViewModelTestHarness.createTestChart(noteCount: 8, measuresCount: 2)
            let viewModel = GameplayViewModel(
                chart: chart,
                metronome: GameplayViewModelTestHarness.createTestMetronome()
            )
            await viewModel.loadChartData()
            await viewModel.setupGameplay(loadPersistedSpeed: false)
            defer { viewModel.cleanup() }

            // Clear the install so hasRenderableContent is false, but
            // cachedMeasurePositions remains populated from the prior setup.
            viewModel.clearNotationInstallation()
            #expect(!viewModel.cachedNotationHasRenderableContent)
            #expect(!viewModel.cachedMeasurePositions.isEmpty)

            let view = GameplayView(chart: chart, metronome: viewModel.metronome)

            // Rendering the static layers with hasRenderableContent=false
            // exercises the legacy bar-line branch in GameplayBarLinesView.
            SwiftUITestUtilities.assertViewWithEnvironment(
                view.staticSheetMusicContent(viewModel: viewModel, colors: .dark),
                size: CGSize(width: 1280, height: 900)
            )
        }
    }

    // MARK: - Consolidated from GameplayRenderCoverageTests

    /// With an engraving installed, `DrumNotationView` paints the staff
    /// lines as part of the package sheet — the rasterized static layers
    /// must show real ink across the staff band. The same probe on the
    /// fallback `StaffLinesBackgroundView` (the layer mounted when nothing
    /// is engraved) proves its width parameter still drives staff-line ink
    /// (subsumer of the deleted custom-width mount-only variant).
    @Test("GameplayView renders staff lines from the static notation input")
    func staticNotationChildRendersStaffLines() async throws {
        try await TestSetup.withTestSetup {
            let vm = await GameplayViewModelTestSupport.makePreparedViewModel()
            defer { vm.cleanup() }
            let gameplayView = GameplayView(chart: vm.chart, metronome: vm.metronome, initialViewModel: vm)
            let input = gameplayView.staticNotationInput(viewModel: vm, colors: .dark)
            #expect(input.hasRenderableContent)
            // The package sheet width is the engraving's declared content
            // extent (widest row's right edge or painted ink) — it is not
            // floored at the row-width budget like the legacy layout was.
            let engraving = try #require(input.engraving)
            #expect(input.contentWidth == engraving.contentWidth)
            #expect(input.contentWidth >= engraving.paintedBounds.maxX)

            #if os(macOS)
            let size = CGSize(width: 1_280, height: 900)
            let positions = gameplayView.sheetMeasurePositions(viewModel: vm, colors: .dark)
            try #require(!positions.isEmpty, "fixture must produce measure positions for the probe")

            // The mounted static layers (engraved path: DrumNotationView)
            // must paint ink — an unmounted renderer rasterizes empty.
            let mountedInk = try rasterizeView(
                gameplayView.staticSheetMusicContent(viewModel: vm, colors: .dark),
                size: size
            ).count { $0.alpha > 20 }
            #expect(
                mountedInk > 0,
                "The static notation layers painted no ink — the notation layer is not mounted"
            )

            // Fallback furniture layer: wider width must paint wider staff
            // lines — proves the width parameter is still wired.
            @MainActor func fallbackStaffLineInk(width: CGFloat) throws -> Int {
                try rasterizeView(
                    StaffLinesBackgroundView(
                        measurePositions: positions,
                        width: width,
                        colors: .dark
                    ),
                    size: size
                ).count { $0.alpha > 20 }
            }
            let inkAtContentWidth = try fallbackStaffLineInk(width: input.contentWidth)
            let inkAtWiderWidth = try fallbackStaffLineInk(width: input.contentWidth + 200)
            #expect(
                inkAtWiderWidth > inkAtContentWidth,
                "Widening the staff-line width painted no extra ink — the fallback layer ignores width"
            )
            #endif

            SwiftUITestUtilities.assertViewWithEnvironment(
                gameplayView.environmentObject(vm.practiceSettings),
                size: CGSize(width: 1280, height: 900)
            )
        }
    }

    /// Creates a `StaffLinesBackgroundView` whose `measurePositions` span multiple rows,
    /// ensuring the `ForEach(rows, …)` iteration in `body` visits more than one row.
    @Test("StaffLinesBackgroundView renders staff lines across multiple rows")
    func staffLinesBackgroundViewMultipleRows() async throws {
        try await TestSetup.withTestSetup {
            // 4 four-four measures wraps at measure index 3 → rows 0 and 1 are present.
            let positions = GameplayLayout.calculateMeasurePositions(
                totalMeasures: 4, timeSignature: .fourFour
            )
            let rows = Set(positions.map { $0.row })
            #expect(rows.count >= 2, "Fixture must produce at least 2 rows")

            let view = StaffLinesBackgroundView(measurePositions: positions, colors: .dark)
            SwiftUITestUtilities.assertViewWithEnvironment(
                view,
                size: CGSize(width: 1280, height: 900)
            )
        }
    }

    /// Controlled-width agreement: at the 900pt floor and at a width that
    /// changes the dense fixture's wrapping, the mounted surface (row
    /// anchors, measure positions, content extents, measure→row cache) and
    /// the package layout (rows, bars, controls) must agree, and the live
    /// playhead must resolve through the installed engraving's own
    /// formatter lookup.
    @Test("mounted surface agrees with the package layout across widths", arguments: [
        MountedWidthScenario(
            name: "dense multi-row",
            fixture: DrumTabFixtureCatalog.multiRowStableWidths,
            expectControls: false,
            expectFewerRowsAtWideWidth: true
        ),
        MountedWidthScenario(
            name: "sparse high-resolution",
            fixture: DrumTabFixtureCatalog.isolatedFlaggedNotes,
            expectControls: false,
            expectFewerRowsAtWideWidth: false
        ),
        MountedWidthScenario(
            name: "control-bearing",
            fixture: DrumTabFixtureCatalog.stopChokeDamp,
            expectControls: true,
            expectFewerRowsAtWideWidth: false
        )
    ])
    func mountedSurfaceAgreesWithPackageAcrossWidths(_ scenario: MountedWidthScenario) async throws {
        try await TestSetup.withTestSetup {
            let rendered = try DrumTabFixtureHarness.render(scenario.fixture)
            let viewModel = GameplayViewModel(
                chart: rendered.chart,
                metronome: GameplayViewModelTestHarness.createTestMetronome()
            )
            await viewModel.loadChartData()
            await viewModel.setupGameplay(loadPersistedSpeed: false)
            defer { viewModel.cleanup() }

            let gameplayView = GameplayView(
                chart: viewModel.chart,
                metronome: viewModel.metronome,
                initialViewModel: viewModel
            )

            // 900pt floor: the practical narrow width.
            viewModel.updateRowWidth(GameplayLayout.maxRowWidth)
            try assertMountedInputAgreement(
                viewModel: viewModel,
                gameplayView: gameplayView,
                expectedRowWidth: GameplayLayout.maxRowWidth,
                resolvedInput: rendered.resolvedInput,
                expectControls: scenario.expectControls
            )
            try assertPlayheadAgreement(viewModel: viewModel)
            let narrowRowCount = try #require(viewModel.cachedEngravedNotation).rows.count

            // 2400pt: beyond the dense fixture's wrap boundaries.
            viewModel.updateRowWidth(2_400)
            try assertMountedInputAgreement(
                viewModel: viewModel,
                gameplayView: gameplayView,
                expectedRowWidth: 2_400,
                resolvedInput: rendered.resolvedInput,
                expectControls: scenario.expectControls
            )
            try assertPlayheadAgreement(viewModel: viewModel)
            let wideRowCount = try #require(viewModel.cachedEngravedNotation).rows.count
            if scenario.expectFewerRowsAtWideWidth {
                #expect(
                    wideRowCount < narrowRowCount,
                    "\(scenario.name): 2400pt must rewrap (\(wideRowCount) !< \(narrowRowCount))"
                )
            }
        }
    }

    /// Asserts every mounted surface derived from the installed engraving
    /// agrees with the engraving itself: row anchors, measure positions and
    /// content extents on `staticNotationInput`, the autoscroll
    /// measure→row cache, measure-bar bounds, control column anchors, and
    /// representative VoiceOver labels on the mounted presentation.
    private func assertMountedInputAgreement(
        viewModel: GameplayViewModel,
        gameplayView: GameplayView,
        expectedRowWidth: CGFloat,
        resolvedInput: ResolvedNotationInput,
        expectControls: Bool
    ) throws {
        let engraved = try #require(viewModel.cachedEngravedNotation)
        #expect(engraved.style.formatting.availableRowWidth == expectedRowWidth)

        let input = gameplayView.staticNotationInput(viewModel: viewModel, colors: .dark)
        #expect(input.usesEngravedNotation)
        #expect(input.rowCount == engraved.rows.count)
        #expect(input.contentWidth == engraved.contentWidth)
        #expect(input.contentHeight == engraved.contentHeight)

        // Mounted scroll anchors are per-row tops: each row's band top is
        // the ceiling, pulled higher only for that row's own overhanging
        // ink — `scrollTo(anchor: .top)` clips anything above the anchor,
        // so `row_i`'s top must never sit below its row's furniture floor.
        let tops = input.rowAnchorTops
        #expect(tops.count == engraved.rows.count)
        for (top, row) in zip(tops, engraved.rows) {
            let bandTop = max(0, row.staffCenterY - engraved.style.rowHeight / 2)
            #expect(top >= 0 && top <= bandTop)
            #expect(top <= row.paintedBounds.minY)
        }

        // The scroll canvas must reach one viewport below the deepest row
        // anchor — `scrollTo(anchor: .top)` clamps at canvas − viewport, so
        // anything shorter leaves the final row short of the top edge.
        #expect(input.lastRowAnchorTop == tops.max())
        #expect(input.scrollContentHeight(viewportHeight: 768)
            >= input.lastRowAnchorTop + 768)
        #expect(input.scrollContentHeight(viewportHeight: 768) >= input.contentHeight)

        // Mounted measure positions and the autoscroll measure→row cache
        // both agree with the engraved measure placement.
        let positions = input.measurePositions
        #expect(positions.count == engraved.measures.count)
        for (position, measure) in zip(positions, engraved.measures) {
            #expect(position.measureIndex == measure.index)
            #expect(position.row == measure.rowIndex)
            #expect(position.xOffset == measure.xOffset)
            #expect(viewModel.cachedMeasureRowMap[measure.index] == measure.rowIndex)
        }

        try assertInkAndLabelsAgreement(
            engraved: engraved,
            resolvedInput: resolvedInput,
            presentation: input.presentation,
            expectControls: expectControls
        )
    }

    /// Bars sit on their measure's row at a measure boundary; controls
    /// anchor the logical column at their resolved onset tick (checked
    /// against the installed engraving's embedded formatter); and the
    /// mounted presentation carries the app-localized VoiceOver map
    /// unchanged — representative ink must have a label.
    private func assertInkAndLabelsAgreement(
        engraved: EngravedNotation,
        resolvedInput: ResolvedNotationInput,
        presentation: GameplayNotationPresentation?,
        expectControls: Bool
    ) throws {
        for bar in engraved.measureBars {
            let measure = try #require(engraved.measures.first { $0.index == bar.measureIndex })
            #expect(bar.rowIndex == measure.rowIndex)
            #expect(
                bar.x == measure.xOffset || bar.x == measure.xOffset + measure.width,
                "bar for measure \(bar.measureIndex) x \(bar.x) sits off the measure bounds"
            )
        }
        #expect(engraved.measureBars.last?.isFinal == true)

        for control in engraved.controls {
            let resolved = try #require(
                resolvedInput.controls.first { $0.id == control.controlID }
            )
            let column = try #require(
                engraved.formatted.position(
                    measureIndex: resolved.position.measureIndex,
                    localTick: Double(resolved.position.localTick)
                )
            )
            #expect(abs(control.position.x - column.x) < 0.001)
        }
        if expectControls {
            #expect(!engraved.controls.isEmpty)
        }

        let labels = try #require(presentation).accessibilityLabels
        #expect(!labels.isEmpty)
        for head in engraved.noteHeads.prefix(3) {
            #expect(labels[.note(head.noteID)] != nil)
        }
        for control in engraved.controls {
            #expect(labels[.control(control.controlID)] != nil)
        }
    }

    @Test("Gameplay sheet sizing uses renderable notation and reserves legacy fallback for malformed empty layout")
    // swiftlint:disable:next function_body_length
    func testGameplaySheetSizingUsesRenderableNotation() async throws {
        try await TestSetup.withTestSetup {
            let emptyViewModel = GameplayViewModelTestSupport.makeViewModel(
                chart: Chart(difficulty: .medium),
                noteCount: 0
            )
            defer { emptyViewModel.cleanup() }
            await emptyViewModel.loadChartData()
            await emptyViewModel.setupGameplay()

            let gameplayView = GameplayView(chart: emptyViewModel.chart, metronome: emptyViewModel.metronome)
            #expect(gameplayView.usesEngravedNotation(viewModel: emptyViewModel, colors: .dark))
            #expect(emptyViewModel.cachedNotationHasRenderableContent)
            #expect(!emptyViewModel.cachedNotationHasPlayableContent)
            let emptyEngraving = try #require(emptyViewModel.cachedEngravedNotation)
            #expect(emptyEngraving.measureBars.count >= 1)
            #expect(
                gameplayView.sheetMeasurePositions(viewModel: emptyViewModel, colors: .dark).count
                    == emptyEngraving.measures.count
            )
            #expect(
                gameplayView.sheetContentWidth(viewModel: emptyViewModel, colors: .dark)
                    == emptyEngraving.contentWidth
            )
            #expect(
                gameplayView.sheetContentHeight(viewModel: emptyViewModel, colors: .dark)
                    == emptyEngraving.contentHeight
            )

            emptyViewModel.clearNotationInstallation()
            #expect(!gameplayView.usesEngravedNotation(viewModel: emptyViewModel, colors: .dark))
            #expect(
                gameplayView.sheetContentWidth(viewModel: emptyViewModel, colors: .dark)
                    == GameplayLayout.maxRowWidth
            )
            #expect(
                gameplayView.sheetContentHeight(viewModel: emptyViewModel, colors: .dark)
                    == GameplayLayout.totalHeight(for: emptyViewModel.cachedMeasurePositions)
            )

            let denseChart = Chart(difficulty: .medium)
            for index in 0..<32 {
                denseChart.notes.append(
                    Note(
                        interval: .sixteenth,
                        noteType: .snare,
                        measureNumber: 1,
                        measureOffset: Double(index) / 32.0
                    )
                )
            }
            let denseViewModel = GameplayViewModelTestSupport.makeViewModel(chart: denseChart)
            defer { denseViewModel.cleanup() }
            await denseViewModel.loadChartData()
            await denseViewModel.setupGameplay()

            #expect(gameplayView.usesEngravedNotation(viewModel: denseViewModel, colors: .dark))
            #expect(
                gameplayView.sheetContentWidth(viewModel: denseViewModel, colors: .dark)
                    > GameplayLayout.maxRowWidth
            )
            #expect(
                gameplayView.sheetContentHeight(viewModel: denseViewModel, colors: .dark)
                    == denseViewModel.cachedEngravedNotation?.contentHeight
            )
        }
    }

    /// Asserts the live playhead equals the installed engraving's own
    /// `FormattedNotation.position` lookup and the wrapped row's
    /// `staffCenterY` — the same join the alignment suite pins, re-verified
    /// at each controlled width after re-engrave.
    private func assertPlayheadAgreement(viewModel: GameplayViewModel) throws {
        let engraved = try #require(viewModel.cachedEngravedNotation)
        let target = try #require(
            viewModel.cachedRhythmNoteTargets
                .max { $0.position.localTick < $1.position.localTick }
        )
        viewModel.isPlaying = true
        viewModel.updateContinuousVisualsForTesting(elapsedTime: target.targetSecondsAtOneX)
        let playhead = try #require(viewModel.purpleBarPosition)
        let measure = try #require(
            engraved.measures.first { $0.index == target.position.measureIndex }
        )
        let position = try #require(
            engraved.formatted.position(
                measureIndex: target.position.measureIndex,
                localTick: min(Double(target.position.localTick), Double(measure.durationTicks))
            )
        )
        let row = try #require(engraved.rows.first { $0.index == position.rowIndex })
        #expect(abs(playhead.x - Double(position.x)) < 0.001)
        #expect(abs(playhead.y - Double(row.staffCenterY)) < 0.001)
    }
}

private extension MountedSmokeCase {
    /// How many primitives of this case's family the engraving carries —
    /// the differential is vacuous at zero.
    func primitiveCount(in engraving: EngravedNotation) -> Int {
        switch family {
        case .noteHeads: return engraving.noteHeads.count
        case .rests: return engraving.rests.count
        case .stems: return engraving.stems.count
        case .beams: return engraving.beams.count
        case .flags: return engraving.flags.count
        case .rhythmDots: return engraving.rhythmDots.count
        case .controls: return engraving.controls.count
        case .measureBars: return engraving.measureBars.count
        case .furniture: return engraving.rows.count
        }
    }

    /// The two engravings one differential rasterizes: `baseline` keeps the
    /// family's ink, `stripped` removes it — the only difference between the
    /// pair is the family under test.
    ///
    /// Furniture is the exception: `DrumNotationView` resolves every measure
    /// bar's staff frame through `layout.rows`, so emptying `rows` would
    /// also remove bar ink and make the staff/clef/meter differential
    /// ambiguous. Bars are stripped from BOTH legs first, so measure bars
    /// are absent on both sides before rows are removed.
    func comparisonPair(
        in engraving: EngravedNotation
    ) -> (baseline: EngravedNotation, stripped: EngravedNotation) {
        switch family {
        case .furniture:
            let withoutBars = engraving.stripped(.measureBars)
            return (baseline: withoutBars, stripped: withoutBars.stripped(.furniture))
        default:
            return (baseline: engraving, stripped: engraving.stripped(family))
        }
    }
}

private extension GameplaySheetMusicSmokeTests {
    /// Rasterizes the production sheet entry point at `size` in `scheme`.
    @MainActor
    func rasterizeSmokeSheet(
        _ gameplayView: GameplayView,
        colors: GameplayNotationColors,
        scheme: ColorScheme,
        size: CGSize
    ) throws -> RasterBitmap {
        try rasterizeHostedView(
            GeometryReader { proxy in
                gameplayView.sheetMusicView(
                    geometry: proxy,
                    colors: colors,
                    cardColor: ToyboxTheme.resolve(scheme).card
                )
            },
            size: size,
            colorScheme: scheme
        )
    }

    /// Idle → playing adds the current measure's wash and the ink mark.
    /// Every changed pixel must lie inside that union (2pt pad), and the
    /// mark's center column inside the band must rasterize as opaque ink —
    /// the translucent wash alone cannot produce that.
    func assertPlayheadProbe(
        idle: RasterBitmap,
        playing: RasterBitmap,
        viewModel: GameplayViewModel,
        scheme: ColorScheme
    ) throws {
        let position = try #require(viewModel.purpleBarPosition)
        let engraved = try #require(viewModel.cachedEngravedNotation)
        let band = try #require(
            GameplayPlayheadBand.rect(
                engraving: engraved,
                measuresByIndex: viewModel.cachedNotationMeasuresByIndex,
                measureIndex: viewModel.currentMeasureIndex
            ),
            "the playhead must land on a measure with a band"
        )
        let washRect = band.insetBy(dx: -2, dy: -2)
        let markRect = playheadMarkRect(position: position, band: band)
        let totalChanged = changedPixelCount(between: idle, and: playing)
        #expect(totalChanged > 0, "playhead did not change the mounted sheet raster")
        #expect(
            changedPixels(inUnionOf: [washRect, markRect], between: idle, and: playing)
                == totalChanged,
            "pixels changed outside the measure wash and playhead mark — misplaced"
        )
        let washOnlyChanged = changedPixels(
            in: washRect,
            excluding: markRect,
            between: idle,
            and: playing
        )
        #expect(
            washOnlyChanged > 0,
            "no changed pixels inside the wash outside the mark footprint — wash missing"
        )
        try assertMarkColumnIsOpaqueInk(
            playing,
            position: position,
            band: band,
            expectedInk: expectedInk(for: scheme)
        )
    }

    /// The playhead mark footprint: a round-capped line spanning the band
    /// plus the dot at its top, padded 2pt for antialiasing.
    func playheadMarkRect(position: (x: Double, y: Double), band: CGRect) -> CGRect {
        let x = CGFloat(position.x)
        let lineWidth = GameplayPlayheadMark.lineWidth
        let dotRadius = GameplayPlayheadMark.dotRadius
        let lineRect = CGRect(
            x: x - lineWidth / 2,
            y: band.minY - lineWidth / 2,
            width: lineWidth,
            height: band.height + lineWidth
        )
        let dotCenterY = band.minY + GameplayPlayheadMark.dotCenterOffsetY
        let dotRect = CGRect(
            x: x - dotRadius,
            y: dotCenterY - dotRadius,
            width: dotRadius * 2,
            height: dotRadius * 2
        )
        return lineRect.union(dotRect).insetBy(dx: -2, dy: -2)
    }

    /// Changed pixels inside `rect` but outside `excluded`, using the same
    /// pixel-rounding convention as `changedPixels(inUnionOf:between:and:)`.
    func changedPixels(
        in rect: CGRect,
        excluding excluded: CGRect,
        between lhs: RasterBitmap,
        and rhs: RasterBitmap
    ) -> Int {
        guard lhs.width == rhs.width, lhs.height == rhs.height else { return 0 }
        let xRange = max(0, Int(rect.minX.rounded(.down)))..<min(lhs.width, Int(rect.maxX.rounded(.up)))
        let yRange = max(0, Int(rect.minY.rounded(.down)))..<min(lhs.height, Int(rect.maxY.rounded(.up)))
        let excludedMinX = max(0, Int(excluded.minX.rounded(.down)))
        let excludedMaxX = min(lhs.width, Int(excluded.maxX.rounded(.up)))
        let excludedMinY = max(0, Int(excluded.minY.rounded(.down)))
        let excludedMaxY = min(lhs.height, Int(excluded.maxY.rounded(.up)))
        var count = 0
        for y in yRange {
            for x in xRange {
                if (excludedMinX..<excludedMaxX).contains(x)
                    && (excludedMinY..<excludedMaxY).contains(y) {
                    continue
                }
                let index = y * lhs.width + x
                let first = lhs.pixel(at: index)
                let second = rhs.pixel(at: index)
                if first.red != second.red || first.green != second.green
                    || first.blue != second.blue || first.alpha != second.alpha {
                    count += 1
                }
            }
        }
        return count
    }

    /// Changed pixels inside the union of `rects` (overlaps counted once),
    /// using the same pixel-rounding convention as `changedPixels(in:)`.
    func changedPixels(
        inUnionOf rects: [CGRect],
        between lhs: RasterBitmap,
        and rhs: RasterBitmap
    ) -> Int {
        guard lhs.width == rhs.width, lhs.height == rhs.height else { return .max }
        let pixelRects: [(x: Range<Int>, y: Range<Int>)] = rects.map { rect in
            (
                x: max(0, Int(rect.minX.rounded(.down)))..<min(lhs.width, Int(rect.maxX.rounded(.up))),
                y: max(0, Int(rect.minY.rounded(.down)))..<min(lhs.height, Int(rect.maxY.rounded(.up)))
            )
        }
        var count = 0
        for y in 0..<lhs.height {
            for x in 0..<lhs.width {
                guard pixelRects.contains(where: { $0.x.contains(x) && $0.y.contains(y) }) else {
                    continue
                }
                let index = y * lhs.width + x
                let first = lhs.pixel(at: index)
                let second = rhs.pixel(at: index)
                if first.red != second.red || first.green != second.green
                    || first.blue != second.blue || first.alpha != second.alpha {
                    count += 1
                }
            }
        }
        return count
    }

    /// Expected opaque ink bytes for the scheme's `GameplayNotationColors.ink`.
    func expectedInk(for scheme: ColorScheme) -> RasterPixel {
        switch scheme {
        case .dark: return RasterPixel(red: 0xF7, green: 0xF3, blue: 0xFF, alpha: 255)
        default: return RasterPixel(red: 0x17, green: 0x13, blue: 0x1F, alpha: 255)
        }
    }

    /// Every pixel on the mark's center column inside the band must be opaque
    /// ink (within antialias tolerance).
    func assertMarkColumnIsOpaqueInk(
        _ bitmap: RasterBitmap,
        position: (x: Double, y: Double),
        band: CGRect,
        expectedInk: RasterPixel
    ) throws {
        let tolerance = 8
        let column = Int(position.x.rounded(.down))
        let firstRow = Int(band.minY.rounded(.up)) + 2
        let lastRow = Int(band.maxY.rounded(.down)) - 2
        try #require(column >= 0 && column < bitmap.width)
        try #require(firstRow >= 0 && lastRow < bitmap.height && firstRow <= lastRow)
        for row in firstRow...lastRow {
            let pixel = bitmap.pixel(at: row * bitmap.width + column)
            let isOpaqueInk = pixel.alpha >= 250
                && abs(Int(pixel.red) - Int(expectedInk.red)) <= tolerance
                && abs(Int(pixel.green) - Int(expectedInk.green)) <= tolerance
                && abs(Int(pixel.blue) - Int(expectedInk.blue)) <= tolerance
            #expect(
                isOpaqueInk,
                """
                mark pixel (\(column), \(row)) = rgba(\(pixel.red), \(pixel.green), \
                \(pixel.blue), \(pixel.alpha)) is not opaque ink \
                rgba(\(expectedInk.red), \(expectedInk.green), \(expectedInk.blue), 255)
                """
            )
        }
    }
}

private extension EngravedNotation {
    /// A copy with one primitive family removed — the mounted-ink
    /// differential's "off" state.
    func stripped(_ family: MountedPrimitiveFamily) -> EngravedNotation {
        EngravedNotation(
            formatted: formatted,
            style: style,
            rows: family == .furniture ? [] : rows,
            measures: measures,
            noteHeads: family == .noteHeads ? [] : noteHeads,
            rests: family == .rests ? [] : rests,
            stems: family == .stems ? [] : stems,
            beams: family == .beams ? [] : beams,
            flags: family == .flags ? [] : flags,
            ledgerLines: ledgerLines,
            rhythmDots: family == .rhythmDots ? [] : rhythmDots,
            articulations: articulations,
            controls: family == .controls ? [] : controls,
            tuplets: tuplets,
            measureBars: family == .measureBars ? [] : measureBars,
            paintedBounds: paintedBounds,
            contentWidth: contentWidth,
            contentHeight: contentHeight
        )
    }
}
#endif
