import Foundation

struct LiveScoreSnapshot: Equatable {
    let score: Int
    let currentCombo: Int
    let maxCombo: Int
    let perfectCount: Int
    let greatCount: Int
    let goodCount: Int
    let missCount: Int
    let hitAccuracy: Double
    let timingQuality: Double
    let averageTimingDeviation: Double?
    let earlyCount: Int
    let lateCount: Int

    static let empty = LiveScoreSnapshot(scoreEngine: ScoreEngine())

    /// Fixed-value initializer for the UI-test score seeds (VIRGO-39): the
    /// seed picks the score for its readable grouped form ("204,310"), which
    /// simulated play cannot reach exactly. Unjudged fields stay empty.
    init(score: Int, maxCombo: Int, hitAccuracy: Double) {
        self.score = score
        self.currentCombo = 0
        self.maxCombo = maxCombo
        self.perfectCount = 0
        self.greatCount = 0
        self.goodCount = 0
        self.missCount = 0
        self.hitAccuracy = hitAccuracy
        self.timingQuality = 0
        self.averageTimingDeviation = nil
        self.earlyPercentage = 0
        self.latePercentage = 0
        self.timingTendency = .balanced
    }

    init(scoreEngine: ScoreEngine) {
        self.score = scoreEngine.score
        self.currentCombo = scoreEngine.combo
        self.maxCombo = scoreEngine.maxCombo
        self.perfectCount = scoreEngine.perfectCount
        self.greatCount = scoreEngine.greatCount
        self.goodCount = scoreEngine.goodCount
        self.missCount = scoreEngine.missCount
        self.hitAccuracy = scoreEngine.accuracyPercentage
        self.timingQuality = Self.calculateTimingQuality(
            perfectCount: scoreEngine.perfectCount,
            greatCount: scoreEngine.greatCount,
            goodCount: scoreEngine.goodCount,
            missCount: scoreEngine.missCount
        )
        self.averageTimingDeviation = scoreEngine.averageTimingDeviation
        self.earlyCount = scoreEngine.earlyCount
        self.lateCount = scoreEngine.lateCount
    }

    var judgedNoteCount: Int {
        perfectCount + greatCount + goodCount + missCount
    }

    var hitAccuracyPercentText: String {
        Self.percentText(hitAccuracy)
    }

    var timingQualityPercentText: String {
        Self.percentText(timingQuality)
    }

    private static func calculateTimingQuality(
        perfectCount: Int,
        greatCount: Int,
        goodCount: Int,
        missCount: Int
    ) -> Double {
        let judgedNotes = perfectCount + greatCount + goodCount + missCount
        guard judgedNotes > 0 else { return 0.0 }

        let weightedHits = Double(perfectCount)
            + Double(greatCount) * TimingAccuracy.great.scoreMultiplier
            + Double(goodCount) * TimingAccuracy.good.scoreMultiplier
        return weightedHits / Double(judgedNotes) * 100.0
    }

    /// Rounds a percentage for display, guarding against floating-point boundary cases
    /// (e.g., 57.4999999 → 58). Two-stage: micro-round to 6 decimals, then round to integer.
    private static func percentText(_ value: Double) -> String {
        let normalizedValue = (value * 1_000_000).rounded() / 1_000_000
        return "\(Int(normalizedValue.rounded()))%"
    }
}
