//
//  ToyboxSongSheetStateChangeTests.swift
//  VirgoTests
//
//  Hosted state changes of the Toybox song sheet (VIRGO-39): redrawing the
//  sheet after the song is gone must not crash or change what it draws, and
//  a row resolving from "being checked" to the longest reason must show that
//  reason whole with Delete still reachable.
//

import SwiftUI
import Testing
@testable import Virgo

#if os(macOS)
import AppKit

@Suite("Toybox song sheet state changes", .serialized)
@MainActor
struct ToyboxSongSheetStateChangeTests {
    private let fullViewport = CGSize(width: 760, height: 900)

    /// Rebuilds its content when `tick` changes — forces a full redraw.
    private final class RedrawTick: ObservableObject {
        @Published var tick = 0
    }

    private struct RedrawProbe<Content: View>: View {
        @ObservedObject var tick: RedrawTick
        @ViewBuilder let content: () -> Content

        var body: some View {
            content()
                .id(tick.tick)
        }
    }

    /// The gated checking-row harness: the loader itself (resolving only once
    /// the gate opens) and the mixed override that gives it to the Hard row.
    private struct GatedRowHarness {
        let loader: ChartPracticeStateLoader
        let rowLoaderOverride: (Chart) -> ChartPracticeStateLoader?
    }

    /// Hard row gated behind `gate` (resolving to `resolving`'s state); every
    /// other row preloaded so it renders enabled from the first frame.
    private func makeGatedHarness(
        fixture: SongSheetStandardFixture,
        gate: SongSheetFixtures.Gate,
        unresolved: Chart,
        resolving: Chart
    ) async throws -> GatedRowHarness {
        let others = await SongSheetFixtures.preloadedLoaders(
            for: [fixture.easy, fixture.medium, fixture.expert]
        )
        let gatedLoader = ChartPracticeStateLoader(
            resolver: { _ in ChartPracticeState.initial(chart: resolving) },
            wait: { await gate.wait() }
        )
        let mixedOverride: (Chart) -> ChartPracticeStateLoader? = { chart in
            chart.persistentModelID == unresolved.persistentModelID
                ? gatedLoader
                : others[chart.persistentModelID]
        }
        return GatedRowHarness(loader: gatedLoader, rowLoaderOverride: mixedOverride)
    }

    // MARK: - Delete during redraw

    @Test("redrawing the sheet after the song is gone does not crash")
    func redrawAfterSongDeletionDoesNotCrash() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try SongSheetFixtures.makeStandardFixture()
            let loaders = await SongSheetFixtures.preloadedLoaders(for: fixture.charts)
            let override = SongSheetFixtures.overrideLoaders(loaders)
            let tick = RedrawTick()
            let canvas = RedrawProbe(tick: tick) {
                SongSheetFixtures.sheetCanvas(
                    content: fixture.content, charts: fixture.charts,
                    log: SongSheetFixtures.HitLog(), rowLoaderOverride: override
                )
            }
            let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: fullViewport)
            defer { window.orderOut(nil) }

            _ = SongSheetHostedSupport.waitForSheetReady(window: window, hostingView: hostingView)

            fixture.context.delete(fixture.song)
            try fixture.context.save()
            tick.tick += 1

            let frames = SongSheetHostedSupport.waitFor(window: window, hostingView: hostingView) { frames in
                frames.contains { $0.label == "Play Easy" }
            }
            #expect(frames.contains { $0.label == "Thunder Beat: choose difficulty" })
            #expect(frames.contains { $0.identifier == "songSheetCloseButton" })
        }
    }

    // MARK: - A checking row resolving

    @Test("a checking row resolving to the longest reason shows it whole; Delete stays reachable")
    func checkingRowResolvesToLongestReason() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try SongSheetFixtures.makeStandardFixture()
            let gate = SongSheetFixtures.Gate()
            // The resolving reason is distinct from the expert row's, so the
            // assertion cannot be satisfied by a stale accessibility node.
            let distinctReason = "Can't play: odd time signature in bar 33"
            let resolving = try SongSheetFixtures.makeFatalChartWithCode(.unsupportedTimeSignature, bar: 32)
            let harness = try await makeGatedHarness(
                fixture: fixture, gate: gate, unresolved: fixture.hard, resolving: resolving
            )
            let canvas = SongSheetFixtures.sheetCanvas(
                content: fixture.content, charts: fixture.charts,
                log: SongSheetFixtures.HitLog(), rowLoaderOverride: harness.rowLoaderOverride
            )
            let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: fullViewport)
            defer { window.orderOut(nil) }

            // While being checked: the row renders normally with Play disabled.
            let loading = SongSheetHostedSupport.waitFor(window: window, hostingView: hostingView) { frames in
                frames.contains { $0.label == "Play Hard" }
            }
            #expect(loading.first { $0.label == "Play Hard" }?.isEnabled == false)
            #expect(!loading.contains { $0.label == distinctReason })

            // Drive the row's exact `.task` body: hosted mounts never
            // schedule `.task`, and their accessibility tree freezes after
            // in-place updates — so the loader transition is asserted on the
            // loader, and the post-resolution layout on a fresh mount.
            gate.open()
            await harness.loader.load(chart: fixture.hard)
            let state = harness.loader.state
            #expect(state.isResolved && !state.isPracticeEnabled)
            #expect(state.chipText == distinctReason)

            try assertResolvedReasonIsWhole(
                distinctReason: distinctReason, fixture: fixture, override: harness.rowLoaderOverride
            )
        }
    }

    /// Fresh mount with the row already resolved: the whole reason fits the
    /// sheet, the row shows no Play, and Delete stays reachable.
    private func assertResolvedReasonIsWhole(
        distinctReason: String,
        fixture: SongSheetStandardFixture,
        override: @escaping (Chart) -> ChartPracticeStateLoader?
    ) throws {
        let canvas = SongSheetFixtures.sheetCanvas(
            content: fixture.content, charts: fixture.charts,
            log: SongSheetFixtures.HitLog(), rowLoaderOverride: override
        )
        let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: fullViewport)
        defer { window.orderOut(nil) }
        let resolved = SongSheetHostedSupport.waitFor(window: window, hostingView: hostingView) { frames in
            frames.contains { $0.label == distinctReason }
        }
        let windowFrame = SongSheetHostedSupport.windowFrame(of: window, viewport: fullViewport)
        let sheetBounds = CGRect(origin: .zero, size: fullViewport).insetBy(dx: -2, dy: -2)
        let reasonRect = SongSheetHostedSupport.viewportRect(
            try #require(resolved.first { $0.label == distinctReason }).frame,
            windowFrame: windowFrame
        )
        #expect(sheetBounds.contains(reasonRect), "reason clipped: \(reasonRect)")
        #expect(!resolved.contains { $0.label == "Play Hard" }, "the resolved row shows no Play")
        let delete = try #require(resolved.first { $0.label == "Delete song…" }, "no Delete button")
        #expect(sheetBounds.contains(
            SongSheetHostedSupport.viewportRect(delete.frame, windowFrame: windowFrame)
        ))
    }
}
#endif
