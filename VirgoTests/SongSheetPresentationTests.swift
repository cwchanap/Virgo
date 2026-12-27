//
//  SongSheetPresentationTests.swift
//  VirgoTests
//
//  The Songs screen presents the Toybox song sheet (VIRGO-39): the grid
//  card's open control and a narrow row both present it for that song, Play
//  closes it and forwards exactly that row's chart, the preview ring starts
//  the clip through the card badge's path, and deleting the song in the same
//  context under the open sheet does not crash a redraw.
//

import AVFoundation
import Foundation
import SwiftUI
import Testing
@testable import Virgo

#if os(macOS)
import AppKit

@Suite("Song sheet presentation", .serialized)
@MainActor
struct SongSheetPresentationTests {
    private let gridViewport = CGSize(width: 1000, height: 700)
    private let rowsViewport = CGSize(width: 600, height: 700)

    private struct Host: View {
        @State private var searchText = ""
        let songs: [Song]
        let serverSongService: ServerSongService
        @ObservedObject var service: AudioPlaybackService
        let onChartSelect: (Chart) -> Void

        var body: some View {
            SongsTabView(
                allSongs: songs,
                serverSongs: [],
                serverSongService: serverSongService,
                searchText: $searchText,
                audioPlaybackService: service,
                onChartSelect: onChartSelect
            )
        }
    }

    private func mount(
        _ songs: [Song],
        viewport: CGSize,
        onChartSelect: @escaping (Chart) -> Void
    ) -> (window: NSWindow, hostingView: NSView) {
        let host = Host(
            songs: songs,
            serverSongService: ServerSongService(),
            service: AudioPlaybackService(startPlayback: { _ in false }),
            onChartSelect: onChartSelect
        )
        return SongSheetHostedSupport.mount(host, viewport: viewport)
    }

    /// Bounded yield polling for the sheet presented over the base window.
    private func presentedSheet(of window: NSWindow) async -> NSWindow? {
        let deadline = Date().addingTimeInterval(3)
        var sheet: NSWindow?
        while sheet == nil, Date() < deadline {
            sheet = window.attachedSheet
            if sheet == nil { await Task.yield() }
        }
        return sheet
    }

    /// Waits until the sheet's rows have all resolved — no timing resolver may
    /// still be in flight when a test ends or deletes the song.
    private func waitForSheetResolved(window: NSWindow, hostingView: NSView) async {
        _ = await SongSheetHostedSupport.waitForAsync(window: window, hostingView: hostingView) { frames in
            frames.first { $0.label == "Play Easy" }?.isEnabled == true
                && frames.contains { $0.label == SongSheetFixtures.unplayableExplanation }
        }
    }

    /// The base window's frame walk once the card open control has rendered.
    private func waitForCardOpenButton(
        window: NSWindow,
        hostingView: NSView,
        song: Song
    ) throws -> [HostedAccessibilityElementFrameInfo] {
        SongSheetHostedSupport.waitFor(window: window, hostingView: hostingView) { frames in
            frames.contains { $0.identifier == SongCard.cardPlayButtonID(for: song) }
        }
    }

    /// Clicks `identifier` inside the presented sheet window.
    private func clickInSheet(
        _ identifier: String,
        sheet: NSWindow,
        hostingView: NSView
    ) throws {
        let frames = SongSheetHostedSupport.waitFor(window: sheet, hostingView: hostingView) { frames in
            frames.contains { $0.identifier == identifier }
        }
        let element = try #require(
            frames.first { $0.identifier == identifier },
            "no \(identifier) in the sheet"
        )
        SongSheetHostedSupport.click(element.frame, in: sheet, viewport: hostingView.frame.size)
    }

    private func tearDown(window: NSWindow) {
        window.attachedSheet?.orderOut(nil)
        window.orderOut(nil)
    }

    // MARK: - Opening

    @Test("the card's open control presents the sheet for that song, and Close closes it")
    func cardOpensTheSheetAndCloseClosesIt() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try SongSheetFixtures.makeStandardFixture()
            let (window, hostingView) = mount([fixture.song], viewport: gridViewport) { _ in }
            defer { tearDown(window: window) }

            let frames = try waitForCardOpenButton(window: window, hostingView: hostingView, song: fixture.song)
            let open = try #require(
                frames.first { $0.identifier == SongCard.cardPlayButtonID(for: fixture.song) },
                "no card open control"
            )
            SongSheetHostedSupport.click(open.frame, in: window, viewport: gridViewport)

            let sheet = try #require(await presentedSheet(of: window), "the song sheet did not present")
            let sheetHostingView = try #require(sheet.contentView, "sheet has no content view")
            let sheetFrames = SongSheetHostedSupport.waitFor(window: sheet, hostingView: sheetHostingView) {
                $0.contains { $0.label == "Close Thunder Beat" }
                    && $0.contains { $0.identifier == "chartDifficultyEasy" }
            }
            // The presented content is THAT song's: its title in the labels,
            // one row per chart (the unplayable row has no Play control). The
            // fixture song has no preview file, so the ring is disabled.
            #expect(sheetFrames.contains { $0.label == "Close Thunder Beat" })
            #expect(sheetFrames.contains { $0.label == "No preview for Thunder Beat" })
            for difficulty in [Difficulty.easy, .medium, .hard] {
                #expect(sheetFrames.contains { $0.identifier == "chartDifficulty\(difficulty.rawValue)" })
            }
            #expect(!sheetFrames.contains { $0.identifier == "chartDifficultyExpert" })
            #expect(sheetFrames.contains { $0.label == SongSheetFixtures.unplayableExplanation })

            // Let the rows' resolvers finish before the test ends.
            await waitForSheetResolved(window: sheet, hostingView: sheetHostingView)
            try clickInSheet("songSheetCloseButton", sheet: sheet, hostingView: sheetHostingView)
            #expect(await waitUntilAsync { window.attachedSheet == nil }, "the sheet did not close")
        }
    }

    @Test("a narrow row presents the sheet for that song")
    func narrowRowOpensTheSheet() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try SongSheetFixtures.makeStandardFixture()
            let (window, hostingView) = mount([fixture.song], viewport: rowsViewport) { _ in }
            defer { tearDown(window: window) }

            let frames = SongSheetHostedSupport.waitFor(window: window, hostingView: hostingView) { frames in
                frames.contains { $0.identifier == DownloadedSongsView.rowViewID(for: fixture.song) }
            }
            let row = try #require(
                frames.first { $0.identifier == DownloadedSongsView.rowViewID(for: fixture.song) },
                "no narrow row"
            )
            SongSheetHostedSupport.click(row.frame, in: window, viewport: rowsViewport)

            let sheet = try #require(await presentedSheet(of: window), "the song sheet did not present")
            let sheetHostingView = try #require(sheet.contentView, "sheet has no content view")
            let sheetFrames = SongSheetHostedSupport.waitFor(window: sheet, hostingView: sheetHostingView) {
                $0.contains { $0.label == "Close Thunder Beat" }
            }
            #expect(sheetFrames.contains { $0.label == "Close Thunder Beat" })
            #expect(sheetFrames.contains { $0.identifier == "chartDifficultyEasy" })
            await waitForSheetResolved(window: sheet, hostingView: sheetHostingView)
        }
    }

    // MARK: - Play

    @Test("Play in the sheet closes it and forwards exactly that row's chart")
    func playFromTheSheetClosesAndForwards() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try SongSheetFixtures.makeStandardFixture()
            var selected: [Chart] = []
            let (window, hostingView) = mount([fixture.song], viewport: gridViewport) {
                selected.append($0)
            }
            defer { tearDown(window: window) }

            let frames = try waitForCardOpenButton(window: window, hostingView: hostingView, song: fixture.song)
            let open = try #require(
                frames.first { $0.identifier == SongCard.cardPlayButtonID(for: fixture.song) },
                "no card open control"
            )
            SongSheetHostedSupport.click(open.frame, in: window, viewport: gridViewport)

            let sheet = try #require(await presentedSheet(of: window), "the song sheet did not present")
            let sheetHostingView = try #require(sheet.contentView, "sheet has no content view")
            // Rows must render enabled: the resolvers resume only when this
            // test yields, so poll with yields, not runloop spins.
            let ready = await SongSheetHostedSupport.waitForAsync(
                window: sheet,
                hostingView: sheetHostingView
            ) { frames in
                frames.first { $0.label == "Play Easy" }?.isEnabled == true
            }
            let play = try #require(ready.first { $0.label == "Play Easy" }, "no resolved Play Easy")
            SongSheetHostedSupport.click(play.frame, in: sheet, viewport: sheetHostingView.frame.size)

            #expect(selected.map(\.persistentModelID) == [fixture.easy.persistentModelID])
            #expect(await waitUntilAsync { window.attachedSheet == nil }, "Play did not close the sheet")
        }
    }

    // MARK: - Preview

    /// One previewable song mounted in the grid, and its hand-released loader.
    private struct RingFixture {
        let loader: ControlledPlayerLoader
        let service: AudioPlaybackService
        let song: Song
        let clipPath: String
    }

    /// Mounts the grid's song with a preview the test releases by hand.
    private func mountRingFixture() throws -> RingFixture {
        let loader = ControlledPlayerLoader()
        let clipPath = try AudioPlaybackServiceTests().makeTemporaryWAVPath(durationSeconds: 1.0)
        let easy = SongSheetFixtures.makePlayedChart(difficulty: .easy, level: 30, noteCount: 8)
        let song = SwiftUICoverageFixtures.makeSong(
            title: "Ring Song",
            charts: [easy],
            previewFilePath: clipPath
        )
        TestContainer.shared.context.insert(song)
        song.charts.forEach { TestContainer.shared.context.insert($0) }
        try TestContainer.shared.context.save()
        return RingFixture(
            loader: loader,
            service: AudioPlaybackService(
                loadPlayer: { [loader] in try await loader.load($0) },
                startPlayback: { _ in true }
            ),
            song: song,
            clipPath: clipPath
        )
    }

    @Test("the sheet's preview ring starts that song's clip through the card badge's path")
    func sheetRingStartsTheClip() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try mountRingFixture()
            let loader = fixture.loader
            let (loaderService, song, clipPath) = (fixture.service, fixture.song, fixture.clipPath)
            defer { try? FileManager.default.removeItem(atPath: clipPath) }
            let host = Host(
                songs: [song],
                serverSongService: ServerSongService(),
                service: loaderService,
                onChartSelect: { _ in }
            )
            let (window, hostingView) = SongSheetHostedSupport.mount(host, viewport: gridViewport)
            defer {
                loaderService.stop()
                tearDown(window: window)
            }

            let frames = try waitForCardOpenButton(window: window, hostingView: hostingView, song: song)
            let open = try #require(
                frames.first { $0.identifier == SongCard.cardPlayButtonID(for: song) },
                "no card open control"
            )
            SongSheetHostedSupport.click(open.frame, in: window, viewport: gridViewport)

            let sheet = try #require(await presentedSheet(of: window), "the song sheet did not present")
            let sheetHostingView = try #require(sheet.contentView, "sheet has no content view")

            let ring = SongSheetHostedSupport.waitFor(window: sheet, hostingView: sheetHostingView) { frames in
                frames.contains { $0.label == "Preview Ring Song" }
            }
            let ringElement = try #require(
                ring.first { $0.label == "Preview Ring Song" },
                "no preview ring in the sheet"
            )
            SongSheetHostedSupport.click(ringElement.frame, in: sheet, viewport: sheetHostingView.frame.size)
            await loader.waitForRequest(path: clipPath)
            let player = try AVAudioPlayer(contentsOf: URL(fileURLWithPath: clipPath))
            await loader.succeed(path: clipPath, player: player)
            #expect(loaderService.isPlaying)

            // The sheet's ring follows the same live state as a card badge;
            // the update rides the loader's task hops, so poll with yields.
            let paused = await SongSheetHostedSupport.waitForAsync(
                window: sheet,
                hostingView: sheetHostingView
            ) { frames in
                frames.contains { $0.label == "Pause preview of Ring Song" }
            }
            #expect(paused.contains { $0.label == "Pause preview of Ring Song" })
            // No row resolver left in flight when the test ends.
            await SongSheetHostedSupport.waitForAsync(window: sheet, hostingView: sheetHostingView) { frames in
                frames.first { $0.label == "Play Easy" }?.isEnabled == true
            }
        }
    }

    // MARK: - Delete under the open sheet (B.4 geometry side)

    @Test("deleting the song in the same context under the open sheet does not crash a redraw")
    func deleteUnderTheOpenSheetDoesNotCrash() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try SongSheetFixtures.makeStandardFixture()
            // The test owns the service so it can nudge a redraw below.
            let service = AudioPlaybackService(startPlayback: { _ in false })
            let host = Host(
                songs: [fixture.song], serverSongService: ServerSongService(),
                service: service, onChartSelect: { _ in }
            )
            let (window, hostingView) = SongSheetHostedSupport.mount(host, viewport: gridViewport)
            defer { tearDown(window: window) }

            let frames = try waitForCardOpenButton(window: window, hostingView: hostingView, song: fixture.song)
            let open = try #require(
                frames.first { $0.identifier == SongCard.cardPlayButtonID(for: fixture.song) },
                "no card open control"
            )
            SongSheetHostedSupport.click(open.frame, in: window, viewport: gridViewport)
            let sheet = try #require(await presentedSheet(of: window), "the song sheet did not present")
            let sheetHostingView = try #require(sheet.contentView, "sheet has no content view")
            _ = SongSheetHostedSupport.waitFor(window: sheet, hostingView: sheetHostingView) {
                $0.contains { $0.label == "Close Thunder Beat" }
            }
            // All row resolvers finish BEFORE the delete cascade: an
            // in-flight resolver would read the cascade-detached notes.
            await waitForSheetResolved(window: sheet, hostingView: sheetHostingView)

            fixture.context.delete(fixture.song)
            try fixture.context.save()

            // The redraw nudge: the sheet's preview state reads this service,
            // so a published change re-runs the presenting body and re-derives
            // the presented sheet from the copied values alone.
            service.stop()
            let calm = await waitUntilSheetRedrawn(sheet: sheet, hostingView: sheetHostingView)
            #expect(isCopiedContentShown(calm), "the sheet stopped drawing its copied values")
        }
    }

    /// Bounded yield-based polling for the forced redraw: yields drain the
    /// loaders' task hops, the runloop spin drains the SwiftUI/AppKit update.
    private func waitUntilSheetRedrawn(
        sheet: NSWindow, hostingView: NSView
    ) async -> [HostedAccessibilityElementFrameInfo] {
        let deadline = Date().addingTimeInterval(3)
        var frames = hostedAccessibilityFrames(in: sheet, hostingView: hostingView)
        while !isCopiedContentShown(frames), Date() < deadline {
            await Task.yield()
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
            hostingView.layoutSubtreeIfNeeded()
            frames = hostedAccessibilityFrames(in: sheet, hostingView: hostingView)
        }
        return frames
    }

    /// The copied content: the title (on the Close control) and every row —
    /// the three Play controls and the unplayable row's long explanation
    /// (the expert row has no Play control to carry an identifier).
    private func isCopiedContentShown(_ frames: [HostedAccessibilityElementFrameInfo]) -> Bool {
        let playableRowIDs = ["Easy", "Medium", "Hard"].map { "chartDifficulty\($0)" }
        return frames.contains { $0.label == "Close Thunder Beat" }
            && playableRowIDs.allSatisfy { id in frames.contains { $0.identifier == id } }
            && frames.contains { $0.label == SongSheetFixtures.unplayableExplanation }
    }

    private func waitUntilAsync(_ condition: @escaping () -> Bool, timeout: TimeInterval = 3) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        var done = condition()
        while !done, Date() < deadline {
            await Task.yield()
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
            done = condition()
        }
        return done
    }
}
#endif
