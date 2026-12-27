import Foundation
import Testing
@testable import Virgo

@Suite("Session results content")
struct SessionResultsContentTests {
    typealias Outcome = SessionResultsContent.Outcome

    private func content(
        engine: ScoreEngine = ScoreEngine(),
        speed: Double = 1.0,
        outcome: Outcome = .standard(best: nil, saved: true)
    ) -> SessionResultsContent {
        SessionResultsContent(
            title: "Thunder Beat",
            artist: "Rock Masters",
            serverSongId: nil,
            difficulty: .medium,
            level: 50,
            bpm: 140,
            speed: speed,
            score: LiveScoreSnapshot(scoreEngine: engine),
            outcome: outcome
        )
    }

    private func engine(timingErrors: [Double], misses: Int = 0) -> ScoreEngine {
        var engine = ScoreEngine()
        timingErrors.forEach { engine.processHit(accuracy: .perfect, timingError: $0) }
        (0..<misses).forEach { _ in engine.processMissedNote() }
        return engine
    }

    @Test("the outcome follows the run's speed, then the save, then the best")
    func outcomes() {
        #expect(Outcome(result: .newBest, bestBefore: 1_000, atFullSpeed: true) == .newBest(previousBest: 1_000))
        #expect(Outcome(result: .newBest, bestBefore: 0, atFullSpeed: true) == .newBest(previousBest: nil))
        #expect(
            Outcome(result: .recorded, bestBefore: 1_000, atFullSpeed: true) == .standard(best: 1_000, saved: true)
        )
        #expect(
            Outcome(result: .saveFailed, bestBefore: 1_000, atFullSpeed: true) == .standard(best: 1_000, saved: false)
        )
        #expect(Outcome(result: .recorded, bestBefore: 0, atFullSpeed: false) == .practice(best: nil, saved: true))
        #expect(
            Outcome(result: .saveFailed, bestBefore: 1_000, atFullSpeed: false) == .practice(best: 1_000, saved: false)
        )
    }

    /// One row of the spec's table: sticker, line, chip and whether the pink bar shows.
    struct Row: Sendable {
        let outcome: Outcome
        let sticker: Bool
        let line: String?
        let chip: String?
        let saved: Bool
    }

    @Test("what stands under the score", arguments: [
        Row(outcome: .newBest(previousBest: 128_450), sticker: true,
            line: "Previous best \(128_450.formatted())", chip: nil, saved: true),
        Row(outcome: .newBest(previousBest: nil), sticker: true, line: nil, chip: nil, saved: true),
        Row(outcome: .standard(best: 128_450, saved: true), sticker: false,
            line: "Best \(128_450.formatted())", chip: nil, saved: true),
        Row(outcome: .standard(best: nil, saved: true), sticker: false, line: nil, chip: nil, saved: true),
        Row(outcome: .practice(best: 128_450, saved: true), sticker: false,
            line: nil, chip: "Practice run · best stays \(128_450.formatted())", saved: true),
        Row(outcome: .practice(best: nil, saved: true), sticker: false,
            line: nil, chip: "Practice run · no best yet", saved: true),
        Row(outcome: .standard(best: 128_450, saved: false), sticker: false,
            line: "Best \(128_450.formatted())", chip: nil, saved: false),
        Row(outcome: .standard(best: nil, saved: false), sticker: false, line: nil, chip: nil, saved: false),
        Row(outcome: .practice(best: 128_450, saved: false), sticker: false,
            line: nil, chip: "Practice run · best stays \(128_450.formatted())", saved: false)
    ])
    func underTheScore(row: Row) {
        let content = content(outcome: row.outcome)
        #expect(content.isNewBest == row.sticker)
        #expect(content.bestLine == row.line)
        #expect(content.practiceText == row.chip)
        #expect(content.isSaved == row.saved)
    }

    @Test("header texts")
    func headerTexts() {
        let practice = Outcome.practice(best: nil, saved: true)
        #expect(content().songText == "Thunder Beat · Rock Masters")
        #expect(content().levelText == "Medium 50")
        #expect(content().speedText == "100% speed")
        #expect(content(speed: 0.75, outcome: practice).speedText == "75% speed · 105 BPM")
        #expect(content(speed: 1.25, outcome: practice).speedText == "125% speed · 175 BPM")
        #expect(content(speed: 1.0, outcome: practice).speedText == "Speed changed")
        #expect(content(speed: 0.75, outcome: practice).bpmText == "140")
    }

    @Test("the average is rounded before it picks its text", arguments: [
        ([8.4], "8 ms late"),
        ([-8.4], "8 ms early"),
        ([0.4], "On the beat"),
        ([-0.4], "On the beat"),
        ([0.0, 0.0], "On the beat"),
        ([], "No hits")
    ] as [([Double], String)])
    func averageText(errors: [Double], text: String) {
        #expect(content(engine: engine(timingErrors: errors, misses: 1)).averageTimingText == text)
    }

    @Test("the split bar compares early with late hits only")
    func splitBar() {
        #expect(content(engine: engine(timingErrors: [-5, 5, 5, 5, 0])).earlyShare == 0.25)
        #expect(content(engine: engine(timingErrors: [0, 0])).earlyShare == nil, "every hit was exact")
        #expect(content(engine: engine(timingErrors: [], misses: 3)).earlyShare == nil)
    }

    @Test("counts, shares and tiles add up over early, late, exact, missed and unmatched hits")
    func countsAddUp() {
        var engine = ScoreEngine()
        engine.processHit(accuracy: .perfect, timingError: 0)
        engine.processHit(accuracy: .perfect, timingError: -10)
        engine.processHit(accuracy: .great, timingError: 30)
        engine.processHit(accuracy: .good, timingError: 80)
        engine.processMissedNote()
        engine.processHit(accuracy: .miss) // a hit that matches no note
        let content = content(engine: engine)
        let judgments: [TimingAccuracy] = [.perfect, .great, .good, .miss]

        #expect(judgments.map(content.count) == [2, 1, 1, 2])
        #expect(content.noteTotalText == "6 notes")
        #expect(abs(judgments.map(content.share).reduce(0, +) - 1) < 0.0001)
        #expect(content.score.earlyCount + content.score.lateCount == engine.totalHits - 1)
        #expect(content.earlyText == "1 hit")
        #expect(content.lateText == "2 hits")
        #expect(content.maxComboText == "4×")
        #expect(content.timingSentence == "Timing, 25 ms late on average. Early 1 hit, late 2 hits")
    }
}
