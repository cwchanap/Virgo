//
//  SessionResultsView+Preview.swift
//  Virgo
//

#if DEBUG
import SwiftUI

extension SessionResultsContent {
    /// The boards' run: 318 Perfect, 71 Great, 15 Good and 8 Miss, 8 ms late on
    /// average, longest combo 212. Used by the previews and the hosted tests.
    static func sampleEngine() -> ScoreEngine {
        let judgments = Array(repeating: TimingAccuracy.perfect, count: 318)
            + Array(repeating: .great, count: 71)
            + Array(repeating: .good, count: 15)
        var engine = ScoreEngine()
        for (index, judgment) in judgments.enumerated() {
            if index == 212 { engine.processMissedNote() }
            // 176 early, 226 late and 2 exactly on the beat.
            engine.processHit(accuracy: judgment, timingError: index < 176 ? -10 : (index < 402 ? 22 : 0))
        }
        (0..<7).forEach { _ in engine.processMissedNote() }
        return engine
    }

    static func sample(
        engine: ScoreEngine = sampleEngine(),
        title: String = "Thunder Beat",
        artist: String = "Rock Masters",
        speed: Double = 1,
        outcome: Outcome
    ) -> SessionResultsContent {
        SessionResultsContent(
            title: title,
            artist: artist,
            serverSongId: nil,
            difficulty: .medium,
            level: 50,
            bpm: 140,
            speed: speed,
            score: LiveScoreSnapshot(scoreEngine: engine),
            outcome: outcome
        )
    }
}

#Preview("New best") {
    SessionResultsView(content: .sample(outcome: .newBest(previousBest: 80_000)), onPlayAgain: {}, onDone: {})
}

#Preview("Not a best") {
    SessionResultsView(content: .sample(outcome: .standard(best: 128_450, saved: true)), onPlayAgain: {}, onDone: {})
}

#Preview("Practice run") {
    SessionResultsView(
        content: .sample(speed: 0.75, outcome: .practice(best: 128_450, saved: true)),
        onPlayAgain: {},
        onDone: {}
    )
}

#Preview("Not saved, dark") {
    SessionResultsView(content: .sample(outcome: .standard(best: 80_000, saved: false)), onPlayAgain: {}, onDone: {})
        .preferredColorScheme(.dark)
}
#endif
