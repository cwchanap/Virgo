//
//  ToyboxSongSheetTests.swift
//  VirgoTests
//
//  Hosted behaviour and accessibility of the Toybox song sheet (VIRGO-39):
//  Play and the trophy control forward that row's chart, and the hosted
//  accessibility labels/tooltips match the spec. Layout artifacts live in ToyboxSongSheetLayoutTests, and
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

    @Test("the trophy control of a row asks for exactly that chart's scores")
    func trophyAsksForThatRowsScores() async throws {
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
            for label in [
                "Best score 187,450. Show scores for Medium.", "Best score 204,310. Show scores for Easy."
            ] {
                let trophy = try #require(frames.first { $0.label == label }, "no “\(label)”")
                SongSheetHostedSupport.click(trophy.frame, in: window, viewport: fullViewport)
            }
            #expect(log.scores.map(\.persistentModelID) == [fixture.medium, fixture.easy].map(\.persistentModelID))
            #expect(log.played.isEmpty)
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
