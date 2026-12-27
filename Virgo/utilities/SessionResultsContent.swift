//
//  SessionResultsContent.swift
//  Virgo
//
//  Everything the session results screen shows, captured when the run ends.
//

import Foundation

struct SessionResultsContent: Equatable {
    /// How the run stands against the chart's best score. A best of `nil` means none yet.
    enum Outcome: Equatable {
        case newBest(previousBest: Int?)
        case standard(best: Int?, saved: Bool)
        case practice(best: Int?, saved: Bool)

        /// `bestBefore` is the stored best from before the run was recorded; 0 means none yet.
        init(result: ScorePersistenceService.RecordResult, bestBefore: Int, atFullSpeed: Bool) {
            let best = bestBefore > 0 ? bestBefore : nil
            let saved = result != .saveFailed
            if !atFullSpeed {
                self = .practice(best: best, saved: saved)
            } else if result == .newBest {
                self = .newBest(previousBest: best)
            } else {
                self = .standard(best: best, saved: saved)
            }
        }
    }

    let title: String
    let artist: String
    /// Picks the ring's tint; `nil` for songs that are not from the server.
    let serverSongId: String?
    let difficulty: Difficulty
    let level: Int
    /// The chart's own tempo, whatever speed the run was played at.
    let bpm: Double
    /// The speed applied when the run ended, the same one its saved attempt holds.
    let speed: Double
    let score: LiveScoreSnapshot
    let outcome: Outcome

    // MARK: - Header

    var songText: String { "\(title) · \(artist)" }
    var levelText: String { "\(difficulty.rawValue) \(level)" }
    var bpmText: String { PracticeSettingsService.roundedBPMText(bpm) }

    var speedText: String {
        let percent = "\(PracticeSettingsService.speedPercentText(speed)) speed"
        guard PracticeSettingsService.isFullSpeed(speed) else {
            return "\(percent) · \(PracticeSettingsService.roundedBPMText(bpm * speed)) BPM"
        }
        // A practice run that ends at 100% was slower or faster before.
        if case .practice = outcome { return "Speed changed" }
        return percent
    }

    // MARK: - Score

    var isNewBest: Bool {
        if case .newBest = outcome { return true }
        return false
    }

    var isSaved: Bool {
        switch outcome {
        case .newBest: return true
        case .standard(_, let saved), .practice(_, let saved): return saved
        }
    }

    /// The line under the score of a full-speed run.
    var bestLine: String? {
        switch outcome {
        case .newBest(let previousBest): return previousBest.map { "Previous best \($0.formatted())" }
        case .standard(let best, _): return best.map { "Best \($0.formatted())" }
        case .practice: return nil
        }
    }

    /// The chip that takes the line's place for a practice run.
    var practiceText: String? {
        guard case .practice(let best, _) = outcome else { return nil }
        return best.map { "Practice run · best stays \($0.formatted())" } ?? "Practice run · no best yet"
    }

    // MARK: - Hits

    var noteTotalText: String { Self.counted(score.judgedNoteCount, "note") }
    var maxComboText: String { "\(score.maxCombo)×" }

    func count(of accuracy: TimingAccuracy) -> Int {
        switch accuracy {
        case .perfect: return score.perfectCount
        case .great: return score.greatCount
        case .good: return score.goodCount
        case .miss: return score.missCount
        }
    }

    /// The judgment's part of all judged notes, 0 to 1.
    func share(of accuracy: TimingAccuracy) -> Double {
        guard score.judgedNoteCount > 0 else { return 0 }
        return Double(count(of: accuracy)) / Double(score.judgedNoteCount)
    }

    // MARK: - Timing

    var hasTimedHits: Bool { score.averageTimingDeviation != nil }

    /// Rounded first, so that a text never says "0 ms late".
    var averageTimingText: String {
        guard let average = score.averageTimingDeviation else { return "No hits" }
        let milliseconds = Int(average.rounded())
        if milliseconds == 0 { return "On the beat" }
        return "\(abs(milliseconds)) ms \(milliseconds > 0 ? "late" : "early")"
    }

    var earlyText: String { Self.counted(score.earlyCount, "hit") }
    var lateText: String { Self.counted(score.lateCount, "hit") }

    /// The early part of the hits that were off the beat, or `nil` when none was.
    var earlyShare: Double? {
        let offBeat = score.earlyCount + score.lateCount
        guard offBeat > 0 else { return nil }
        return Double(score.earlyCount) / Double(offBeat)
    }

    var timingSentence: String {
        let average = hasTimedHits ? "\(averageTimingText) on average" : averageTimingText
        return "Timing, \(average). Early \(earlyText), late \(lateText)"
    }

    private static func counted(_ count: Int, _ noun: String) -> String {
        "\(count.formatted()) \(noun)\(count == 1 ? "" : "s")"
    }
}
