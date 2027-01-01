//
//  ScoresFixtures.swift
//  VirgoTests
//
//  Songs with saved attempts for the Scores suites.
//

import Foundation
import SwiftData
@testable import Virgo

@MainActor
enum ScoresFixtures {
    static let now = Date(timeIntervalSince1970: 1_800_000_000)

    struct Run {
        let score: Int
        var speed = 1.0
        /// `nil` means that the speed never changed.
        var atFullSpeed: Bool?
        var combo = 100
        var accuracy = 90.0
    }

    struct ChartRuns {
        let difficulty: Difficulty
        let level: Int
        var runs: [Run] = []

        init(_ difficulty: Difficulty, _ level: Int, _ runs: [Run] = []) {
            self.difficulty = difficulty
            self.level = level
            self.runs = runs
        }
    }

    /// A store that outlives its test: a closed hosted view can still read from it.
    static func makeContext() throws -> ModelContext {
        let container = TestContainer.ephemeralContainer().container
        TestContainer.keepStoreAlive(container)
        return container.mainContext
    }

    /// `runs` are saved through the app's own service, oldest first and one day apart; the last
    /// one was an hour ago.
    @discardableResult
    static func insertSong(
        _ title: String,
        artist: String = "Rock Masters",
        bpm: Double = 140,
        previewFilePath: String? = nil,
        charts: [ChartRuns],
        into context: ModelContext,
        now: Date = now
    ) throws -> Song {
        let song = SwiftUICoverageFixtures.makeSong(
            title: title, artist: artist, bpm: bpm,
            charts: charts.map { SwiftUICoverageFixtures.makeChart(difficulty: $0.difficulty, level: $0.level) },
            previewFilePath: previewFilePath
        )
        context.insert(song)
        try context.save()
        for (chart, entry) in zip(song.charts.sorted { $0.sortKey < $1.sortKey }, charts.sorted {
            ($0.difficulty.sortOrder, $0.level) < ($1.difficulty.sortOrder, $1.level)
        }) {
            record(entry.runs, on: chart, in: context, now: now)
        }
        return song
    }

    static func record(_ runs: [Run], on chart: Chart, in context: ModelContext, now: Date = now) {
        let service = ScorePersistenceService(modelContext: context)
        for (index, run) in runs.enumerated() {
            service.recordAttempt(
                LiveScoreSnapshot(score: run.score, maxCombo: run.combo, hitAccuracy: run.accuracy),
                for: chart,
                atFullSpeed: run.atFullSpeed ?? (run.speed == 1),
                speedMultiplier: run.speed,
                now: now.addingTimeInterval(-3600 - Double(runs.count - 1 - index) * 86_400)
            )
        }
    }

    /// Bar 34 has a time signature that cannot be read, as in `SongSheetFixtures.unplayableExplanation`.
    static func makeUnplayable(_ chart: Chart) throws {
        try chart.setRhythmMetadata(ChartRhythmMetadata(
            timeSignature: nil,
            feel: .straight,
            measureLengthOverrides: [],
            bgmStartAnchor: nil,
            timingStatus: .fatal,
            diagnostics: [PersistedRhythmDiagnostic(
                code: .malformedTimeSignature, severity: .timingFatal, sourceMeasureIndex: 33
            )]
        ))
    }

    static func chart(_ difficulty: Difficulty, of song: Song) -> Chart? {
        song.charts.first { $0.difficulty == difficulty }
    }
}

private extension Chart {
    var sortKey: Int { difficulty.sortOrder * 1000 + level }
}
