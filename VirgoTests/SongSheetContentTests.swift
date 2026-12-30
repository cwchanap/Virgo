//
//  SongSheetContentTests.swift
//  VirgoTests
//
//  The song sheet's copied content values (VIRGO-39): chart sort order, the
//  three score states, header-chip order, score grouping, the verbatim
//  accessibility strings, and that nothing is read from the model after
//  construction.
//

import Foundation
import SwiftData
import Testing
@testable import Virgo

@Suite("Song sheet content")
@MainActor
struct SongSheetContentTests {
    private func insert(_ song: Song) throws -> ModelContext {
        let context = TestContainer.isolatedContainer().context
        context.insert(song)
        song.charts.forEach { context.insert($0) }
        try context.save()
        return context
    }

    private func makeSong(genre: String = "Rock", charts: [Chart] = []) -> Song {
        SwiftUICoverageFixtures.makeSong(
            title: "Thunder Beat",
            artist: "Rock Masters",
            bpm: 140.6,
            duration: "3:45",
            genre: genre,
            charts: charts,
            previewFilePath: "/tmp/clip.mp3"
        )
    }

    @Test("charts come out sorted by difficulty, then level")
    func sortsByDifficultyThenLevel() throws {
        let expert = SwiftUICoverageFixtures.makeChart(difficulty: .expert, level: 90)
        let easyHigh = SwiftUICoverageFixtures.makeChart(difficulty: .easy, level: 50)
        let medium = SwiftUICoverageFixtures.makeChart(difficulty: .medium, level: 70)
        let easyLow = SwiftUICoverageFixtures.makeChart(difficulty: .easy, level: 30)
        let song = makeSong(charts: [expert, easyHigh, medium, easyLow])
        try insert(song)

        let content = SongSheetContent(song: song)

        #expect(content.charts.map(\.difficulty) == [.easy, .easy, .medium, .expert])
        #expect(content.charts.map(\.level) == [30, 50, 70, 90])
        #expect(
            content.charts.map(\.id)
                == [easyLow, easyHigh, medium, expert].map(\.persistentModelID)
        )
    }

    @Test("prepared chart references match the content entries in the same order by construction")
    func preparedReferencesMatchContentOrder() throws {
        let expert = SwiftUICoverageFixtures.makeChart(difficulty: .expert, level: 90)
        let easyHigh = SwiftUICoverageFixtures.makeChart(difficulty: .easy, level: 50)
        let medium = SwiftUICoverageFixtures.makeChart(difficulty: .medium, level: 70)
        let easyLow = SwiftUICoverageFixtures.makeChart(difficulty: .easy, level: 30)
        let song = makeSong(charts: [expert, easyHigh, medium, easyLow])
        _ = try insert(song)

        let prepared = SongSheetPrepared(song: song)

        // One walk feeds both: the rows pair by index, so the references
        // must be exactly the content's entries, in the content's order.
        #expect(prepared.charts.map(\.persistentModelID) == prepared.content.charts.map(\.id))
        #expect(
            prepared.content.charts.map(\.id)
                == [easyLow, easyHigh, medium, expert].map(\.persistentModelID)
        )
    }

    @Test("the three score states, and deleted attempt rows do not count")
    func scoreStatesFollowBestAndAttempts() throws {
        let bestWithAttempts = SwiftUICoverageFixtures.makeChart(difficulty: .easy)
        let bestWithoutAttempts = SwiftUICoverageFixtures.makeChart(difficulty: .medium)
        let slowedOnly = SwiftUICoverageFixtures.makeChart(difficulty: .hard)
        let onlyDeletedAttempt = SwiftUICoverageFixtures.makeChart(difficulty: .expert)
        let unplayed = SwiftUICoverageFixtures.makeChart(difficulty: .easy, level: 90)
        let song = makeSong(charts: [
            bestWithAttempts, bestWithoutAttempts, slowedOnly, onlyDeletedAttempt, unplayed
        ])
        let context = try insert(song)

        bestWithAttempts.bestScore = 204310
        bestWithoutAttempts.bestScore = 204311
        // A real saved attempt under the best score, so the best-with-attempts
        // case stays distinct from best-with-no-attempts.
        let bestAttempt = ScoreRecord(
            score: 9000, maxCombo: 40, accuracy: 97, speedMultiplier: 1,
            playedAt: Date(), chart: bestWithAttempts
        )
        let kept = ScoreRecord(
            score: 1500, maxCombo: 12, accuracy: 90, speedMultiplier: 0.75,
            playedAt: Date(), chart: slowedOnly
        )
        let removed = ScoreRecord(
            score: 900, maxCombo: 4, accuracy: 80, speedMultiplier: 0.5,
            playedAt: Date(), chart: onlyDeletedAttempt
        )
        context.insert(bestAttempt)
        context.insert(kept)
        context.insert(removed)
        try context.save()
        context.delete(removed)
        // `removed` stays a PENDING (unsaved) deletion while the content is
        // built — it must not count as an attempt. The relationship still
        // holds the deleted record at build time, so the "not counted"
        // assertion below cannot be the save having landed early.
        #expect(
            onlyDeletedAttempt.scoreRecords.contains { $0 === removed && $0.isDeleted },
            "the deleted attempt must still be a pending deletion in scoreRecords"
        )
        let pendingContent = SongSheetContent(song: song)
        let pendingByID = Dictionary(
            pendingContent.charts.map { ($0.id, $0.scoreState) },
            uniquingKeysWith: { first, _ in first }
        )
        #expect(pendingByID[onlyDeletedAttempt.persistentModelID] == .noAttempts)

        try context.save()
        let content = SongSheetContent(song: song)
        let stateByID = Dictionary(
            content.charts.map { ($0.id, $0.scoreState) },
            uniquingKeysWith: { first, _ in first }
        )

        // A best score wins even with saved attempt rows next to it.
        #expect(stateByID[bestWithAttempts.persistentModelID] == .best(204310))
        // A best score wins even when no attempt rows are saved at all.
        #expect(stateByID[bestWithoutAttempts.persistentModelID] == .best(204311))
        #expect(stateByID[slowedOnly.persistentModelID] == .slowedOnly)
        // The saved deletion does not count either.
        #expect(stateByID[onlyDeletedAttempt.persistentModelID] == .noAttempts)
        #expect(stateByID[unplayed.persistentModelID] == .noAttempts)
    }

    @Test("a best score groups with separators; the slowed-only chip text is a dash")
    func scoreTextGroupsAndDash() {
        #expect(SongSheetScoreState.best(204310).chipText == "204,310")
        #expect(SongSheetScoreState.best(204310).showsScoresControl)
        #expect(SongSheetScoreState.slowedOnly.chipText == "–")
        #expect(SongSheetScoreState.slowedOnly.showsScoresControl)
        #expect(SongSheetScoreState.noAttempts.chipText == nil)
        #expect(!SongSheetScoreState.noAttempts.showsScoresControl)
    }

    @Test("a zero-score full-speed attempt uses the neutral no-best wording")
    func zeroScoreFullSpeedAttemptUsesNoBestWording() throws {
        let chart = SwiftUICoverageFixtures.makeChart(difficulty: .easy)
        let song = makeSong(charts: [chart])
        let context = try insert(song)
        context.insert(ScoreRecord(
            score: 0,
            maxCombo: 0,
            accuracy: 0,
            speedMultiplier: 1,
            playedAt: Date(),
            chart: chart
        ))
        try context.save()

        let entry = try #require(SongSheetContent(song: song).charts.first)

        #expect(entry.scoreState == .slowedOnly)
        #expect(entry.scoresAccessibilityLabel == "No best score yet. Show scores for Easy.")
    }

    @Test("header chips are time signature, duration, genre; an empty genre is omitted")
    func headerChipsInOrderSkippingEmpty() throws {
        let song = makeSong(genre: "Rock")
        try insert(song)
        #expect(SongSheetContent(song: song).headerChips == ["4/4", "3:45", "Rock"])

        let withoutGenre = makeSong(genre: "")
        try insert(withoutGenre)
        #expect(SongSheetContent(song: withoutGenre).headerChips == ["4/4", "3:45"])
    }

    @Test("accessibility strings match the spec verbatim")
    func accessibilityStringsAreVerbatim() {
        let playable = Chart(difficulty: .easy)
        func entry(difficulty: Difficulty, state: SongSheetScoreState) -> SongSheetChartEntry {
            SongSheetChartEntry(
                id: playable.persistentModelID,
                difficulty: difficulty,
                level: 30,
                noteCount: 120,
                scoreState: state,
                timingFingerprint: playable.timingFingerprint,
                initialPracticeState: ChartPracticeState.initial(chart: playable)
            )
        }

        let best = entry(difficulty: .easy, state: .best(204310))
        #expect(best.playAccessibilityLabel == "Play Easy")
        #expect(best.scoresAccessibilityLabel == "Best score 204,310. Show scores for Easy.")

        let slowed = entry(difficulty: .medium, state: .slowedOnly)
        #expect(slowed.scoresAccessibilityLabel == "No best score yet. Show scores for Medium.")
    }

    @Test("nothing is read from the model after construction")
    func contentSurvivesSongDeletion() throws {
        let chart = SwiftUICoverageFixtures.makeChart(
            difficulty: .easy,
            level: 30,
            notes: [SwiftUICoverageFixtures.makeNote(measureNumber: 1)]
        )
        let song = makeSong(charts: [chart])
        let context = try insert(song)
        chart.bestScore = 204310
        try context.save()

        let content = SongSheetContent(song: song)
        let snapshot = content

        context.delete(song)
        try context.save()

        // Reading every copied property again after the song is gone must
        // neither crash nor change anything.
        #expect(content == snapshot)
        #expect(content.title == "Thunder Beat")
        #expect(content.artist == "Rock Masters")
        #expect(content.bpmText == "141")
        #expect(content.hasPreview)
        #expect(content.headerChips == ["4/4", "3:45", "Rock"])
        #expect(content.tint == ToyboxSongTint.candy(for: nil))
        #expect(content.accessibilityTitle == "Thunder Beat: choose difficulty")
        #expect(content.charts.count == 1)
        #expect(content.charts[0].difficulty == .easy)
        #expect(content.charts[0].level == 30)
        #expect(content.charts[0].noteCount == 1)
        #expect(content.charts[0].scoreState == .best(204310))
        #expect(content.charts[0].playAccessibilityLabel == "Play Easy")
    }
}
