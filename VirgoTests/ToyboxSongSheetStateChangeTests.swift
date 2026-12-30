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
            ZStack(alignment: .topTrailing) {
                content()
                    .id(tick.tick)
                Text("redraw tick \(tick.tick)")
                    .font(.system(size: 1))
                    .opacity(0.01)
                    .frame(width: 1, height: 1)
                    .accessibilityLabel("redraw tick \(tick.tick)")
            }
        }
    }

    /// The state the mounted row's loader resolves to when the test opens
    /// the gate — `.loading` until then, so the row keeps the checking look.
    @MainActor
    private final class ControlledResolution {
        var state = ChartPracticeState.loading
    }

    /// Hard row gated behind `gate` (resolving to the state the test installs
    /// in `resolution`); every other row preloaded so it renders enabled from
    /// the first frame. Returns the mixed `rowLoaderOverride` (which retains
    /// the gated loader).
    private func makeGatedOverride(
        fixture: SongSheetStandardFixture,
        gate: SongSheetFixtures.Gate,
        resolution: ControlledResolution,
        unresolved: Chart
    ) async throws -> (Chart) -> ChartPracticeStateLoader? {
        let others = await SongSheetFixtures.preloadedLoaders(
            for: [fixture.easy, fixture.medium, fixture.expert]
        )
        let gatedLoader = ChartPracticeStateLoader(
            resolver: { _ in resolution.state },
            wait: { await gate.wait() }
        )
        return { chart in
            chart.persistentModelID == unresolved.persistentModelID
                ? gatedLoader
                : others[chart.persistentModelID]
        }
    }

    @Test("compact 390 filled: a checking row resolving to the longest reason shows it whole; Delete reachable")
    func checkingRowResolvesToLongestReasonAtCompactFilledWidth() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try SongSheetFixtures.makeStandardFixture()
            let gate = SongSheetFixtures.Gate()
            // Every path out of this test opens the gate: a parked waiter
            // must never outlive it (checked-continuation misuse).
            defer { gate.open() }
            let resolution = ControlledResolution()
            let longestReason = SongSheetFixtures.unplayableExplanation
            let resolving = try SongSheetFixtures.makeFatalChartWithCode(.malformedTimeSignature, bar: 33)
            let override = try await makeGatedOverride(
                fixture: fixture, gate: gate, resolution: resolution, unresolved: fixture.hard
            )
            let compactViewport = CGSize(width: 390, height: 1000)
            let canvas = SongSheetFixtures.sheetCanvas(
                prepared: fixture.prepared,
                log: SongSheetFixtures.HitLog(),
                isCompactWidth: true,
                rowLoaderOverride: override
            )
            let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: compactViewport)
            defer { window.orderOut(nil) }

            // While being checked: the row renders normally with Play
            // disabled, and only the expert row shows the reason so far.
            let loading = SongSheetHostedSupport.waitFor(window: window, hostingView: hostingView) { frames in
                frames.contains { $0.label == "Play Hard" }
            }
            #expect(loading.first { $0.label == "Play Hard" }?.isEnabled == false)
            #expect(loading.filter { $0.label == longestReason }.count == 1)

            // Make THE MOUNTED row resolve: install the fatal state, then
            // open the gate — the row's own task picks it up; no second sheet.
            resolution.state = ChartPracticeState.initial(chart: resolving)
            gate.open()

            let frames = await SongSheetHostedSupport.waitForAsync(window: window, hostingView: hostingView) { frames in
                !frames.contains { $0.label == "Play Hard" }
                    && frames.filter { $0.label == longestReason }.count == 2
            }
            let windowFrame = SongSheetHostedSupport.windowFrame(of: window, viewport: compactViewport)
            let sheetBounds = CGRect(origin: .zero, size: compactViewport).insetBy(dx: -2, dy: -2)
            // Every reason frame sits whole inside the filled compact sheet.
            for reason in frames.filter({ $0.label == longestReason }) {
                #expect(
                    sheetBounds.contains(SongSheetHostedSupport.viewportRect(reason.frame, windowFrame: windowFrame)),
                    "reason clipped: \(reason.frame)"
                )
            }
            #expect(!frames.contains { $0.label == "Play Hard" }, "the resolved row shows no Play")
            let delete = try #require(frames.first { $0.label == "Delete song…" }, "no Delete button")
            #expect(
                sheetBounds.contains(SongSheetHostedSupport.viewportRect(delete.frame, windowFrame: windowFrame)),
                "Delete not reachable: \(delete.frame)"
            )
        }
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
                    prepared: fixture.prepared,
                    log: SongSheetFixtures.HitLog(), rowLoaderOverride: override
                )
            }
            let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: fullViewport)
            defer { window.orderOut(nil) }

            _ = SongSheetHostedSupport.waitForSheetReady(window: window, hostingView: hostingView)

            fixture.context.delete(fixture.song)
            try fixture.context.save()
            tick.tick += 1

            let frames = await SongSheetHostedSupport.waitForAsync(window: window, hostingView: hostingView) { frames in
                frames.contains { $0.label == "redraw tick 1" || $0.value == "redraw tick 1" }
                    && frames.contains { $0.label == "Play Easy" }
            }
            #expect(frames.contains { $0.label == "redraw tick 1" || $0.value == "redraw tick 1" })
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
            // Every path out of this test opens the gate: a parked waiter
            // must never outlive it (checked-continuation misuse).
            defer { gate.open() }
            let resolution = ControlledResolution()
            // The resolving reason is the LONGEST one — the malformed time
            // signature naming bar 34, the same string the preloaded expert
            // row already shows. The wait therefore keys on the mounted row's
            // Play disappearing AND the reason count rising to two, which a
            // stale accessibility node cannot satisfy.
            let longestReason = SongSheetFixtures.unplayableExplanation
            let resolving = try SongSheetFixtures.makeFatalChartWithCode(.malformedTimeSignature, bar: 33)
            let override = try await makeGatedOverride(
                fixture: fixture, gate: gate, resolution: resolution, unresolved: fixture.hard
            )
            let canvas = SongSheetFixtures.sheetCanvas(
                prepared: fixture.prepared,
                log: SongSheetFixtures.HitLog(), rowLoaderOverride: override
            )
            let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: fullViewport)
            defer { window.orderOut(nil) }

            // While being checked: the row renders normally with Play
            // disabled, and only the expert row shows the reason so far.
            let loading = SongSheetHostedSupport.waitFor(window: window, hostingView: hostingView) { frames in
                frames.contains { $0.label == "Play Hard" }
            }
            #expect(loading.first { $0.label == "Play Hard" }?.isEnabled == false)
            #expect(loading.filter { $0.label == longestReason }.count == 1)

            // Make THE MOUNTED row resolve: install the fatal state, then
            // open the gate — the row's own task picks it up; no second sheet.
            resolution.state = ChartPracticeState.initial(chart: resolving)
            gate.open()

            // Bounded spin (yields, no sleeps) until the mounted row's own
            // task resolves the loader and shows the reason.
            let frames = await SongSheetHostedSupport.waitForAsync(window: window, hostingView: hostingView) { frames in
                !frames.contains { $0.label == "Play Hard" }
                    && frames.filter { $0.label == longestReason }.count == 2
            }
            let windowFrame = SongSheetHostedSupport.windowFrame(of: window, viewport: fullViewport)
            let sheetBounds = CGRect(origin: .zero, size: fullViewport).insetBy(dx: -2, dy: -2)
            // Every reason frame (the expert's and the resolved row's own)
            // sits whole inside the sheet.
            for reason in frames.filter({ $0.label == longestReason }) {
                #expect(
                    sheetBounds.contains(SongSheetHostedSupport.viewportRect(reason.frame, windowFrame: windowFrame)),
                    "reason clipped: \(reason.frame)"
                )
            }
            #expect(!frames.contains { $0.label == "Play Hard" }, "the resolved row shows no Play")
            let delete = try #require(frames.first { $0.label == "Delete song…" }, "no Delete button")
            #expect(sheetBounds.contains(
                SongSheetHostedSupport.viewportRect(delete.frame, windowFrame: windowFrame)
            ))
        }
    }
}
#endif
