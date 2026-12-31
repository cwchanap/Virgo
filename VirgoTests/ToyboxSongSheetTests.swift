//
//  ToyboxSongSheetTests.swift
//  VirgoTests
//
//  Hosted behaviour and accessibility of the Toybox song sheet (VIRGO-39):
//  Play forwards that row's chart, the trophy control opens the one scores
//  target and Done closes it, and the hosted accessibility labels/tooltips
//  match the spec. Layout artifacts live in ToyboxSongSheetLayoutTests, and
//  state changes (delete-during-redraw, a row resolving) in
//  ToyboxSongSheetStateChangeTests.
//

import SwiftUI
import Testing
@testable import Virgo

#if os(macOS)
import AppKit

@Suite("Toybox song sheet", .serialized)
@MainActor
struct ToyboxSongSheetTests {
    private let fullViewport = CGSize(width: 760, height: 900)

    /// Presents the scores sheet for real — a toolbar button does not
    /// materialize in a plain hosted mount, so the Done button is read and
    /// clicked inside the presented sheet window.
    private struct ScoresSheetHost: View {
        let chart: Chart
        let onDone: () -> Void
        @State private var isPresented = true

        var body: some View {
            Color.clear
                .sheet(isPresented: $isPresented) {
                    SongSheetScores(chart: chart, onDone: onDone)
                }
        }
    }

    // MARK: - Behaviour

    @Test("Play on a row forwards exactly that chart; Close and preview forward too")
    func playForwardsThatRowsChart() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try SongSheetFixtures.makeStandardFixture()
            let log = SongSheetFixtures.HitLog()
            let loaders = await SongSheetFixtures.preloadedLoaders(for: fixture.charts)
            let canvas = SongSheetFixtures.sheetCanvas(
                prepared: fixture.prepared, log: log,
                rowLoaderOverride: SongSheetFixtures.overrideLoaders(loaders)
            )
            let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: fullViewport)
            defer { window.orderOut(nil) }

            let frames = SongSheetHostedSupport.waitForSheetReady(window: window, hostingView: hostingView)
            let play = try #require(frames.first { $0.label == "Play Easy" }, "no Play Easy")
            SongSheetHostedSupport.click(play.frame, in: window, viewport: fullViewport)
            #expect(log.played.map(\.persistentModelID) == [fixture.easy.persistentModelID])

            let close = try #require(frames.first { $0.identifier == "songSheetCloseButton" }, "no Close")
            SongSheetHostedSupport.click(close.frame, in: window, viewport: fullViewport)
            let preview = try #require(frames.first { $0.label == "Preview Thunder Beat" }, "no preview")
            SongSheetHostedSupport.click(preview.frame, in: window, viewport: fullViewport)
            #expect(log.closes == 1)
            #expect(log.previewTaps == 1)
            #expect(log.deletes == 0)
        }
    }

    @Test("the trophy control sets the one scores target to that control's chart")
    func trophyChipOpensScoresTarget() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try SongSheetFixtures.makeStandardFixture()
            let scores = SongSheetScoresState()
            let loaders = await SongSheetFixtures.preloadedLoaders(for: fixture.charts)
            let canvas = SongSheetFixtures.sheetCanvas(
                prepared: fixture.prepared, log: SongSheetFixtures.HitLog(),
                scores: scores, rowLoaderOverride: SongSheetFixtures.overrideLoaders(loaders)
            )
            let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: fullViewport)
            defer {
                window.attachedSheet?.orderOut(nil)
                window.orderOut(nil)
            }

            let frames = SongSheetHostedSupport.waitForSheetReady(window: window, hostingView: hostingView)
            let easyTrophy = try #require(
                frames.first { $0.label == "Best score 204,310. Show scores for Easy." }
            )
            SongSheetHostedSupport.click(easyTrophy.frame, in: window, viewport: fullViewport)
            #expect(scores.chart?.persistentModelID == fixture.easy.persistentModelID)

            // The first click actually presented the scores sheet over this
            // window; close it again so the second click reaches its chip.
            scores.chart = nil
            #expect(
                await SongSheetHostedSupport.waitUntil { window.attachedSheet == nil },
                "the first scores sheet did not dismiss"
            )

            let mediumTrophy = try #require(
                frames.first { $0.label == "Best score 187,450. Show scores for Medium." },
                "no second-best trophy control"
            )
            SongSheetHostedSupport.click(mediumTrophy.frame, in: window, viewport: fullViewport)
            #expect(scores.chart?.persistentModelID == fixture.medium.persistentModelID)
        }
    }

    @Test("Done closes the scores sheet")
    func doneClosesScores() async throws {
        let chart = SwiftUICoverageFixtures.makeChart(difficulty: .easy)
        var closed = false
        let viewport = CGSize(width: 480, height: 560)
        let canvas = ScoresSheetHost(chart: chart, onDone: { closed = true })
            .frame(width: viewport.width, height: viewport.height)
        let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: viewport)
        defer {
            window.attachedSheet?.orderOut(nil)
            window.orderOut(nil)
        }

        let deadline = Date().addingTimeInterval(3)
        while window.attachedSheet == nil, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        let sheetWindow = try #require(window.attachedSheet, "the scores sheet did not present")
        let sheetHostingView = try #require(sheetWindow.contentView, "scores sheet has no content view")
        let frames = SongSheetHostedSupport.waitFor(window: sheetWindow, hostingView: sheetHostingView) { frames in
            frames.contains { $0.identifier == "chartScoresDoneButton" }
        }
        let done = try #require(
            frames.first { $0.identifier == "chartScoresDoneButton" },
            "no Done button on the scores sheet"
        )
        SongSheetHostedSupport.click(done.frame, in: sheetWindow, viewport: sheetHostingView.frame.size)
        #expect(await SongSheetHostedSupport.waitUntil { closed }, "Done did not close the scores sheet")
    }

    @Test("Escape with scores open closes only the scores sheet and never the song sheet")
    func escapeWithScoresOpenClosesOnlyScoresSheet() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try SongSheetFixtures.makeStandardFixture()
            let scores = SongSheetScoresState()
            let log = SongSheetFixtures.HitLog()
            let loaders = await SongSheetFixtures.preloadedLoaders(for: fixture.charts)
            let canvas = SongSheetFixtures.sheetCanvas(
                prepared: fixture.prepared, log: log,
                scores: scores, rowLoaderOverride: SongSheetFixtures.overrideLoaders(loaders)
            )
            let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: fullViewport)
            defer {
                window.attachedSheet?.orderOut(nil)
                window.orderOut(nil)
            }

            let frames = SongSheetHostedSupport.waitForSheetReady(window: window, hostingView: hostingView)
            let easyTrophy = try #require(
                frames.first { $0.label == "Best score 204,310. Show scores for Easy." }
            )
            SongSheetHostedSupport.click(easyTrophy.frame, in: window, viewport: fullViewport)
            let deadline = Date().addingTimeInterval(3)
            while window.attachedSheet == nil, Date() < deadline {
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            }
            let scoresWindow = try #require(window.attachedSheet, "the scores sheet did not present")
            let scoresHostingView = try #require(scoresWindow.contentView, "scores sheet has no content view")
            _ = SongSheetHostedSupport.waitFor(window: scoresWindow, hostingView: scoresHostingView) {
                $0.contains { $0.identifier == "chartScoresDoneButton" }
            }

            // Escape reaching the parent while scores are open must be blocked.
            sendEscape(to: window)
            #expect(log.closes == 0, "Escape on the parent closed the song sheet while scores were open")
            #expect(scores.chart != nil, "parent Escape dismissed the scores state unexpectedly")

            // Escape inside the scores sheet closes only the scores sheet.
            sendEscape(to: scoresWindow)
            #expect(
                await SongSheetHostedSupport.waitUntil { scores.chart == nil && window.attachedSheet == nil },
                "Escape did not close the scores sheet"
            )
            #expect(log.closes == 0, "Escape in scores closed the parent song sheet")
        }
    }

    /// Deterministic per-row text (score grouping is locale-dependent; the
    /// speed percentage is not).
    private static let attemptSpeedLabels = ["100% speed", "75% speed"]

    @Test("the content-fitting macOS sheet leaves the attempt rows visible")
    func fittingSheetShowsAttemptRows() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            // Two recorded attempts — the CI screenshot state: a content-sized
            // macOS sheet showed the header and Done with nothing between them.
            let context = TestContainer.shared.context
            let chart = SwiftUICoverageFixtures.makeChart(difficulty: .easy)
            context.insert(chart)
            let service = ScorePersistenceService(modelContext: context)
            var full = ScoreEngine()
            for _ in 0..<10 { full.processHit(accuracy: .perfect, timingError: 0) }
            service.recordAttempt(
                LiveScoreSnapshot(scoreEngine: full), for: chart, atFullSpeed: true, speedMultiplier: 1.0
            )
            var slowed = ScoreEngine()
            for _ in 0..<6 { slowed.processHit(accuracy: .good, timingError: 0) }
            service.recordAttempt(
                LiveScoreSnapshot(scoreEngine: slowed), for: chart, atFullSpeed: false, speedMultiplier: 0.75
            )

            // Measure the way a macOS sheet does — the content's fittingSize —
            // then mount at exactly that size: whatever has no height or lies
            // outside it is what the sheet would never show.
            let fitting = NSHostingView(rootView: SongSheetScores(chart: chart, onDone: {})).fittingSize
            #expect(fitting.width > 0 && fitting.height > 0)

            let (window, hostingView) = SongSheetHostedSupport.mount(
                SongSheetScores(chart: chart, onDone: {}), viewport: fitting
            )
            defer { window.orderOut(nil) }

            let frames = SongSheetHostedSupport.waitFor(window: window, hostingView: hostingView) { frames in
                Self.attemptSpeedLabels.allSatisfy { speed in
                    frames.contains { $0.label == speed || $0.value == speed }
                }
            }
            let sheetFrame = SongSheetHostedSupport.windowFrame(of: window, viewport: fitting)
            var seenRowMids: Set<CGFloat> = []
            for speed in Self.attemptSpeedLabels {
                let rowText = try #require(
                    frames.first { $0.label == speed || $0.value == speed },
                    "attempt row text “\(speed)” missing"
                )
                #expect(rowText.frame.height > 0, "“\(speed)” has no visible height in a fitting-sized sheet")
                #expect(sheetFrame.contains(rowText.frame), "“\(speed)” lies outside the fitting-sized sheet")
                seenRowMids.insert(rowText.frame.midY)
            }
            #expect(
                seenRowMids.count == Self.attemptSpeedLabels.count,
                "both attempt rows must be visible, not one over the other"
            )
        }
    }

    // MARK: - Accessibility

    @Test("hosted accessibility: sheet title, control labels, and tooltips equal labels")
    func hostedAccessibilityExposesSpecStrings() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try SongSheetFixtures.makeStandardFixture()
            let loaders = await SongSheetFixtures.preloadedLoaders(for: fixture.charts)
            let canvas = SongSheetFixtures.sheetCanvas(
                prepared: fixture.prepared, log: SongSheetFixtures.HitLog(),
                rowLoaderOverride: SongSheetFixtures.overrideLoaders(loaders)
            )
            let dump = hostedAccessibilityLabels(of: canvas, viewport: fullViewport)
            let expected = [
                "Thunder Beat: choose difficulty",
                "Play Easy",
                "Best score 204,310. Show scores for Easy.",
                "Best score 187,450. Show scores for Medium.",
                SongSheetFixtures.unplayableExplanation,
                "Close Thunder Beat",
                "Preview Thunder Beat",
                "Delete song…"
            ]
            for label in expected {
                #expect(
                    dump.labels.contains(label),
                    "missing accessibility label “\(label)”; tree exposed: \(dump.nodeKinds)"
                )
            }

            let checks = [
                "Play Easy",
                "Best score 187,450. Show scores for Medium.",
                "Close Thunder Beat",
                "Preview Thunder Beat"
            ]
            for label in checks {
                let node = try #require(
                    hostedAccessibilityNode(of: canvas, viewport: fullViewport, targetLabel: label),
                    "no node labeled \(label)"
                )
                let help = node.help ?? "nil"
                #expect(node.help == label, "\(label) tooltip must equal its label; got \(help)")
            }
            let close = try #require(
                hostedAccessibilityNode(of: canvas, viewport: fullViewport, targetLabel: "Close Thunder Beat")
            )
            #expect(close.identifier == "songSheetCloseButton")
        }
    }
}
#endif
