//
//  ChartScoreState.swift
//  Virgo
//
//  What a chart's saved scores amount to, and the score text, shared by the
//  song sheet and the Scores screen.
//

import Foundation

/// A best score wins even when no attempt rows are saved. Attempts without a
/// positive best show a dash, and no attempts show nothing at all.
enum ChartScoreState: Equatable {
    case best(Int)
    case practiceOnly
    case noAttempts

    /// Reads the model, so only call it outside rendering.
    init(chart: Chart) {
        if chart.bestScore > 0 {
            self = .best(chart.bestScore)
        } else if chart.scoreRecords.contains(where: { !$0.isDeleted }) {
            self = .practiceOnly
        } else {
            self = .noAttempts
        }
    }

    /// The grouped best score ("204,310"), a dash for practice runs only, and
    /// `nil` when there is nothing to show.
    var chipText: String? {
        switch self {
        case .best(let score): Self.scoreText(score)
        case .practiceOnly: "–"
        case .noAttempts: nil
        }
    }

    /// The trophy control shows whenever there are attempts (best or practice only).
    var showsScoresControl: Bool {
        self != .noAttempts
    }

    /// "204,310" in every region: the locale is fixed, so the text never depends
    /// on the device's or the test host's settings.
    static func scoreText(_ score: Int) -> String {
        score.formatted(.number.grouping(.automatic).locale(Locale(identifier: "en_US")))
    }
}
