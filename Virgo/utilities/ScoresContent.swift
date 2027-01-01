//
//  ScoresContent.swift
//  Virgo
//
//  Plain values for the Scores screen, copied outside rendering (VIRGO-43).
//  Scores stays mounted behind Songs, where a song can be deleted, so the screen
//  draws only these values and never reads a `Song` or `Chart`.
//

import SwiftData
import SwiftUI

/// The song and chart open in Scores. `ContentView` owns it, so it survives gameplay.
struct ScoresSelection: Equatable {
    var songID: PersistentIdentifier?
    /// `nil` opens the song on its own default chart.
    var chartID: PersistentIdentifier?
    /// At narrow width: the detail instead of the list.
    var showsDetail = false
}

// MARK: - Song row

struct ScoresSongRow: Identifiable, Equatable {
    let id: PersistentIdentifier
    let title: String
    let artist: String
    let bpmText: String
    let tint: ToyboxCandy
    let hasPreview: Bool
    /// The highest best score among the song's charts, 0 without one.
    let bestScore: Int
    let hasAttempts: Bool

    var scoreText: String {
        bestScore > 0 ? ChartScoreState.scoreText(bestScore) : "–"
    }

    var accessibilityLabel: String {
        "\(title), \(artist), " + (bestScore > 0 ? "Best score \(scoreText)" : "No best score yet")
    }
}

// MARK: - Chart

@MainActor
struct ScoresChart: Identifiable, Equatable {
    let id: PersistentIdentifier
    let difficulty: Difficulty
    let level: Int
    let scoreState: ChartScoreState
    let timingFingerprint: ChartTimingFingerprint
    let initialPracticeState: ChartPracticeState

    init(chart: Chart) {
        id = chart.persistentModelID
        difficulty = chart.difficulty
        level = chart.level
        scoreState = ChartScoreState(chart: chart)
        timingFingerprint = chart.timingFingerprint
        initialPracticeState = .initial(chart: chart)
    }

    /// The chart a song opens on: the one holding its best score, without one the
    /// first with attempts, otherwise the first.
    static func opening(of charts: [ScoresChart]) -> ScoresChart? {
        let best = charts.map(\.bestScore).max() ?? 0
        return charts.first { best > 0 && $0.bestScore == best }
            ?? charts.first { $0.scoreState != .noAttempts }
            ?? charts.first
    }

    var bestScore: Int {
        if case .best(let score) = scoreState { score } else { 0 }
    }

    /// `nil` while the chart has no best score.
    var bestText: String? { bestScore > 0 ? ChartScoreState.scoreText(bestScore) : nil }
}

// MARK: - Attempt

struct ScoresAttempt: Identifiable, Equatable {
    enum Kind: Equatable {
        case best
        case fullSpeed
        /// Not counted for Best: another speed, or a speed changed on the way.
        case practice
    }

    let id: PersistentIdentifier
    let kind: Kind
    let score: Int
    let maxCombo: Int
    let accuracy: Double
    let speedText: String
    let playedText: String

    var scoreText: String { ChartScoreState.scoreText(score) }
    var comboText: String { "\(maxCombo)×" }
    var accuracyText: String { "\(Int(accuracy.rounded()))%" }

    var accessibilityLabel: String {
        let score = kind == .best ? "Best score \(scoreText)" : "Score \(scoreText)"
        let speed = switch kind {
        case .practice: "practice, speed \(speedText.lowercased())"
        case .best, .fullSpeed: "speed \(speedText)"
        }
        return "\(score), combo \(comboText), accuracy \(accuracyText), \(speed), \(playedText)"
    }

    /// `summaries` are newest first, and so is the result. The best run is the last one that
    /// set a new best. Once it is pruned no run is marked, not even one with the same score.
    static func attempts(from summaries: [ScoreAttemptSummary], now: Date) -> [ScoresAttempt] {
        // An attempt saved before the full-speed value existed claims full speed at any speed.
        func countsForBest(_ summary: ScoreAttemptSummary) -> Bool {
            summary.atFullSpeed && PracticeSettingsService.isFullSpeed(summary.speedMultiplier)
        }
        let bestID = summaries.first(where: \.setNewBest)?.id
        return summaries.map { summary in
            let changed = !summary.atFullSpeed && PracticeSettingsService.isFullSpeed(summary.speedMultiplier)
            return ScoresAttempt(
                id: summary.id,
                kind: summary.id == bestID ? .best : countsForBest(summary) ? .fullSpeed : .practice,
                score: summary.score,
                maxCombo: summary.maxCombo,
                accuracy: summary.accuracy,
                speedText: changed ? "Changed" : PracticeSettingsService.speedPercentText(summary.speedMultiplier),
                playedText: relativeFormatter.localizedString(for: min(summary.playedAt, now), relativeTo: now)
            )
        }
    }

    /// "Yesterday", "3 days ago", "Last week".
    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.dateTimeStyle = .named
        formatter.formattingContext = .beginningOfSentence
        return formatter
    }()
}

// MARK: - Detail

@MainActor
struct ScoresDetail: Equatable {
    let song: ScoresSongRow
    /// Sorted by difficulty, then level, as in the song sheet.
    let charts: [ScoresChart]
    let chart: ScoresChart
    /// The chart's attempts, newest first.
    let attempts: [ScoresAttempt]

    /// VoiceOver's sentence for the whole strip.
    var stripLabel: String {
        func count(_ number: Int, _ noun: String) -> String { "\(number) \(noun)\(number == 1 ? "" : "s")" }
        let practice = attempts.count { $0.kind == .practice }
        return [
            "\(count(attempts.count, "attempt")), oldest first.",
            attempts.contains { $0.kind == .best } ? "Best \(chart.scoreState.chipText ?? "")." : nil,
            practice > 0 ? "\(count(practice, "practice run"))." : nil
        ]
        .compactMap { $0 }
        .joined(separator: " ")
    }
}

// MARK: - Content

@MainActor
struct ScoresContent: Equatable {
    let rows: [ScoresSongRow]
    /// The open song, `nil` when there is none.
    let detail: ScoresDetail?

    /// Without attempts anywhere the screen has nothing to list.
    var hasAttempts: Bool { rows.contains(where: \.hasAttempts) }

    /// Reads the models, so only call it outside rendering. The rows are Songs' Downloaded
    /// songs, without those whose store row is gone or that have no charts. `selectsDefault`
    /// opens the first song with attempts when the selected one is missing. Without attempts
    /// anywhere no song is open. Tests delete a song in `afterStoreCheck`.
    init(
        songs: [Song],
        selection: ScoresSelection,
        selectsDefault: Bool,
        now: Date = Date(),
        afterStoreCheck: () -> Void = {}
    ) {
        (rows, detail) = SongStoreLock.read {
            // Both checks come before the first value is read: a song without its row can't be read.
            let stored = songs.filter {
                SongRelationshipLoader.isModelAvailable($0) && SongRelationshipLoader.hasStoreRow($0)
            }
            afterStoreCheck()
            return Self.copy(stored, selection: selection, selectsDefault: selectsDefault, now: now)
        }
    }

    private static func copy(
        _ stored: [Song], selection: ScoresSelection, selectsDefault: Bool, now: Date
    ) -> ([ScoresSongRow], ScoresDetail?) {
        let songs = DownloadedSongsView.downloadedSongs(from: stored)
            .filter { !SongSheetContent.availableCharts(of: $0).isEmpty }
        let charts = songs.map { SongSheetContent.availableCharts(of: $0).map(ScoresChart.init) }
        let rows = zip(songs, charts).map(Self.row)
        guard rows.contains(where: \.hasAttempts) else { return (rows, nil) }

        let selected = rows.firstIndex { $0.id == selection.songID }
            ?? (selectsDefault ? rows.firstIndex(where: \.hasAttempts) : nil)
        guard let selected,
              let chart = charts[selected].first(where: { $0.id == selection.chartID })
                ?? ScoresChart.opening(of: charts[selected]) else {
            return (rows, nil)
        }
        let model = songs[selected].charts.first { $0.persistentModelID == chart.id }
        let summaries = model.flatMap { model in
            model.modelContext.map { ScorePersistenceService(modelContext: $0).recentAttempts(for: model) }
        }
        let detail = ScoresDetail(
            song: rows[selected],
            charts: charts[selected],
            chart: chart,
            attempts: ScoresAttempt.attempts(from: summaries ?? [], now: now)
        )
        return (rows, detail)
    }

    private static func row(song: Song, charts: [ScoresChart]) -> ScoresSongRow {
        ScoresSongRow(
            id: song.persistentModelID,
            title: song.title,
            artist: song.artist,
            bpmText: PracticeSettingsService.roundedBPMText(song.bpm),
            tint: ToyboxSongTint.candy(for: song.serverSongId),
            hasPreview: ContentStartupPolicy.shouldUsePreviewPlayer(for: song),
            bestScore: charts.map(\.bestScore).max() ?? 0,
            hasAttempts: charts.contains { $0.scoreState != .noAttempts }
        )
    }
}
