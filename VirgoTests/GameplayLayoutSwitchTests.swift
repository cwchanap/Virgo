//
//  GameplayLayoutSwitchTests.swift
//  VirgoTests
//
//  HPA-1018 review — layout-switch scroll restoration and first-row judgment
//  clearance probes.
//

#if os(macOS)
import Testing
import SwiftUI
import AppKit
import DrumNotation
@testable import Virgo

@Suite("Gameplay layout switching", .serialized)
@MainActor
struct GameplayLayoutSwitchTests {
    private enum LayoutSwitchTrigger: String, CaseIterable, Sendable {
        case bgmAlertDismissal = "BGM alert dismissal"
        case windowResize = "window resize"

        var initialViewportHeight: CGFloat {
            self == .bgmAlertDismissal ? 700 : 830
        }

        @MainActor func apply(host: HostedGameplay, viewModel: GameplayViewModel) {
            switch self {
            case .bgmAlertDismissal:
                viewModel.bgmLoadingError = nil
            case .windowResize:
                host.window.setContentSize(NSSize(width: 1_024, height: 540))
            }
        }
    }

    private struct LaterRowFixture {
        let viewModel: GameplayViewModel
        let engraving: EngravedNotation
        let targetRow: Int
        let target: RhythmNoteTarget
    }

    @Test("a later row stays visible across layout switches", arguments: LayoutSwitchTrigger.allCases)
    private func laterRowStaysVisibleAcrossLayoutSwitches(trigger: LayoutSwitchTrigger) async throws {
        try await TestSetup.withTestSetup {
            let fixture = try await makeLaterRowFixture()
            let viewModel = fixture.viewModel
            defer { viewModel.cleanup() }
            if trigger == .bgmAlertDismissal {
                viewModel.bgmLoadingError = "Failed to load BGM: layout restore probe"
            }

            let host = try hostFullGameplay(
                viewModel: viewModel,
                viewport: CGSize(width: 1_024, height: trigger.initialViewportHeight)
            )
            defer { host.window.orderOut(nil) }
            try positionActiveRow(host: host, fixture: fixture)
            let beforeSwitch = activeStaffVisibility(
                host: host,
                engraving: fixture.engraving,
                row: fixture.targetRow
            )
            #expect(
                beforeSwitch.visible,
                Comment(rawValue: "active row \(fixture.targetRow) was not visible before the "
                    + "\(trigger.rawValue); " + beforeSwitch.diagnostic)
            )

            trigger.apply(host: host, viewModel: viewModel)
            pumpHostedLayout(host.hostingView)
            let afterSwitch = activeStaffVisibility(
                host: host,
                engraving: fixture.engraving,
                row: fixture.targetRow
            )
            #expect(
                afterSwitch.visible,
                Comment(rawValue: "active row \(fixture.targetRow) disappeared after the "
                    + "\(trigger.rawValue); " + afterSwitch.diagnostic)
            )
        }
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
        viewModel.updateRowWidth(GameplaySheetMetrics.rowWidth(containerWidth: 1_024))
        let engraving = try #require(viewModel.cachedEngravedNotation)
        let targetRow = try #require(engraving.rows.map(\.index).filter { $0 > 0 }.min())
        let target = try #require(
            viewModel.cachedRhythmNoteTargets
                .filter {
                    viewModel.cachedNotationMeasuresByIndex[$0.position.measureIndex]?.rowIndex == targetRow
                }
                .min { $0.position.absoluteTick < $1.position.absoluteTick },
            "later row \(targetRow) must carry a note target"
        )
        return LaterRowFixture(
            viewModel: viewModel,
            engraving: engraving,
            targetRow: targetRow,
            target: target
        )
    }

    private func positionActiveRow(host: HostedGameplay, fixture: LaterRowFixture) throws {
        let viewModel = fixture.viewModel
        viewModel.isPlaying = true
        pumpHostedLayout(host.hostingView)
        viewModel.updateContinuousVisualsForTesting(elapsedTime: fixture.target.targetSecondsAtOneX)
        #expect(viewModel.currentRow == fixture.targetRow)
        let targetAnchorTop = try #require(viewModel.cachedNotationRowAnchorTops[fixture.targetRow])
        host.scrollView.contentView.scroll(to: NSPoint(x: 0, y: targetAnchorTop))
        host.scrollView.reflectScrolledClipView(host.scrollView.contentView)
        pumpHostedLayout(host.hostingView)
    }

    @Test(
        "the next kick notehead stays visible and clear of the first-row Miss pill",
        arguments: [
            (height: CGFloat(540), showsBGMAlert: false),
            (height: CGFloat(540), showsBGMAlert: true),
            (height: CGFloat(550), showsBGMAlert: true),
            (height: CGFloat(700), showsBGMAlert: false),
            (height: CGFloat(725), showsBGMAlert: false)
        ]
    )
    func upcomingKickStaysVisibleAndClearOfMissPill(height: CGFloat, showsBGMAlert: Bool) async throws {
        guard #available(macOS 15.0, *) else { return }
        try await TestSetup.withTestSetup {
            let song = try #require(Song.sampleData.first { $0.title == "Thunder Beat" })
            let chart = try #require(song.chart(for: .easy))
            let viewModel = GameplayViewModel(
                chart: chart,
                metronome: GameplayViewModelTestHarness.createTestMetronome()
            )
            await viewModel.loadChartData()
            await viewModel.setupGameplay(loadPersistedSpeed: false)
            defer { viewModel.cleanup() }
            viewModel.updateRowWidth(GameplaySheetMetrics.rowWidth(containerWidth: 1_024))
            viewModel.isPlaying = true
            viewModel.updateContinuousVisualsForTesting(elapsedTime: 1.0)
            #expect(viewModel.latestJudgment == .miss)
            if showsBGMAlert {
                viewModel.bgmLoadingError = "Failed to load BGM: UI test injected failure"
            }

            let host = try hostFullGameplay(
                viewModel: viewModel,
                viewport: CGSize(width: 1_024, height: height)
            )
            defer { host.window.orderOut(nil) }
            let engraving = try #require(viewModel.cachedEngravedNotation)
            let nextKick = try #require(
                viewModel.cachedRhythmNoteTargets
                    .filter { $0.drumType == .kick && $0.targetSecondsAtOneX > 1.0 }
                    .min { $0.targetSecondsAtOneX < $1.targetSecondsAtOneX },
                "Thunder Beat must have an upcoming kick after 1.0s"
            )
            let head = try #require(
                engraving.noteHeads.first { $0.noteID == nextKick.eventID.rawValue },
                "upcoming kick target \(nextKick.eventID.rawValue) has no engraved head"
            )
            try assertNoteheadInsideClipAndClearOfPill(
                host: host,
                head: head,
                rowInk: viewModel.cachedNotationRowInkRectsByRow[0] ?? []
            )
        }
    }

    private func activeStaffVisibility(
        host: HostedGameplay,
        engraving: EngravedNotation,
        row rowIndex: Int
    ) -> (visible: Bool, diagnostic: String) {
        guard let row = engraving.row(at: rowIndex),
              let staffTop = row.staffLineYs.min(),
              let staffBottom = row.staffLineYs.max() else {
            return (false, "missing row \(rowIndex)")
        }
        var diagnostic = "no hosted scroll view"
        let deadline = Date().addingTimeInterval(2)
        while Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            host.hostingView.layoutSubtreeIfNeeded()
            guard let scrollView = firstHostedScrollView(in: host.hostingView) else { continue }
            let viewport = scrollView.contentView.bounds
            let visibleBottom = viewport.origin.y + viewport.height
            diagnostic = "staff \(staffTop)...\(staffBottom), viewport \(viewport), hidden \(scrollView.isHidden)"
            if staffTop >= viewport.origin.y - 0.5 && staffBottom <= visibleBottom + 0.5 {
                return (true, diagnostic)
            }
        }
        return (false, diagnostic)
    }

    private func assertNoteheadInsideClipAndClearOfPill(
        host: HostedGameplay,
        head: EngravedNoteHead,
        rowInk: [CGRect]
    ) throws {
        let visibleDocumentRect = host.scrollView.contentView.bounds
        let noteRect = head.paintedBounds
        #expect(
            noteRect.minX >= visibleDocumentRect.minX - 0.5
                && noteRect.maxX <= visibleDocumentRect.maxX + 0.5
                && noteRect.minY >= visibleDocumentRect.minY - 0.5
                && noteRect.maxY <= visibleDocumentRect.maxY + 0.5,
            "upcoming kick \(noteRect) escapes visible sheet range \(visibleDocumentRect)"
        )

        let frames = hostedAccessibilityFrames(in: host.window, hostingView: host.hostingView)
        let pill = try #require(
            frames.first { $0.identifier == "gameplayJudgment" },
            "missing gameplayJudgment in full-gameplay layout"
        )
        #expect(pill.label == "Miss")
        let documentView = try #require(host.scrollView.documentView)
        let pillWindowRect = host.window.convertFromScreen(pill.frame)
        let pillDocumentRect = documentView.convert(pillWindowRect, from: nil)
        #expect(
            !pillDocumentRect.intersects(noteRect),
            "pill \(pillDocumentRect) covers upcoming kick \(noteRect)"
        )
        let overlappingInk = rowInk.filter { $0.intersects(pillDocumentRect) }
        #expect(
            overlappingInk.isEmpty,
            "pill \(pillDocumentRect) overlaps first-row ink \(overlappingInk)"
        )
    }

}
#endif
