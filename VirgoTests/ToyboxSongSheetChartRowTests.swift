//
//  ToyboxSongSheetChartRowTests.swift
//  VirgoTests
//
//  Hosted behaviour of the song sheet's chart row (VIRGO-39): Play passes
//  exactly that row's chart and is disabled while its timing is being
//  checked; an unplayable row has no Play, shows the reason chip verbatim and
//  a dashed outline; the trophy control appears with attempts; identifiers and
//  tooltips match the spec; row PNG artifacts in Light and Dark.
//

import SwiftUI
import Testing
@testable import Virgo

#if os(macOS)
import AppKit

@Suite("Toybox song sheet chart row", .serialized)
@MainActor
struct ToyboxSongSheetChartRowTests {
    private let wideViewport = CGSize(width: 560, height: 96)
    private let tallViewport = CGSize(width: 560, height: 170)

    /// One PNG artifact case: view, raster size and file-name prefix.
    private struct ArtifactCase {
        let name: String
        let view: AnyView
        let size: CGSize
    }

    private func entry(_ content: SongSheetContent, difficulty: Difficulty) throws -> SongSheetChartEntry {
        try #require(content.charts.first { $0.difficulty == difficulty })
    }

    private func rowCanvas(
        _ entry: SongSheetChartEntry,
        chart: Chart,
        log: SongSheetFixtures.HitLog,
        loader: ChartPracticeStateLoader? = nil,
        viewport: CGSize
    ) -> some View {
        SongSheetChartRow(
            entry: entry,
            chart: chart,
            onPlay: { log.played.append(chart) },
            onScores: { log.scores.append(chart) },
            loader: loader
        )
        .frame(width: viewport.width, height: viewport.height)
        .toyboxSurface()
    }

    /// Light raster of one row for the outline-pixel assertions.
    private func rasterRow(
        _ entry: SongSheetChartEntry,
        chart: Chart,
        log: SongSheetFixtures.HitLog
    ) async throws -> RasterBitmap {
        try rasterizeHostedView(
            rowCanvas(entry, chart: chart, log: log, viewport: tallViewport),
            size: tallViewport,
            colorScheme: .light
        )
    }

    /// Outline-band pixels down the straight part of the left edge. Column 1
    /// lies inside the row's 3pt stroke whether the dash there is present or
    /// not. Scanning the whole straight segment makes the dashed test
    /// independent of where the 6/5pt dash pattern happens to start.
    private func outlineSamples(_ bitmap: RasterBitmap, slab: CGRect) -> [RasterPixel] {
        let x = 1
        let top = Int(slab.minY) + 20
        let bottom = Int(slab.maxY) - 20
        guard bottom >= top else { return [] }
        return (top...bottom).map { y in
            bitmap.pixel(at: y * bitmap.width + x)
        }
    }

    // MARK: - Play

    @Test("a plain inserted chart, and one carrying manual notes, resolve playable")
    func fixturePlainChartResolvesPlayable() throws {
        let easy = SwiftUICoverageFixtures.makeChart(difficulty: .easy, level: 30)
        let context = TestContainer.isolatedContainer().context
        context.insert(easy)
        let noted = SongSheetFixtures.makePlayedChart(difficulty: .medium, level: 50, noteCount: 12)
        context.insert(noted)
        try context.save()
        #expect(ChartPracticeState.resolve(chart: easy).isPracticeEnabled)
        // The played-chart fixture (non-zero note counts) must stay playable.
        #expect(noted.notesCount == 12)
        #expect(ChartPracticeState.resolve(chart: noted).isPracticeEnabled)
    }

    @Test("Play passes exactly that row's chart, with its identifier and tooltip")
    func playPassesItsOwnChart() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let easy = SwiftUICoverageFixtures.makeChart(difficulty: .easy, level: 30)
            let medium = SwiftUICoverageFixtures.makeChart(difficulty: .medium)
            let content = try SongSheetFixtures.makeContent(charts: [easy, medium])
            let log = SongSheetFixtures.HitLog()
            // Preload the row's loader: mounted-hosted resolution is polled
            // by the gated loading test, and this test pins the tap wiring.
            let loader = ChartPracticeStateLoader()
            await loader.load(chart: easy)
            let canvas = rowCanvas(
                try entry(content, difficulty: .easy), chart: easy, log: log,
                loader: loader, viewport: wideViewport
            )
            let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: wideViewport)
            defer { window.orderOut(nil) }

            let frames = SongSheetHostedSupport.waitFor(window: window, hostingView: hostingView) { frames in
                frames.contains { $0.label == "Play Easy" }
            }
            let play = try #require(frames.first { $0.label == "Play Easy" }, "no Play Easy element")
            #expect(play.isEnabled == true)
            #expect(play.identifier == "chartDifficultyEasy")
            #expect(play.help == "Play Easy")

            SongSheetHostedSupport.click(play.frame, in: window, viewport: wideViewport)
            #expect(log.played.map(\.persistentModelID) == [easy.persistentModelID])
            #expect(log.played.first?.persistentModelID != medium.persistentModelID)
        }
    }

    @Test("the informational parts read once each: level tile, note count, name")
    func informationalPartsExposeSingleLabels() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let easy = SongSheetFixtures.makePlayedChart(difficulty: .easy, level: 30, noteCount: 8)
            let content = try SongSheetFixtures.makeContent(charts: [easy])
            let canvas = rowCanvas(
                try entry(content, difficulty: .easy), chart: easy,
                log: SongSheetFixtures.HitLog(), viewport: wideViewport
            )
            let dump = hostedAccessibilityLabels(of: canvas, viewport: wideViewport)
            for label in ["Play Easy", "Level 30", "8 notes"] {
                #expect(
                    dump.labels.contains(label),
                    "missing “\(label)”; tree exposed: \(dump.nodeKinds)"
                )
            }
            // The plain name Text carries its string as a value, read once.
            #expect(dump.values.contains("Easy"), "got values \(dump.values)")
        }
    }

    // MARK: - Unplayable

    @Test("an unplayable row has no Play, no note count and no trophy control, even with a best score")
    func unplayableRowShowsReasonOnly() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            // Timing-fatal WITH a best score: neither the chip nor the note
            // count may appear (spec table: both are “no” when not playable).
            let expert = try SongSheetFixtures.makeFatalChart(difficulty: .expert)
            expert.bestScore = 204310
            let content = try SongSheetFixtures.makeContent(charts: [expert])
            let log = SongSheetFixtures.HitLog()
            let canvas = rowCanvas(
                try entry(content, difficulty: .expert), chart: expert, log: log, viewport: tallViewport
            )
            let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: tallViewport)
            defer { window.orderOut(nil) }

            let frames = SongSheetHostedSupport.waitFor(window: window, hostingView: hostingView) { frames in
                frames.contains { $0.label == SongSheetFixtures.unplayableExplanation }
            }
            // No Play control, no trophy control, and NO note count of any
            // number on an unplayable row (unavailable rows hide the count,
            // whatever the fixture's note total is).
            #expect(!frames.contains { $0.label == "Play Expert" })
            #expect(!frames.contains { $0.label == "Best score 204,310. Show scores for Expert." })
            #expect(!frames.contains { $0.identifier == "chartScoresExpert" })
            #expect(!frames.contains { $0.label.hasSuffix(" notes") })
            // The reason chip is there; VoiceOver reads the long explanation.
            #expect(frames.contains { $0.label == SongSheetFixtures.unplayableExplanation })
            #expect(log.played.isEmpty && log.scores.isEmpty)
        }
    }

    @Test("a practice-only row shows the dash chip with its spec label")
    func practiceOnlyRowShowsDashChip() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let medium = SongSheetFixtures.makePlayedChart(difficulty: .medium, level: 50, noteCount: 12)
            let inserted = try SongSheetFixtures.insertSong(charts: [medium])
            let attempt = ScoreRecord(
                score: 1500, maxCombo: 12, accuracy: 90, speedMultiplier: 0.75,
                playedAt: Date(), chart: medium
            )
            inserted.context.insert(attempt)
            try inserted.context.save()
            let content = SongSheetContent(song: inserted.song)
            let log = SongSheetFixtures.HitLog()
            let canvas = rowCanvas(
                try entry(content, difficulty: .medium), chart: medium, log: log, viewport: wideViewport
            )
            let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: wideViewport)
            defer { window.orderOut(nil) }

            let frames = SongSheetHostedSupport.waitFor(window: window, hostingView: hostingView) { frames in
                frames.contains { $0.label == "No best score yet. Show scores for Medium." }
            }
            let trophy = try #require(
                frames.first { $0.label == "No best score yet. Show scores for Medium." },
                "no practice-only trophy control"
            )
            #expect(trophy.identifier == "chartScoresMedium")
            #expect(trophy.help == trophy.label)
            let play = try #require(frames.first { $0.label == "Play Medium" }, "no Play Medium element")
            let notes = try #require(frames.first { $0.label == "12 notes" }, "no note-count element")
            // Wide rows keep the trophy on the trailing control side: after
            // the flexible space, immediately before Play and on its line.
            #expect(trophy.frame.minX > notes.frame.maxX, "trophy did not move after the note count")
            #expect(trophy.frame.maxX <= play.frame.minX + 1, "trophy is not next to Play")
            #expect(abs(trophy.frame.midY - play.frame.midY) <= 1, "trophy and Play are not on one line")
            SongSheetHostedSupport.click(trophy.frame, in: window, viewport: wideViewport)
            #expect(log.scores.map(\.persistentModelID) == [medium.persistentModelID])
        }
    }

    @Test("a row whose timing is still being checked renders Play disabled, inert to clicks")
    func loadingRowDisablesPlay() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let hard = SwiftUICoverageFixtures.makeChart(difficulty: .hard)
            let content = try SongSheetFixtures.makeContent(charts: [hard])
            let log = SongSheetFixtures.HitLog()
            let gate = SongSheetFixtures.Gate()
            // Every path out of this test opens the gate: a parked waiter
            // must never outlive it (checked-continuation misuse).
            defer { gate.open() }
            let canvas = rowCanvas(
                try entry(content, difficulty: .hard),
                chart: hard,
                log: log,
                loader: ChartPracticeStateLoader(wait: { await gate.wait() }),
                viewport: wideViewport
            )
            let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: wideViewport)
            defer { window.orderOut(nil) }

            let frames = SongSheetHostedSupport.waitFor(window: window, hostingView: hostingView) { frames in
                frames.contains { $0.label == "Play Hard" }
            }
            let play = try #require(frames.first { $0.label == "Play Hard" }, "no Play while checking")
            #expect(play.isEnabled == false, "Play must be disabled while timing is unresolved")
            #expect(play.identifier == "chartDifficultyHard")

            SongSheetHostedSupport.click(play.frame, in: window, viewport: wideViewport)
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            #expect(log.played.isEmpty, "a press on a checking row's Play does nothing")
        }
    }

    // MARK: - Dashed outline (pixels)

    @Test("the unplayable row's outline is dashed where the playable one is solid")
    func dashedOutlineOnlyOnUnplayableRows() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let easy = SwiftUICoverageFixtures.makeChart(difficulty: .easy, level: 30)
            let expert = try SongSheetFixtures.makeFatalChart(difficulty: .expert)
            let content = try SongSheetFixtures.makeContent(charts: [easy, expert])
            let log = SongSheetFixtures.HitLog()
            let playable = try await rasterRow(try entry(content, difficulty: .easy), chart: easy, log: log)
            let unplayable = try await rasterRow(try entry(content, difficulty: .expert), chart: expert, log: log)

            // The row slab is the card-coloured region on the ground: its
            // bounding box's left edge is the outline under test.
            let playableSlab = try #require(
                SongSheetHostedSupport.cardBounds(of: playable, cardColor: SongSheetHostedSupport.lightCard),
                "no slab in playable render"
            )
            let unplayableSlab = try #require(
                SongSheetHostedSupport.cardBounds(of: unplayable, cardColor: SongSheetHostedSupport.lightCard),
                "no slab in unplayable render"
            )
            // Solid: every sample on the playable edge is the ink outline.
            let playableSamples = outlineSamples(playable, slab: playableSlab)
            #expect(!playableSamples.isEmpty, "the playable slab shrank below the outline samples")
            #expect(
                playableSamples.allSatisfy {
                    SongSheetHostedSupport.channelDelta($0, SongSheetHostedSupport.lightOutline) <= 60
                },
                "playable row outline must be solid; got \(playableSamples)"
            )
            // Dashed: the unplayable edge interrupts between outline and the
            // card fill beneath the inset stroke (CSS borders clip that way).
            let unplayableSamples = outlineSamples(unplayable, slab: unplayableSlab)
            #expect(!unplayableSamples.isEmpty, "the unplayable slab shrank below the outline samples")
            #expect(
                unplayableSamples.contains {
                    SongSheetHostedSupport.channelDelta($0, SongSheetHostedSupport.lightUnavailableOutline) <= 60
                },
                "no unavailable-outline dash found; got \(unplayableSamples)"
            )
            #expect(
                unplayableSamples.contains {
                    SongSheetHostedSupport.channelDelta($0, SongSheetHostedSupport.lightCard) <= 30
                },
                "dashed outline shows no gap; got \(unplayableSamples)"
            )
        }
    }

    // MARK: - PNG artifacts

    @Test("row artifacts: playable, unplayable with a long reason, loading — Light and Dark")
    func rowArtifacts() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let easy = SongSheetFixtures.makePlayedChart(difficulty: .easy, level: 30, noteCount: 8)
            easy.bestScore = 204310
            let expert = try SongSheetFixtures.makeFatalChart(difficulty: .expert)
            let hard = SongSheetFixtures.makePlayedChart(difficulty: .hard, level: 70, noteCount: 16)
            let content = try SongSheetFixtures.makeContent(charts: [easy, expert, hard])
            let log = SongSheetFixtures.HitLog()
            // A static raster never runs the row's `.task`, so nothing ever
            // parks; and if one ever did, this loader's wait returns
            // immediately (no continuation) and its resolver re-answers
            // .loading — the loading artifact never resolves, without a
            // gate that a leaked continuation could pin.
            let neverResolves = ChartPracticeStateLoader(resolver: { _ in .loading }, wait: {})
            // A plain raster never runs the row's `.task`, so the playable
            // artifact preloads its loader — otherwise it would show the
            // checking appearance (Play greyed) like the loading artifact.
            let resolvedPlayable = ChartPracticeStateLoader()
            await resolvedPlayable.load(chart: easy)
            let easyEntry = try entry(content, difficulty: .easy)
            let expertEntry = try entry(content, difficulty: .expert)
            let hardEntry = try entry(content, difficulty: .hard)
            let playable = AnyView(
                rowCanvas(easyEntry, chart: easy, log: log, loader: resolvedPlayable, viewport: wideViewport)
            )
            let unplayable = AnyView(
                rowCanvas(expertEntry, chart: expert, log: log, viewport: tallViewport)
            )
            let loading = AnyView(
                rowCanvas(hardEntry, chart: hard, log: log, loader: neverResolves, viewport: wideViewport)
            )
            let cases = [
                ArtifactCase(name: "song-sheet-row-playable", view: playable, size: wideViewport),
                ArtifactCase(name: "song-sheet-row-unplayable", view: unplayable, size: tallViewport),
                ArtifactCase(name: "song-sheet-row-loading", view: loading, size: wideViewport)
            ]
            let directory = SongSheetHostedSupport.artifactDirectory()
            for item in cases {
                for scheme in [ColorScheme.light, .dark] {
                    let suffix = scheme == .dark ? "dark" : "light"
                    let bitmap = try rasterizeHostedView(
                        item.view,
                        size: item.size,
                        colorScheme: scheme,
                        outputURL: directory.appendingPathComponent("\(item.name)-\(suffix).png")
                    )
                    let ink = bitmap.count {
                        SongSheetHostedSupport.channelDelta($0, bitmap.pixel(at: 0)) > 24
                    }
                    #expect(ink > 200, "\(item.name) \(suffix) render has no ink")
                }
            }
        }
    }
}
#endif
