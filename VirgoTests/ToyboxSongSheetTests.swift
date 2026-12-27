//
//  ToyboxSongSheetTests.swift
//  VirgoTests
//
//  Hosted behaviour and accessibility of the Toybox song sheet (VIRGO-39):
//  Play forwards that row's chart, the trophy chip opens the one scores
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
                content: fixture.content, charts: fixture.charts, log: log,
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

    @Test("the trophy chip sets the one scores target to that chip's chart")
    func trophyChipOpensScoresTarget() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try SongSheetFixtures.makeStandardFixture()
            let scores = SongSheetScoresState()
            let loaders = await SongSheetFixtures.preloadedLoaders(for: fixture.charts)
            let canvas = SongSheetFixtures.sheetCanvas(
                content: fixture.content, charts: fixture.charts, log: SongSheetFixtures.HitLog(),
                scores: scores, rowLoaderOverride: SongSheetFixtures.overrideLoaders(loaders)
            )
            let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: fullViewport)
            defer { window.orderOut(nil) }

            let frames = SongSheetHostedSupport.waitForSheetReady(window: window, hostingView: hostingView)
            let easyTrophy = try #require(
                frames.first { $0.label == "Best score 204,310. Show scores for Easy." }
            )
            SongSheetHostedSupport.click(easyTrophy.frame, in: window, viewport: fullViewport)
            #expect(scores.chart?.persistentModelID == fixture.easy.persistentModelID)

            // The first click actually presented the scores sheet over this
            // window; close it again so the second click reaches its chip.
            scores.chart = nil
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))

            let mediumTrophy = try #require(
                frames.first { $0.label == "No full-speed score yet. Show scores for Medium." },
                "no slowed-only trophy chip"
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
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        #expect(closed)
    }

    // MARK: - Accessibility

    @Test("hosted accessibility: sheet title, control labels, and tooltips equal labels")
    func hostedAccessibilityExposesSpecStrings() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try SongSheetFixtures.makeStandardFixture()
            let loaders = await SongSheetFixtures.preloadedLoaders(for: fixture.charts)
            let canvas = SongSheetFixtures.sheetCanvas(
                content: fixture.content, charts: fixture.charts, log: SongSheetFixtures.HitLog(),
                rowLoaderOverride: SongSheetFixtures.overrideLoaders(loaders)
            )
            let dump = hostedAccessibilityLabels(of: canvas, viewport: fullViewport)
            let expected = [
                "Thunder Beat: choose difficulty",
                "Play Easy",
                "Best score 204,310. Show scores for Easy.",
                "No full-speed score yet. Show scores for Medium.",
                SongSheetFixtures.unplayableReason,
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
                "Best score 204,310. Show scores for Easy.",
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
