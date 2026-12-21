//
//  GameplayShortWindowLayoutTests.swift
//  VirgoTests
//
//  HPA-1018 review — full-gameplay short-window staff visibility probes.
//

#if os(macOS)
import Testing
import SwiftUI
import AppKit
@testable import Virgo

@Suite("Gameplay short-window layout", .serialized)
@MainActor
struct GameplayShortWindowLayoutTests {
    private struct HostedGameplay {
        let window: NSWindow
        let hostingView: NSHostingView<AnyView>
        let scrollView: NSScrollView
    }

    @Test(
        "the active staff stays inside the real sheet viewport at short window heights",
        arguments: [
            (viewportHeight: CGFloat(540), showsBGMAlert: false),
            (viewportHeight: CGFloat(540), showsBGMAlert: true),
            (viewportHeight: CGFloat(699), showsBGMAlert: true),
            (viewportHeight: CGFloat(700), showsBGMAlert: true)
        ]
    )
    func activeStaffStaysVisibleAtMacMinimum(
        viewportHeight: CGFloat,
        showsBGMAlert: Bool
    ) async throws {
        try await TestSetup.withTestSetup {
            let rendered = try DrumTabFixtureHarness.render(
                DrumTabFixtureCatalog.mixedEighthSixteenth
            )
            let viewModel = GameplayViewModel(
                chart: rendered.chart,
                metronome: GameplayViewModelTestHarness.createTestMetronome()
            )
            await viewModel.loadChartData()
            await viewModel.setupGameplay(loadPersistedSpeed: false)
            defer { viewModel.cleanup() }
            viewModel.updateRowWidth(GameplaySheetMetrics.rowWidth(containerWidth: 1_024))
            if showsBGMAlert {
                viewModel.bgmLoadingError = "Failed to load BGM: short-window probe"
            }

            let host = try hostFullGameplay(
                viewModel: viewModel,
                viewport: CGSize(width: 1_024, height: viewportHeight)
            )
            defer { host.window.orderOut(nil) }
            try assertChromeInsideWindow(host: host)

            let viewport = host.scrollView.contentView.bounds
            #expect(
                viewport.height > 0,
                "sheet viewport has zero height with BGM alert \(showsBGMAlert)"
            )
            let engraving = try #require(viewModel.cachedEngravedNotation)
            let activeRow = try #require(engraving.row(at: viewModel.currentRow))
            let staffTop = try #require(activeRow.staffLineYs.min())
            let staffBottom = try #require(activeRow.staffLineYs.max())
            let visibleTop = viewport.origin.y
            let visibleBottom = viewport.origin.y + viewport.height
            #expect(
                staffTop >= visibleTop - 0.5,
                "active staff top \(staffTop) is above viewport \(visibleTop)...\(visibleBottom)"
            )
            #expect(
                staffBottom <= visibleBottom + 0.5,
                "active staff bottom \(staffBottom) is below viewport \(visibleTop)...\(visibleBottom)"
            )
        }
    }

    @Test("the judgment pill stays inside the compact sheet viewport's horizontal range")
    func judgmentPillStaysInsideCompactViewport() async throws {
        // Horizontal scroll tracking requires macOS 15; the fallback is pinned in sheet metrics tests.
        guard #available(macOS 15.0, *) else { return }
        try await TestSetup.withTestSetup {
            let rendered = try DrumTabFixtureHarness.render(
                DrumTabFixtureCatalog.mixedEighthSixteenth
            )
            let viewModel = GameplayViewModel(
                chart: rendered.chart,
                metronome: GameplayViewModelTestHarness.createTestMetronome()
            )
            await viewModel.loadChartData()
            await viewModel.setupGameplay(loadPersistedSpeed: false)
            defer { viewModel.cleanup() }
            viewModel.updateRowWidth(GameplaySheetMetrics.rowWidth(containerWidth: 390))
            viewModel.isPlaying = true
            viewModel.updateContinuousVisualsForTesting(elapsedTime: 0.5)
            #expect(viewModel.latestJudgment == .miss)
            let playhead = try #require(viewModel.purpleBarPosition)
            #expect(playhead.x > 200 && playhead.x < 290, "fixture playhead moved: \(playhead.x)")

            let host = try hostFullGameplay(viewModel: viewModel, viewport: CGSize(width: 390, height: 832))
            defer { host.window.orderOut(nil) }
            try assertJudgmentPillInsideVisibleRange(host: host)

            host.scrollView.contentView.scroll(to: NSPoint(
                x: 250,
                y: host.scrollView.contentView.bounds.origin.y
            ))
            host.scrollView.reflectScrolledClipView(host.scrollView.contentView)
            pumpHostedLayout(host.hostingView)
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            host.hostingView.layoutSubtreeIfNeeded()
            #expect(host.scrollView.contentView.bounds.origin.x == 250)
            try assertJudgmentPillInsideVisibleRange(host: host)
        }
    }

    @Test(
        "the first-row judgment pill stays inside the full gameplay viewport",
        arguments: [
            (width: CGFloat(1_024), height: CGFloat(540)),
            (width: CGFloat(390), height: CGFloat(832))
        ]
    )
    func firstRowJudgmentPillStaysInsideFullGameplayViewport(
        width: CGFloat,
        height: CGFloat
    ) async throws {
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
            viewModel.updateRowWidth(GameplaySheetMetrics.rowWidth(containerWidth: width))
            viewModel.isPlaying = true
            viewModel.updateContinuousVisualsForTesting(elapsedTime: 0.5)
            #expect(viewModel.latestJudgment == .miss)

            let host = try hostFullGameplay(
                viewModel: viewModel,
                viewport: CGSize(width: width, height: height)
            )
            defer { host.window.orderOut(nil) }
            #expect(
                abs(host.scrollView.contentView.bounds.origin.y) < 0.5,
                "first-row probe must start at scroll offset zero, not \(host.scrollView.contentView.bounds.origin.y)"
            )
            try assertJudgmentPillInsideClipFrame(host: host)
        }
    }

    private func assertChromeInsideWindow(host: HostedGameplay) throws {
        let frames = hostedAccessibilityFrames(in: host.window, hostingView: host.hostingView)
        let windowBounds = host.hostingView.convert(host.hostingView.bounds, to: nil)
        let windowScreenRect = host.window.convertToScreen(windowBounds)
        for identifier in [
            "gameplayBackButton",
            "gameplayMainRestartButton",
            "gameplayMainPlayPauseButton",
            "gameplaySkipToEndButton"
        ] {
            let matches = frames.filter { $0.identifier == identifier }
            #expect(matches.count == 1, "expected one \(identifier), got \(matches.count)")
            let element = try #require(matches.first)
            #expect(
                element.frame.minX >= windowScreenRect.minX - 1
                    && element.frame.maxX <= windowScreenRect.maxX + 1
                    && element.frame.minY >= windowScreenRect.minY - 1
                    && element.frame.maxY <= windowScreenRect.maxY + 1,
                "\(identifier) frame \(element.frame) escapes window \(windowScreenRect)"
            )
        }
    }

    private func assertJudgmentPillInsideVisibleRange(host: HostedGameplay) throws {
        let frames = hostedAccessibilityFrames(in: host.window, hostingView: host.hostingView)
        let pill = try #require(
            frames.first { $0.identifier == "gameplayJudgment" },
            "missing gameplayJudgment in compact full-gameplay layout"
        )
        #expect(pill.label == "Miss")
        #expect(
            pill.frame.width >= 40,
            "compact judgment pill is clipped to \(pill.frame.width)pt: \(pill.frame)"
        )

        let documentView = try #require(host.scrollView.documentView)
        let pillWindowRect = host.window.convertFromScreen(pill.frame)
        let pillDocumentRect = documentView.convert(pillWindowRect, from: nil)
        let visibleDocumentRect = host.scrollView.contentView.bounds
        #expect(
            pillDocumentRect.minX >= visibleDocumentRect.minX - 0.5,
            "pill \(pillDocumentRect) starts before visible range \(visibleDocumentRect)"
        )
        #expect(
            pillDocumentRect.maxX <= visibleDocumentRect.maxX + 0.5,
            "pill \(pillDocumentRect) ends after visible range \(visibleDocumentRect)"
        )
    }

    private func assertJudgmentPillInsideClipFrame(host: HostedGameplay) throws {
        let frames = hostedAccessibilityFrames(in: host.window, hostingView: host.hostingView)
        let pill = try #require(
            frames.first { $0.identifier == "gameplayJudgment" },
            "missing gameplayJudgment in full-gameplay layout"
        )
        #expect(pill.label == "Miss")
        let clip = host.scrollView.contentView
        let viewportWindowRect = clip.convert(clip.bounds, to: nil)
        let viewportScreenRect = host.window.convertToScreen(viewportWindowRect)
        #expect(
            pill.frame.minX >= viewportScreenRect.minX - 0.5,
            "pill \(pill.frame) starts before viewport \(viewportScreenRect)"
        )
        #expect(
            pill.frame.maxX <= viewportScreenRect.maxX + 0.5,
            "pill \(pill.frame) ends after viewport \(viewportScreenRect)"
        )
        #expect(
            pill.frame.minY >= viewportScreenRect.minY - 0.5,
            "pill \(pill.frame) starts above viewport \(viewportScreenRect)"
        )
        #expect(
            pill.frame.maxY <= viewportScreenRect.maxY + 0.5,
            "pill \(pill.frame) ends below viewport \(viewportScreenRect)"
        )
    }

    private func hostFullGameplay(
        viewModel: GameplayViewModel,
        viewport: CGSize
    ) throws -> HostedGameplay {
        let gameplayView = GameplayView(
            chart: viewModel.chart,
            metronome: viewModel.metronome,
            initialViewModel: viewModel
        )
        .environmentObject(viewModel.practiceSettings)
        let hostingView = NSHostingView(rootView: AnyView(gameplayView))
        hostingView.frame = CGRect(origin: .zero, size: viewport)
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: viewport),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = hostingView
        window.orderBack(nil)
        pumpHostedLayout(hostingView)
        do {
            return HostedGameplay(
                window: window,
                hostingView: hostingView,
                scrollView: try #require(firstHostedScrollView(in: hostingView))
            )
        } catch {
            window.orderOut(nil)
            throw error
        }
    }

    private func pumpHostedLayout(_ hostingView: NSHostingView<AnyView>) {
        let deadline = Date().addingTimeInterval(2)
        var lastSize = CGSize.zero
        var stableReads = 0
        while stableReads < 2, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
            hostingView.layoutSubtreeIfNeeded()
            hostingView.displayIfNeeded()
            if let scrollView = firstHostedScrollView(in: hostingView),
               scrollView.contentView.bounds.size == lastSize {
                stableReads += 1
            } else {
                stableReads = 0
            }
            lastSize = firstHostedScrollView(in: hostingView)?.contentView.bounds.size ?? .zero
        }
    }
}
#endif
