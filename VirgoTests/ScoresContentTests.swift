//
//  ScoresContentTests.swift
//  VirgoTests
//
//  What the Scores screen shows, as plain values (VIRGO-43).
//

import Foundation
import SwiftData
import Testing
@testable import Virgo

@Suite("Scores content")
@MainActor
struct ScoresContentTests {
    private typealias Run = ScoresFixtures.Run

    private func content(
        _ songs: [Song],
        song: Song? = nil,
        chart: Chart? = nil,
        selectsDefault: Bool = true
    ) -> ScoresContent {
        ScoresContent(
            songs: songs,
            selection: ScoresSelection(songID: song?.persistentModelID, chartID: chart?.persistentModelID),
            selectsDefault: selectsDefault,
            now: ScoresFixtures.now
        )
    }

    /// The attempts of one chart with these runs, newest first.
    private func attempts(_ runs: [Run]) throws -> ScoresDetail {
        let context = try ScoresFixtures.makeContext()
        let song = try ScoresFixtures.insertSong("Song", charts: [.init(.easy, 30, runs)], into: context)
        return try #require(content([song], song: song).detail)
    }

    // MARK: - Rows

    @Test("rows are Songs' Downloaded songs in the same order, with the highest best")
    func rows() throws {
        let context = try ScoresFixtures.makeContext()
        let played = try ScoresFixtures.insertSong(
            "Played",
            charts: [.init(.easy, 30, [Run(score: 90)]), .init(.hard, 70, [Run(score: 128_450)])],
            into: context
        )
        let notImported = SwiftUICoverageFixtures.makeSong(title: "Not imported", isServerImported: false)
        context.insert(notImported)
        let practised = try ScoresFixtures.insertSong(
            "Practised", charts: [.init(.easy, 30, [Run(score: 90, speed: 0.75)])], into: context
        )
        let untouched = try ScoresFixtures.insertSong("Untouched", charts: [.init(.easy, 30)], into: context)
        let songs = [untouched, notImported, played, practised]

        let rows = content(songs).rows

        #expect(rows.map(\.id) == DownloadedSongsView.downloadedSongs(from: songs).map(\.persistentModelID))
        #expect(rows.map(\.title) == ["Untouched", "Played", "Practised"])
        #expect(rows.map(\.scoreText) == ["–", "128,450", "–"])
        #expect(rows.map(\.hasAttempts) == [false, true, true])
        #expect(rows.map(\.accessibilityLabel) == [
            "Untouched, Rock Masters, No best score yet",
            "Played, Rock Masters, Best score 128,450",
            "Practised, Rock Masters, No best score yet"
        ])
    }

    @Test("a song without charts is not listed and cannot be open")
    func songWithoutCharts() throws {
        let context = try ScoresFixtures.makeContext()
        let empty = try ScoresFixtures.insertSong("No charts", charts: [], into: context)
        let played = try ScoresFixtures.insertSong("Played", charts: [.init(.easy, 30, [Run(score: 9)])], into: context)

        let content = content([empty, played], song: empty)
        #expect(content.rows.map(\.title) == ["Played"])
        #expect(content.detail?.song.title == "Played")
    }

    @Test("without songs or attempts there is nothing to list; one practice run is enough")
    func hasAttempts() throws {
        let context = try ScoresFixtures.makeContext()
        let untouched = try ScoresFixtures.insertSong("Untouched", charts: [.init(.easy, 30)], into: context)
        let practised = try ScoresFixtures.insertSong(
            "Practised", charts: [.init(.easy, 30, [Run(score: 90, speed: 0.75)])], into: context
        )
        #expect(!content([]).hasAttempts)
        #expect(!content([untouched]).hasAttempts)
        #expect(content([untouched], song: untouched).detail == nil)
        #expect(content([untouched, practised]).hasAttempts)
    }

    // MARK: - Selection

    @Test("the default is the first song with attempts, and only where it is wanted")
    func defaultSong() throws {
        let context = try ScoresFixtures.makeContext()
        let untouched = try ScoresFixtures.insertSong("Untouched", charts: [.init(.easy, 30)], into: context)
        let played = try ScoresFixtures.insertSong("Played", charts: [.init(.easy, 30, [Run(score: 9)])], into: context)

        #expect(content([untouched, played]).detail?.song.title == "Played")
        #expect(content([untouched, played], selectsDefault: false).detail == nil)
        #expect(content([untouched, played], song: untouched).detail?.song.title == "Untouched")
        // A selected song that is no longer listed counts as none.
        #expect(content([played], song: untouched).detail?.song.title == "Played")
        #expect(content([played], song: untouched, selectsDefault: false).detail == nil)
    }

    @Test("a song opens on its best chart, without a best on the first with attempts, otherwise on the first")
    func openingChart() throws {
        let context = try ScoresFixtures.makeContext()
        let best = try ScoresFixtures.insertSong("Best", charts: [
            .init(.hard, 70, [Run(score: 120)]), .init(.easy, 30, [Run(score: 90)]),
            .init(.expert, 90, [Run(score: 500, speed: 0.5)])
        ], into: context)
        let practised = try ScoresFixtures.insertSong("Practised", charts: [
            .init(.easy, 30), .init(.hard, 80, [Run(score: 9, speed: 0.5)]),
            .init(.hard, 70, [Run(score: 8, speed: 0.5)])
        ], into: context)
        let untouched = try ScoresFixtures.insertSong(
            "Untouched", charts: [.init(.medium, 60), .init(.medium, 50)], into: context
        )
        let songs = [best, practised, untouched]

        #expect(content(songs, song: best).detail?.chart.difficulty == .hard)
        #expect(content(songs, song: practised).detail?.chart.level == 70)
        #expect(content(songs, song: untouched).detail?.chart.level == 50)
        // A chosen chart wins; one that is gone falls back to the same rule.
        let easy = try #require(ScoresFixtures.chart(.easy, of: best))
        #expect(content(songs, song: best, chart: easy).detail?.chart.difficulty == .easy)
        #expect(content(songs, song: practised, chart: easy).detail?.chart.level == 70)
    }

    // MARK: - Attempts

    @Test("the best run has the trophy, other full-speed runs and practice runs do not")
    func kinds() throws {
        let detail = try attempts([
            Run(score: 100),
            Run(score: 300, speed: 0.75),
            Run(score: 200),
            Run(score: 400, speed: 1.25),
            Run(score: 200, atFullSpeed: false),
            Run(score: 150)
        ])
        #expect(detail.chart.scoreState == .best(200))
        #expect(detail.attempts.map(\.score) == [150, 200, 400, 200, 300, 100])
        #expect(detail.attempts.map(\.kind) == [.fullSpeed, .practice, .practice, .best, .practice, .fullSpeed])
        #expect(detail.attempts.map(\.speedText) == ["100%", "Changed", "125%", "100%", "75%", "100%"])
        #expect(detail.stripLabel == "6 attempts, oldest first. Best 200. 3 practice runs.")
    }

    @Test("of two equal best runs only the older one is marked")
    func equalBests() throws {
        let detail = try attempts([Run(score: 5), Run(score: 200), Run(score: 200)])
        #expect(detail.attempts.map(\.kind) == [.fullSpeed, .best, .fullSpeed])
    }

    @Test("with the best run pruned nothing is marked and the best still shows")
    func prunedBest() throws {
        let detail = try attempts([Run(score: 128_450)] + (1...11).map { Run(score: $0) })
        #expect(detail.attempts.count == 10)
        #expect(detail.attempts.map(\.score) == (2...11).reversed())
        #expect(detail.attempts.allSatisfy { $0.kind == .fullSpeed })
        #expect(detail.chart.scoreState.chipText == "128,450")
        #expect(detail.stripLabel == "10 attempts, oldest first.")
    }

    @Test("with the best run pruned, a later run with the same score is not marked")
    func prunedBestWithTie() throws {
        let best = [Run(score: 200), Run(score: 200)]
        let kept = try attempts(best + (1...8).map { Run(score: $0) })
        #expect(kept.attempts.map(\.score).suffix(2) == [200, 200])
        #expect(kept.attempts.map(\.kind).suffix(2) == [.fullSpeed, .best])

        let pruned = try attempts(best + (1...9).map { Run(score: $0) })
        #expect(pruned.attempts.last?.score == 200)
        #expect(pruned.attempts.allSatisfy { $0.kind == .fullSpeed })
        #expect(pruned.chart.scoreState == .best(200))
    }

    @Test("with the clock set back between two bests, the higher one is marked")
    func clockSetBack() throws {
        let context = try ScoresFixtures.makeContext()
        let song = try ScoresFixtures.insertSong("Song", charts: [.init(.easy, 30, [Run(score: 100)])], into: context)
        ScoresFixtures.record(
            [Run(score: 200)], on: song.charts[0], in: context, now: ScoresFixtures.now.addingTimeInterval(-60)
        )
        let detail = try #require(content([song], song: song).detail)
        #expect(detail.attempts.map(\.score) == [100, 200])
        #expect(detail.attempts.map(\.kind) == [.fullSpeed, .best])
    }

    @Test("a slowed run saved before the full-speed value existed stays a practice run")
    func olderSlowedRun() throws {
        let context = try ScoresFixtures.makeContext()
        let song = try ScoresFixtures.insertSong("Song", charts: [.init(.easy, 30)], into: context)
        // Attempts from then open with the default values.
        context.insert(ScoreRecord(
            score: 200, maxCombo: 1, accuracy: 90, speedMultiplier: 0.75, playedAt: ScoresFixtures.now,
            chart: song.charts[0]
        ))
        try context.save()

        let detail = try #require(content([song], song: song).detail)
        #expect(detail.attempts.map(\.kind) == [.practice])
        #expect(detail.attempts.map(\.speedText) == ["75%"])
    }

    @Test("a zero score is never the best")
    func zeroScore() throws {
        let detail = try attempts([Run(score: 0)])
        #expect(detail.attempts.map(\.kind) == [.fullSpeed])
        #expect(detail.stripLabel == "1 attempt, oldest first.")
    }

    @Test("played reads as a capitalised relative date")
    func playedText() throws {
        let detail = try attempts((1...9).map { Run(score: $0) })
        let texts = detail.attempts.map(\.playedText)
        #expect(texts[0] == "1 hour ago")
        #expect(texts[1] == "Yesterday")
        #expect(texts[3] == "3 days ago")
        #expect(texts[8] == "Last week")
    }

    @Test("each attempt reads as one sentence")
    func attemptLabels() throws {
        let detail = try attempts([
            Run(score: 128_450, combo: 198, accuracy: 91.4),
            Run(score: 9, atFullSpeed: false)
        ])
        #expect(detail.attempts.map(\.accessibilityLabel) == [
            "Score 9, combo 100×, accuracy 90%, practice, speed changed, 1 hour ago",
            "Best score 128,450, combo 198×, accuracy 91%, speed 100%, Yesterday"
        ])
    }

    // MARK: - Deleting

    @Test("a deleted song is left out, also when only its store row is gone; copied values survive")
    func deletedSongs() throws {
        let context = try ScoresFixtures.makeContext()
        let kept = try ScoresFixtures.insertSong("Kept", charts: [.init(.easy, 30, [Run(score: 9)])], into: context)
        let gone = try ScoresFixtures.insertSong("Gone", charts: [.init(.easy, 30, [Run(score: 9)])], into: context)
        let before = content([gone, kept], song: gone)

        let background = ModelContext(context.container)
        let goneID = gone.persistentModelID
        let row = try #require(try background.fetch(FetchDescriptor<Song>()).first { $0.persistentModelID == goneID })
        background.delete(row)
        try background.save()

        #expect(content([gone, kept], song: gone).rows.map(\.title) == ["Kept"])
        #expect(content([gone, kept], song: gone).detail?.song.title == "Kept")
        #expect(before.detail?.song.title == "Gone")
    }

    /// Without the lock the delete commits in between, and the first read of a chart ends the app.
    @Test("a delete that starts while the songs are copied waits for the copy")
    func deleteDuringCopy() throws {
        let context = try ScoresFixtures.makeContext()
        for title in ["Gone", "Kept"] {
            try ScoresFixtures.insertSong(title, charts: [.init(.easy, 30, [Run(score: 9)])], into: context)
        }
        // A fresh context has loaded no chart yet.
        let reader = ModelContext(context.container)
        let songs = try reader.fetch(FetchDescriptor<Song>(sortBy: [SortDescriptor(\.title)]))
        let (goneID, container) = (songs[0].persistentModelID, context.container)
        let deleted = DispatchSemaphore(value: 0)
        func copy(afterStoreCheck: () -> Void = {}) throws -> ScoresContent {
            try #require(SongStoreLock.tryRead {
                ScoresContent(
                    songs: songs, selection: ScoresSelection(songID: goneID), selectsDefault: true,
                    now: ScoresFixtures.now, afterStoreCheck: afterStoreCheck
                )
            })
        }

        let during = try copy {
            DispatchQueue.global().async {
                _ = ServerSongStatusManager().deleteStoredSong(goneID, serverSongId: nil, container: container)
                deleted.signal()
            }
            #expect(deleted.wait(timeout: .now() + 0.5) == .timedOut, "the delete did not wait")
        }
        #expect(during.rows.map(\.title) == ["Gone", "Kept"])
        #expect(during.detail?.attempts.map(\.score) == [9])

        try #require(deleted.wait(timeout: .now() + 10) == .success, "the delete never finished")
        #expect(try copy().rows.map(\.title) == ["Kept"])
    }
}
