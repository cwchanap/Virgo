//
//  GameplayJudgmentPopScrollTests.swift
//  VirgoTests
//
//  HPA-1018 — hosted auto-scroll visibility for the judgment pill on a later
//  beamed row: row anchors reserve pill headroom so the above-ink pill stays
//  inside the clip viewport.
//

#if os(macOS)
import Testing
import SwiftUI
import Foundation
import DrumNotation
@testable import Virgo

@Suite("Gameplay judgment pop scroll visibility", .serialized)
@MainActor
struct GameplayJudgmentPopScrollTests {
    private struct LaterRowFixture {
        let viewModel: GameplayViewModel
        let gameplayView: GameplayView
        let engraving: EngravedNotation
        let targetRow: Int
        let target: RhythmNoteTarget
        let pillTop: CGFloat
        let anchorTop: CGFloat
    }

    private struct WindowedSheetHost {
        let window: NSWindow
        let hostingView: NSHostingView<AnyView>
        let scrollView: NSScrollView
    }

    private func beamedLaterRow(in engraving: EngravedNotation) -> Int? {
        let noteRows = Dictionary(
            engraving.noteHeads.map { ($0.noteID, $0.rowIndex) },
            uniquingKeysWith: { first, _ in first }
        )
        let beamRows = Set(engraving.beams.compactMap { beam in
            beam.noteIDs.lazy.compactMap { noteRows[$0] }.first
        })
        return beamRows
            .filter { $0 > 0 && $0 < engraving.rows.count - 1 }
            .min()
            ?? beamRows.filter { $0 > 0 }.min()
    }

    private func makeLaterRowFixture() async throws -> LaterRowFixture {
        let rendered = try DrumTabFixtureHarness.render(
            DrumTabFixtureCatalog.multiRowStableWidths
        )
        let viewModel = GameplayViewModel(
            chart: rendered.chart,
            metronome: GameplayViewModelTestHarness.createTestMetronome()
        )
        await viewModel.loadChartData()
        await viewModel.setupGameplay(loadPersistedSpeed: false)
        let gameplayView = GameplayView(
            chart: viewModel.chart,
            metronome: viewModel.metronome,
            initialViewModel: viewModel
        )
        viewModel.updateRowWidth(1_024)
        let engraving = try #require(viewModel.cachedEngravedNotation)
        let targetRow = try #require(
            beamedLaterRow(in: engraving),
            "fixture must mount a later beamed row"
        )
        let target = try #require(
            viewModel.cachedRhythmNoteTargets
                .filter {
                    viewModel.cachedNotationMeasuresByIndex[$0.position.measureIndex]?.rowIndex
                        == targetRow
                }
                .min { $0.position.absoluteTick < $1.position.absoluteTick },
            "later row \(targetRow) must carry a note target"
        )
        let row = try #require(engraving.row(at: targetRow))
        let pillTop = GameplayJudgmentPopGeometry.topY(
            GameplayJudgmentPopGeometry.PlacementInput(
                pillSize: CGSize(width: 80, height: GameplayJudgmentPopGeometry.height),
                fallbackStaffTop: row.staffCenterY - engraving.style.rowHeight / 2,
                contentHeight: engraving.contentHeight,
                rowInkRects: GameplayJudgmentPopGeometry.rowInkRects(in: engraving, rowIndex: targetRow),
                visibleVerticalRange: nil
            )
        )
        let input = gameplayView.staticNotationInput(viewModel: viewModel, colors: .dark)
        return LaterRowFixture(
            viewModel: viewModel,
            gameplayView: gameplayView,
            engraving: engraving,
            targetRow: targetRow,
            target: target,
            pillTop: pillTop,
            anchorTop: input.rowAnchorTops[targetRow]
        )
    }

    private func hitResult(target: RhythmNoteTarget, accuracy: TimingAccuracy) -> NoteMatchResult {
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
            hitSongSeconds: target.targetSecondsAtOneX,
            hitPosition: target.position
        )
    }

    private func assertPillVisible(
        _ fixture: LaterRowFixture,
        host: WindowedSheetHost,
        settledOffset: CGFloat
    ) throws {
        let visibleBottom = settledOffset + host.scrollView.contentView.bounds.height
        #expect(
            fixture.pillTop >= settledOffset - 0.5,
            "pill top \(fixture.pillTop) clipped above viewport top \(settledOffset)"
        )
        #expect(
            fixture.pillTop + GameplayJudgmentPopGeometry.height <= visibleBottom + 0.5,
            "pill bottom clipped below viewport bottom \(visibleBottom)"
        )

        let frames = hostedAccessibilityFrames(in: host.window, hostingView: host.hostingView)
        let pop = try #require(
            frames.first { $0.identifier == "gameplayJudgment" },
            "no gameplayJudgment at row \(fixture.targetRow)"
        )
        #expect(pop.label == "Perfect")
        let clip = host.scrollView.contentView
        let viewportWindowRect = clip.convert(clip.bounds, to: nil)
        let viewportScreenRect = host.window.convertToScreen(viewportWindowRect)
        #expect(
            pop.frame.maxY <= viewportScreenRect.maxY + 1.5,
            "pop \(pop.frame) clipped above viewport \(viewportScreenRect)"
        )
        #expect(
            pop.frame.minY >= viewportScreenRect.minY - 1.5,
            "pop \(pop.frame) clipped below viewport \(viewportScreenRect)"
        )
    }

    @Test("row anchor headroom scales for taller judgment pills")
    func rowAnchorHeadroomScalesForTallerPills() throws {
        let rendered = try DrumTabFixtureHarness.render(
            DrumTabFixtureCatalog.multiRowStableWidths
        )
        let engraving = rendered.engraved
        let baseTops = GameplayRowAnchorGeometry.anchorTops(for: engraving)
        #expect(
            GameplayRowAnchorGeometry.adjustedAnchorTops(
                baseTops,
                pillHeight: GameplayJudgmentPopGeometry.height
            ) == baseTops
        )
        #expect(GameplayRowAnchorGeometry.extraHeadroom(forPillHeight: 52) == 24)
        for tallHeight in [CGFloat(48), CGFloat(52)] {
            let adjusted = GameplayRowAnchorGeometry.adjustedAnchorTops(
                baseTops,
                pillHeight: tallHeight
            )
            #expect(adjusted.count == baseTops.count)
            for row in engraving.rows {
                let pillTop = GameplayJudgmentPopGeometry.topY(
                    GameplayJudgmentPopGeometry.PlacementInput(
                        pillSize: CGSize(width: 80, height: tallHeight),
                        fallbackStaffTop: row.staffCenterY - engraving.style.rowHeight / 2,
                        contentHeight: engraving.contentHeight,
                        rowInkRects: GameplayJudgmentPopGeometry.rowInkRects(
                            in: engraving,
                            rowIndex: row.index
                        ),
                        visibleVerticalRange: nil
                    )
                )
                #expect(adjusted[row.index] >= 0)
                #expect(adjusted[row.index] <= baseTops[row.index])
                #expect(
                    adjusted[row.index] <= pillTop + 0.001,
                    "row \(row.index) anchor \(adjusted[row.index]) clips tall pill top \(pillTop)"
                )
                #expect(
                    pillTop + tallHeight <= adjusted[row.index] + 768,
                    "row \(row.index) tall pill bottom clips below a 768pt viewport"
                )
            }
        }
    }

    @Test("auto-scroll keeps a later-row judgment pill inside the viewport")
    func mountedSheetScrollKeepsLaterRowJudgmentPillVisible() async throws {
        try await TestSetup.withTestSetup {
            let fixture = try await makeLaterRowFixture()
            defer { fixture.viewModel.cleanup() }
            #expect(
                fixture.pillTop >= 0,
                "later-row fixture should use the above-ink pill slot, got \(fixture.pillTop)"
            )
            #expect(
                fixture.anchorTop <= fixture.pillTop + 0.5,
                "row anchor \(fixture.anchorTop) must include pill headroom (pill top \(fixture.pillTop))"
            )

            let host = try hostWindowedSheet(fixture.gameplayView)
            defer { host.window.orderOut(nil) }
            fixture.viewModel.isPlaying = true
            fixture.viewModel.recordHit(
                result: hitResult(target: fixture.target, accuracy: .perfect)
            )
            fixture.viewModel.updateContinuousVisualsForTesting(
                elapsedTime: fixture.target.targetSecondsAtOneX
            )
            let settled = Self.pumpUntilScrollSettles(
                in: host,
                expectedOffset: fixture.anchorTop
            )
            #expect(
                settled.stabilized,
                "clip view never reached anchor \(fixture.anchorTop); last offset is \(settled.offset)"
            )
            #expect(
                abs(settled.offset - fixture.anchorTop) < 1.0,
                "scrollTo row_\(fixture.targetRow) rested at \(settled.offset), expected \(fixture.anchorTop)"
            )
            try assertPillVisible(fixture, host: host, settledOffset: settled.offset)
        }
    }

    private static func pumpRunLoop(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    private static func pumpUntilScrollSettles(
        in host: WindowedSheetHost,
        expectedOffset: CGFloat
    ) -> (offset: CGFloat, stabilized: Bool) {
        var offset = host.scrollView.contentView.bounds.origin.y
        var matchingReads = 0
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while matchingReads < 3, ContinuousClock.now < deadline {
            pumpRunLoop(0.1)
            host.hostingView.layoutSubtreeIfNeeded()
            offset = host.scrollView.contentView.bounds.origin.y
            if abs(offset - expectedOffset) < 1.0 {
                matchingReads += 1
            } else {
                matchingReads = 0
            }
        }
        return (offset, matchingReads == 3)
    }

    private func hostWindowedSheet(_ gameplayView: GameplayView) throws -> WindowedSheetHost {
        let hostingView = NSHostingView(rootView: AnyView(
            GeometryReader { proxy in
                gameplayView.sheetMusicView(
                    geometry: proxy,
                    colors: .dark,
                    cardColor: ToyboxTheme.dark.card
                )
            }
        ))
        hostingView.frame = CGRect(origin: .zero, size: CGSize(width: 1_024, height: 768))
        let window = NSWindow(
            contentRect: hostingView.frame,
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.contentView = hostingView
        window.orderFrontRegardless()
        hostingView.layoutSubtreeIfNeeded()
        hostingView.displayIfNeeded()
        Self.pumpRunLoop(0.1)
        do {
            return WindowedSheetHost(
                window: window,
                hostingView: hostingView,
                scrollView: try #require(firstHostedScrollView(in: hostingView))
            )
        } catch {
            window.orderOut(nil)
            throw error
        }
    }
}
#endif
