//
//  SongSheetChartRowFatalTimingTests.swift
//  VirgoTests
//
//  Migrated from the removed picker card (VIRGO-39): the timing-fatal chart
//  from ContentViewTests keeps its verbatim long reason for VoiceOver, the
//  chip wording, and a row where nothing but Play could start practice —
//  and no control on it reaches `onPlay`. Lives in its own suite so the
//  shared chart-row suite stays inside the SwiftLint type-body limit.
//

import SwiftUI
import Testing
@testable import Virgo

#if os(macOS)
import AppKit

@Suite("Song sheet chart row: timing-fatal", .serialized)
@MainActor
struct SongSheetChartRowFatalTimingTests {
    private let viewport = CGSize(width: 560, height: 170)

    @Test("a timing-fatal row keeps the long reason for VoiceOver and never plays")
    func fatalRowKeepsLongReasonAndNeverPlays() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let hard = try Self.makeTimingFatalChart()
            let state = ChartPracticeState.initial(chart: hard)
            #expect(!state.isPracticeEnabled)
            #expect(state.chipText?.hasPrefix("Can't play: ") == true)
            #expect(
                state.reason == "Unsupported chart timing: measure 13 The measure length must be positive."
            )
            #expect(state.accessibilityExplanation.contains("Practice unavailable"))

            let content = try SongSheetFixtures.makeContent(charts: [hard])
            let log = SongSheetFixtures.HitLog()
            let entry = try #require(content.charts.first { $0.difficulty == .hard })
            let canvas = SongSheetChartRow(
                entry: entry,
                chart: hard,
                onPlay: { log.played.append(hard) },
                onScores: { log.scores.append(hard) }
            )
            .frame(width: viewport.width, height: viewport.height)
            .toyboxSurface()
            let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: viewport)
            defer { window.orderOut(nil) }

            let frames = SongSheetHostedSupport.waitFor(window: window, hostingView: hostingView) { frames in
                frames.contains { $0.label.hasPrefix("Can't play: ") }
            }
            #expect(!frames.contains { $0.label == "Play Hard" })
            #expect(!frames.contains { $0.label == "4,200" }, "no trophy chip, even with a best score")
            // Nothing on the row reaches onPlay or onScores: only Play carried it.
            for label in ["Level 70", "Hard"] {
                if let element = frames.first(where: { $0.label == label }) {
                    SongSheetHostedSupport.click(element.frame, in: window, viewport: viewport)
                }
            }
            #expect(log.played.isEmpty && log.scores.isEmpty)
        }
    }

    /// The migrated ContentViewTests chart: measure-13 nonpositive-length
    /// diagnostic, level 70, a best score the row must not advertise.
    private static func makeTimingFatalChart() throws -> Chart {
        let diagnostic = try PersistedRhythmDiagnostic(
            code: .nonpositiveMeasureLength,
            severity: .timingFatal,
            sourceMeasureIndex: 12,
            sourceLineNumber: 8
        )
        let metadata = try ChartRhythmMetadata(
            timeSignature: .fourFour,
            feel: .straight,
            measureLengthOverrides: [],
            bgmStartAnchor: nil,
            timingStatus: .fatal,
            diagnostics: [diagnostic]
        )
        let hard = SwiftUICoverageFixtures.makeChart(difficulty: .hard, level: 70)
        hard.bestScore = 4_200
        try hard.setRhythmMetadata(metadata)
        return hard
    }
}
#endif
