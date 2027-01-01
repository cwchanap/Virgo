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
import SwiftData
import Testing
@testable import Virgo

#if os(macOS)
import AppKit

/// The Songs grid a presentation test mounts: the test's songs and its own
/// audio service, reporting chart selection back to the test.
private struct SongsGridHost: View {
    @State private var searchText = ""
    let songs: [Song]
    let serverSongService: ServerSongService
    @ObservedObject var service: AudioPlaybackService
    let onChartSelect: (Chart) -> Void
    var onShowScores: (ScoresSelection) -> Void = { _ in }

    var body: some View {
        SongsTabView(
            allSongs: songs,
            serverSongs: [],
            serverSongService: serverSongService,
            searchText: $searchText,
            audioPlaybackService: service,
            onChartSelect: onChartSelect,
            onShowScores: onShowScores
        )
    }
}

/// The same Songs screen fed by a live `@Query`, matching production's
/// `ContentView` wiring closely enough to observe an external store delete.
private struct LiveSongsGridHost: View {
    @Query private var songs: [Song]
    @State private var searchText = ""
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
            onChartSelect: onChartSelect,
            onShowScores: { _ in }
        )
    }
}

/// Bounded yield polling for a sheet presented over a base window.
@MainActor
private func presentedSheet(of window: NSWindow) async -> NSWindow? {
    let deadline = Date().addingTimeInterval(3)
    var sheet: NSWindow?
    while sheet == nil, Date() < deadline {
        sheet = window.attachedSheet
        if sheet == nil { await Task.yield() }
    }
    return sheet
}

/// Clicks the card's open control and returns the presented sheet with its
/// content view.
@MainActor
private func openCardSheet(
    window: NSWindow, hostingView: NSView, song: Song, viewport: CGSize
) async throws -> (sheet: NSWindow, contentView: NSView) {
    let frames = SongSheetHostedSupport.waitFor(window: window, hostingView: hostingView) { frames in
        frames.contains { $0.identifier == SongCard.cardPlayButtonID(for: song) }
    }
    let open = try #require(
        frames.first { $0.identifier == SongCard.cardPlayButtonID(for: song) },
        "no card open control"
    )
    SongSheetHostedSupport.click(open.frame, in: window, viewport: viewport)
    let sheet = try #require(await presentedSheet(of: window), "the song sheet did not present")
    let sheetHostingView = try #require(sheet.contentView, "sheet has no content view")
    return (sheet, sheetHostingView)
}

/// Synchronous playback-action probe: the preview tap either reaches this
/// service before the click returns or it never reached the service at all.
@MainActor
private final class PreviewToggleSpy: AudioPlaybackService {
    private(set) var toggleCalls = 0

    override func togglePlayback(for _: Song) {
        toggleCalls += 1
    }
}

/// The playing-clip harness behind the sheet's ring tests: one previewable
/// song in the mounted grid whose clip plays through the sheet's ring.
@MainActor
private enum RingHarness {
    /// The previewable song with its hand-released loader and service.
    struct Fixture {
        let loader: ControlledPlayerLoader
        let service: AudioPlaybackService
        let song: Song
        let clipPath: String
    }

    /// The fixture's grid mounted, its sheet open, and the clip playing
    /// (the ring reads "Pause preview of Ring Song").
    struct Playing {
        let fixture: Fixture
        let window: NSWindow
        let sheet: NSWindow
        let sheetHostingView: NSView
    }

    static func makeFixture(service: AudioPlaybackService? = nil) throws -> Fixture {
        let loader = ControlledPlayerLoader()
        let clipPath = try AudioPlaybackServiceTests().makeTemporaryWAVPath(durationSeconds: 1.0)
        var failed = true
        // Installed before any throwing step: a failure while building the
        // fixture must not leak the clip file.
        defer {
            if failed {
                try? FileManager.default.removeItem(atPath: clipPath)
            }
        }
        // More than one PLAYABLE row (plus the unplayable Expert): the
        // redraw-after-delete test proves a multi-row sheet keeps drawing
        // every copied row, including the unplayable explanation.
        let easy = SongSheetFixtures.makePlayedChart(difficulty: .easy, level: 30, noteCount: 8)
        let medium = SongSheetFixtures.makePlayedChart(difficulty: .medium, level: 50, noteCount: 12)
        let expert = try SongSheetFixtures.makeFatalChart(difficulty: .expert)
        let song = SwiftUICoverageFixtures.makeSong(
            title: "Ring Song",
            charts: [easy, medium, expert],
            previewFilePath: clipPath
        )
        TestContainer.shared.context.insert(song)
        song.charts.forEach { TestContainer.shared.context.insert($0) }
        try TestContainer.shared.context.save()
        failed = false
        return Fixture(
            loader: loader,
            service: service ?? AudioPlaybackService(
                loadPlayer: { [loader] in try await loader.load($0) },
                startPlayback: { _ in true }
            ),
            song: song,
            clipPath: clipPath
        )
    }

    /// Mounts the fixture's grid, opens its sheet, and plays the clip
    /// through the ring. Cleanup for every step that can throw is
    /// installed BEFORE that step: a failure here must not leak the clip
    /// file, leave the service playing, or leave the window mounted.
    static func openPlaying(viewport: CGSize) async throws -> Playing {
        let fixture = try makeFixture()
        var failed = true
        defer {
            if failed {
                fixture.service.stop()
                try? FileManager.default.removeItem(atPath: fixture.clipPath)
            }
        }
        let (window, hostingView) = SongSheetHostedSupport.mount(
            SongsGridHost(
                songs: [fixture.song],
                serverSongService: ServerSongService(),
                service: fixture.service,
                onChartSelect: { _ in }
            ),
            viewport: viewport
        )
        // Installed immediately after the window exists, before the next
        // throwing step: a failure after mounting must not leave the
        // window open.
        defer {
            if failed {
                window.attachedSheet?.orderOut(nil)
                window.orderOut(nil)
            }
        }
        let (sheet, sheetHostingView) = try await openCardSheet(
            window: window, hostingView: hostingView, song: fixture.song, viewport: viewport
        )
        let ringElement = try #require(
            SongSheetHostedSupport.waitFor(window: sheet, hostingView: sheetHostingView) { frames in
                frames.contains { $0.label == "Preview Ring Song" }
            }.first { $0.label == "Preview Ring Song" },
            "no preview ring in the sheet"
        )
        SongSheetHostedSupport.click(ringElement.frame, in: sheet, viewport: sheetHostingView.frame.size)
        await fixture.loader.waitForRequest(path: fixture.clipPath)
        let player = try AVAudioPlayer(contentsOf: URL(fileURLWithPath: fixture.clipPath))
        await fixture.loader.succeed(path: fixture.clipPath, player: player)
        // The sheet's ring follows the same live state as a card badge; the
        // update rides the loader's task hops, so poll with yields.
        _ = await SongSheetHostedSupport.waitForAsync(window: sheet, hostingView: sheetHostingView) { frames in
            frames.contains { $0.label == "Pause preview of Ring Song" }
        }
        failed = false
        return Playing(
            fixture: fixture, window: window,
            sheet: sheet, sheetHostingView: sheetHostingView
        )
    }
}

@Suite("Song sheet presentation", .serialized)
@MainActor
struct SongSheetPresentationTests {
    private let gridViewport = CGSize(width: 1000, height: 700)
    private let rowsViewport = CGSize(width: 600, height: 700)

    private func mount(
        _ songs: [Song],
        viewport: CGSize,
        onShowScores: @escaping (ScoresSelection) -> Void = { _ in },
        onChartSelect: @escaping (Chart) -> Void
    ) -> (window: NSWindow, hostingView: NSView) {
        let host = SongsGridHost(
            songs: songs,
            serverSongService: ServerSongService(),
            service: AudioPlaybackService(startPlayback: { _ in false }),
            onChartSelect: onChartSelect,
            onShowScores: onShowScores
        )
        return SongSheetHostedSupport.mount(host, viewport: viewport)
    }

    /// Waits until the sheet's rows have all resolved — no timing resolver may
    /// still be in flight when a test ends or deletes the song.
    private func waitForSheetResolved(window: NSWindow, hostingView: NSView) async {
        _ = await SongSheetHostedSupport.waitForAsync(window: window, hostingView: hostingView) { frames in
            frames.first { $0.label == "Play Easy" }?.isEnabled == true
                && frames.contains { $0.label == SongSheetFixtures.unplayableExplanation }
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

            let (sheet, sheetHostingView) = try await openCardSheet(
                window: window, hostingView: hostingView, song: fixture.song, viewport: gridViewport
            )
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
            #expect(
                await SongSheetHostedSupport.waitUntil { window.attachedSheet == nil },
                "the sheet did not close"
            )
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

            let (sheet, sheetHostingView) = try await openCardSheet(
                window: window, hostingView: hostingView, song: fixture.song, viewport: gridViewport
            )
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
            #expect(
                await SongSheetHostedSupport.waitUntil { window.attachedSheet == nil },
                "Play did not close the sheet"
            )
        }
    }

    @Test("Play resolved before an external delete does not forward the deleted chart or open scores")
    func resolvedPlayDoesNotForwardAfterExternalDelete() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try SongSheetFixtures.makeStandardFixture()
            try fixture.context.save()
            var selected: [Chart] = []
            var shownScores: [ScoresSelection] = []
            let (window, hostingView) = mount(
                [fixture.song], viewport: gridViewport,
                onShowScores: { shownScores.append($0) },
                onChartSelect: { selected.append($0) }
            )
            defer { tearDown(window: window) }

            let (sheet, sheetHostingView) = try await openCardSheet(
                window: window, hostingView: hostingView, song: fixture.song, viewport: gridViewport
            )
            let ready = await SongSheetHostedSupport.waitForAsync(
                window: sheet,
                hostingView: sheetHostingView
            ) { frames in
                frames.first { $0.label == "Play Easy" }?.isEnabled == true
            }
            let play = try #require(ready.first { $0.label == "Play Easy" }, "no resolved Play Easy")
            let trophy = try #require(
                ready.first { $0.label == "Best score 204,310. Show scores for Easy." },
                "no resolved Easy trophy"
            )

            let deleted = await ServerSongStatusManager()
                .deleteLocalSong(fixture.song, container: TestContainer.shared.container)
            #expect(deleted)
            #expect(!SongRelationshipLoader.hasStoreRow(fixture.easy))

            // This host's input array intentionally does not update: the click reaches
            // the same already-resolved control in the still-open sheet, isolating the
            // action guard from the live-query dismissal covered below.
            SongSheetHostedSupport.click(play.frame, in: sheet, viewport: sheetHostingView.frame.size)
            SongSheetHostedSupport.click(trophy.frame, in: sheet, viewport: sheetHostingView.frame.size)

            #expect(selected.isEmpty, "a deleted chart reached gameplay")
            #expect(shownScores.isEmpty, "a deleted chart's scores were opened")
        }
    }

    @Test("an external delete dismisses the open sheet from the live library query")
    func externalDeleteDismissesOpenSheet() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try SongSheetFixtures.makeStandardFixture()
            try fixture.context.save()
            let host = LiveSongsGridHost(
                serverSongService: ServerSongService(),
                service: AudioPlaybackService(startPlayback: { _ in false }),
                onChartSelect: { _ in }
            )
            .modelContainer(TestContainer.shared.container)
            let (window, hostingView) = SongSheetHostedSupport.mount(host, viewport: gridViewport)
            defer { tearDown(window: window) }

            let (sheet, sheetHostingView) = try await openCardSheet(
                window: window, hostingView: hostingView, song: fixture.song, viewport: gridViewport
            )
            await waitForSheetResolved(window: sheet, hostingView: sheetHostingView)

            let deleted = await ServerSongStatusManager()
                .deleteLocalSong(fixture.song, container: TestContainer.shared.container)
            #expect(deleted)
            #expect(
                await SongSheetHostedSupport.waitUntil { window.attachedSheet == nil },
                "the sheet stayed open after its song disappeared from the library"
            )
        }
    }

    @Test("the preview ring does not start a deleted song's clip")
    func previewDoesNotStartAfterExternalDelete() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let toggleSpy = PreviewToggleSpy()
            let fixture = try RingHarness.makeFixture(service: toggleSpy)
            defer {
                fixture.service.stop()
                try? FileManager.default.removeItem(atPath: fixture.clipPath)
            }
            let (window, hostingView) = SongSheetHostedSupport.mount(
                SongsGridHost(
                    songs: [fixture.song],
                    serverSongService: ServerSongService(),
                    service: fixture.service,
                    onChartSelect: { _ in }
                ),
                viewport: gridViewport
            )
            defer { tearDown(window: window) }

            let (sheet, sheetHostingView) = try await openCardSheet(
                window: window, hostingView: hostingView, song: fixture.song, viewport: gridViewport
            )
            let ready = await SongSheetHostedSupport.waitForAsync(
                window: sheet,
                hostingView: sheetHostingView
            ) { frames in
                frames.contains { $0.label == "Preview Ring Song" }
            }
            let ring = try #require(ready.first { $0.label == "Preview Ring Song" }, "no preview ring")

            // A live tap reaches the same double synchronously — no loader
            // task hop can make this assertion pass after the fact.
            SongSheetHostedSupport.click(ring.frame, in: sheet, viewport: sheetHostingView.frame.size)
            #expect(toggleSpy.toggleCalls == 1, "a live preview tap did not reach the playback service")

            let deleted = await ServerSongStatusManager()
                .deleteLocalSong(fixture.song, container: TestContainer.shared.container)
            #expect(deleted)
            #expect(!SongRelationshipLoader.hasStoreRow(fixture.song))

            let staleFrames = await SongSheetHostedSupport.waitForAsync(
                window: sheet,
                hostingView: sheetHostingView
            ) { frames in
                frames.contains { $0.label == "Preview Ring Song" }
            }
            let staleRing = try #require(
                staleFrames.first { $0.label == "Preview Ring Song" },
                "the deleted song's preview ring did not redraw"
            )
            let callsBeforeStaleTap = toggleSpy.toggleCalls
            SongSheetHostedSupport.click(staleRing.frame, in: sheet, viewport: sheetHostingView.frame.size)
            #expect(
                toggleSpy.toggleCalls == callsBeforeStaleTap,
                "a deleted song's preview tap reached the playback service"
            )
        }
    }

    // MARK: - Preview

    @Test("the sheet's preview ring starts that song's clip through the card badge's path")
    func sheetRingStartsTheClip() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let harness = try await RingHarness.openPlaying(viewport: gridViewport)
            defer {
                harness.fixture.service.stop()
                try? FileManager.default.removeItem(atPath: harness.fixture.clipPath)
            }
            defer { tearDown(window: harness.window) }
            #expect(harness.fixture.service.isPlaying)
            // No row resolver left in flight when the test ends.
            await SongSheetHostedSupport.waitForAsync(
                window: harness.sheet,
                hostingView: harness.sheetHostingView
            ) { frames in
                frames.first { $0.label == "Play Easy" }?.isEnabled == true
            }
        }
    }

    // MARK: - Delete under the open sheet (B.4 geometry side)

    @Test("deleting the song in the same context under the open sheet does not crash a redraw")
    func deleteUnderTheOpenSheetDoesNotCrash() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            // The clip PLAYS through the sheet's ring before the delete, so
            // the ring reads "Pause preview of Ring Song" — a state the
            // post-delete redraw must observably move away from.
            let harness = try await RingHarness.openPlaying(viewport: gridViewport)
            defer {
                harness.fixture.service.stop()
                try? FileManager.default.removeItem(atPath: harness.fixture.clipPath)
            }
            defer { tearDown(window: harness.window) }
            // All row resolvers finish BEFORE the delete cascade: an
            // in-flight resolver would read the cascade-detached notes.
            await SongSheetHostedSupport.waitForAsync(
                window: harness.sheet,
                hostingView: harness.sheetHostingView
            ) { frames in
                frames.first { $0.label == "Play Easy" }?.isEnabled == true
            }

            TestContainer.shared.context.delete(harness.fixture.song)
            try TestContainer.shared.context.save()

            // The observable redraw proof: stop() flips the service's
            // published state, and the ring's label can only fall back from
            // the playing wording to the idle "Preview Ring Song" if the
            // presenting body re-ran AFTER the deletion — the sheet
            // re-derives from the copied values plus this live service state
            // alone.
            harness.fixture.service.stop()
            let calm = await SongSheetHostedSupport.waitUntilSheetFrames(
                { $0.contains { $0.label == "Preview Ring Song" } },
                window: harness.sheet, hostingView: harness.sheetHostingView
            )
            #expect(
                calm.contains { $0.label == "Preview Ring Song" },
                "the sheet's body never re-ran after the deletion"
            )
            // That redraw still draws the copied values: title, rows, and
            // the unplayable row's explanation.
            #expect(calm.contains { $0.label == "Close Ring Song" }, "the sheet stopped drawing its copied title")
            #expect(
                calm.contains { $0.identifier == "chartDifficultyEasy" },
                "the sheet stopped drawing its copied rows"
            )
            #expect(
                calm.contains { $0.label == SongSheetFixtures.unplayableExplanation },
                "the sheet stopped drawing its copied unplayable explanation"
            )
        }
    }
}
#endif
