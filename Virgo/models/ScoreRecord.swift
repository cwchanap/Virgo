//
//  ScoreRecord.swift
//  Virgo
//
//  One persisted row per completed gameplay run.
//

import Foundation
import SwiftData

@Model
final class ScoreRecord {
    var score: Int
    var maxCombo: Int
    var accuracy: Double          // hit accuracy 0–100
    var speedMultiplier: Double   // effective speed at run completion
    var playedAt: Date
    /// Played at 100% from start to end: only such a run counts for the best score.
    /// The default fills attempts saved before this value existed.
    var atFullSpeed: Bool = true
    /// Set a new best score. Kept with the attempt, because a later run with the same score
    /// looks like the best one once the run that set it is pruned.
    var setNewBest: Bool = false
    var chart: Chart?

    init(
        score: Int,
        maxCombo: Int,
        accuracy: Double,
        speedMultiplier: Double,
        playedAt: Date,
        atFullSpeed: Bool = true,
        setNewBest: Bool = false,
        chart: Chart? = nil
    ) {
        precondition(score >= 0, "ScoreRecord.score must be non-negative")
        self.score = score
        self.maxCombo = maxCombo
        self.accuracy = min(max(accuracy, 0), 100)
        self.speedMultiplier = speedMultiplier
        self.playedAt = playedAt
        self.atFullSpeed = atFullSpeed
        self.setNewBest = setNewBest
        self.chart = chart
    }
}
