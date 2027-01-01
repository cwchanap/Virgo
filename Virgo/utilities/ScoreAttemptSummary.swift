//
//  ScoreAttemptSummary.swift
//  Virgo
//
//  Value-type view boundary for a single persisted score attempt.
//

import Foundation
import SwiftData

struct ScoreAttemptSummary: Identifiable, Equatable {
    let id: PersistentIdentifier
    let score: Int
    let maxCombo: Int
    let accuracy: Double          // 0–100
    let speedMultiplier: Double
    let playedAt: Date
    let atFullSpeed: Bool
    let setNewBest: Bool

    init(
        id: PersistentIdentifier,
        score: Int,
        maxCombo: Int,
        accuracy: Double,
        speedMultiplier: Double,
        playedAt: Date,
        atFullSpeed: Bool,
        setNewBest: Bool
    ) {
        self.id = id
        self.score = score
        self.maxCombo = maxCombo
        self.accuracy = accuracy
        self.speedMultiplier = speedMultiplier
        self.playedAt = playedAt
        self.atFullSpeed = atFullSpeed
        self.setNewBest = setNewBest
    }
}
