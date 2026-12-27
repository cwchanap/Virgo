//
//  SongSheetChartRowFatalTimingTests.swift
//  VirgoTests
//
//  Migrated from the removed picker card (VIRGO-39): the timing-fatal chart
//  from ContentViewTests keeps its verbatim long reason for VoiceOver, the
//  chip wording, and a row where nothing but Play could start practice —
//  and no control on it reaches `onPlay`. Also the reason chip's VoiceOver
//  label itself: the long explanation, only on unplayable rows. Lives in
//  its own suite so the shared chart-row suite stays inside the SwiftLint
//  type-body limit.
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
                frames.contains { $0.label.hasPrefix("Practice unavailable") }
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

    @Test("the unplayable chip reads the long explanation; playable and checking rows never do")
    func reasonChipReadsTheLongExplanationOnlyWhenUnplayable() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let expert = try SongSheetFixtures.makeFatalChartWithCode(
                .nonpositiveMeasureLength, bar: 12, difficulty: .expert
            )
            let explanation = try #require(
                await chipLabel(
                    try entry(try SongSheetFixtures.makeContent(charts: [expert]), difficulty: .expert),
                    chart: expert,
                    wait: { $0.contains { $0.label.contains("Practice unavailable") } }
                ),
                "no long explanation element on the unplayable row"
            )
            #expect(explanation.contains("The measure length must be positive."))

            // A playable row and one still being checked expose no such element.
            let easy = SwiftUICoverageFixtures.makeChart(difficulty: .easy, level: 30)
            let resolved = ChartPracticeStateLoader()
            await resolved.load(chart: easy)
            #expect(
                try await chipLabel(
                    try entry(try SongSheetFixtures.makeContent(charts: [easy]), difficulty: .easy),
                    chart: easy,
                    loader: resolved,
                    wait: { $0.contains { $0.label == "Play Easy" } }
                ) == nil
            )

            let hard = SwiftUICoverageFixtures.makeChart(difficulty: .hard)
            let gate = SongSheetFixtures.Gate()
            let checking = ChartPracticeStateLoader(wait: { await gate.wait() })
            #expect(
                try await chipLabel(
                    try entry(try SongSheetFixtures.makeContent(charts: [hard]), difficulty: .hard),
                    chart: hard,
                    loader: checking,
                    wait: { $0.contains { $0.label == "Play Hard" } }
                ) == nil
            )
        }
    }

    /// Mounts one row, waits for `wait`, then returns the reason chip's
    /// VoiceOver label (nil when no such element exists).
    private func chipLabel(
        _ entry: SongSheetChartEntry,
        chart: Chart,
        loader: ChartPracticeStateLoader? = nil,
        wait: @escaping ([HostedAccessibilityElementFrameInfo]) -> Bool
    ) async throws -> String? {
        let canvas = SongSheetChartRow(
            entry: entry,
            chart: chart,
            onPlay: {},
            onScores: {},
            loader: loader
        )
        .frame(width: viewport.width, height: viewport.height)
        .toyboxSurface()
        let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: viewport)
        defer { window.orderOut(nil) }
        let frames = SongSheetHostedSupport.waitFor(window: window, hostingView: hostingView, condition: wait)
        return frames.first { $0.label.contains("Practice unavailable") }?.label
    }

    private func entry(_ content: SongSheetContent, difficulty: Difficulty) throws -> SongSheetChartEntry {
        try #require(content.charts.first { $0.difficulty == difficulty })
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
