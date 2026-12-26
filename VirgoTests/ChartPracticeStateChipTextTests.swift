import SwiftData
import Testing
@testable import Virgo

@Suite("Chart Practice State Chip Text Tests")
@MainActor
struct ChartPracticeStateChipTextTests {
    /// The spec's short-reason table, keyed by diagnostic code. The key set is
    /// asserted equal to `RhythmDiagnosticCode.allCases`, so a new or renamed
    /// code fails here until it has a reason.
    private static let shortReasons: [RhythmDiagnosticCode: String] = [
        .unsupportedTimeSignature: "odd time signature",
        .malformedTimeSignature: "unreadable time signature",
        .conflictingTimeSignature: "conflicting time signatures",
        .malformedFeel: "unknown rhythm feel",
        .unsupportedFeel: "unknown rhythm feel",
        .conflictingFeel: "unknown rhythm feel",
        .malformedMeasureLength: "wrong bar length",
        .nonpositiveMeasureLength: "wrong bar length",
        .conflictingMeasureLength: "wrong bar length",
        .measureLimitExceeded: "too many bars",
        .arithmeticOverflow: "timing too complex",
        .resolutionLimitExceeded: "timing too complex",
        .rhythmMaterializationLimitExceeded: "timing too complex",
        .unsupportedMetadataVersion: "unreadable timing",
        .inexactGridProjection: "unreadable timing",
        .inconsistentPersistedTiming: "unreadable timing",
        .unsupportedTupletRatio: "unreadable timing",
        .unsupportedDotCount: "unreadable timing",
        .incompleteTuplet: "unreadable timing",
        .ambiguousBeatGrouping: "unreadable timing",
        .indeterminateTerminalDuration: "unreadable timing",
        .manualDurationOffGrid: "unreadable timing",
        .manualTimelineUnavailable: "unreadable timing"
    ]

    private func fatalChart(
        code: RhythmDiagnosticCode,
        sourceMeasureIndex: Int? = nil
    ) throws -> Chart {
        let diagnostic = try PersistedRhythmDiagnostic(
            code: code,
            severity: .timingFatal,
            sourceMeasureIndex: sourceMeasureIndex
        )
        let metadata = try ChartRhythmMetadata(
            timeSignature: nil,
            feel: .straight,
            measureLengthOverrides: [],
            bgmStartAnchor: nil,
            timingStatus: .fatal,
            diagnostics: [diagnostic]
        )
        let chart = Chart(difficulty: .easy)
        try chart.setRhythmMetadata(metadata)
        return chart
    }

    @Test("every diagnostic code has the spec's short reason")
    func shortReasonsCoverEveryDiagnosticCode() {
        #expect(Set(Self.shortReasons.keys) == Set(RhythmDiagnosticCode.allCases))
        for (code, reason) in Self.shortReasons {
            #expect(RhythmDiagnosticPresentation(code: code).shortReason == reason)
        }
    }

    @Test("chip text for every timing-fatal code, with and without a named bar")
    func chipTextCoversEveryTimingFatalCode() throws {
        for code in RhythmDiagnosticCode.allCases where code.requiredSeverity == .timingFatal {
            let reason = try #require(Self.shortReasons[code])
            let withoutBar = ChartPracticeState.initial(chart: try fatalChart(code: code))
            #expect(withoutBar.chipText == "Can't play: \(reason)")

            let inBar = ChartPracticeState.initial(
                chart: try fatalChart(code: code, sourceMeasureIndex: 33)
            )
            #expect(inBar.chipText == "Can't play: \(reason) in bar 34")
        }
    }

    @Test("a fatal chart with no diagnostic falls back to unreadable timing")
    func chipTextWithoutDiagnosticUsesUnreadableTimingFallback() throws {
        let metadata = try ChartRhythmMetadata(
            timeSignature: nil,
            feel: .straight,
            measureLengthOverrides: [],
            bgmStartAnchor: nil,
            timingStatus: .fatal,
            diagnostics: []
        )
        let chart = Chart(difficulty: .easy)
        try chart.setRhythmMetadata(metadata)

        let state = ChartPracticeState.initial(chart: chart)

        #expect(state.chipText == "Can't play: unreadable timing")
        #expect(state.reason == "Unsupported chart timing")
    }

    @Test("spec acceptance: unsupported time signature in the 34th bar")
    func chipTextNamesTheBarExactlyAsSpecified() throws {
        let state = ChartPracticeState.initial(
            chart: try fatalChart(code: .unsupportedTimeSignature, sourceMeasureIndex: 33)
        )
        #expect(state.chipText == "Can't play: odd time signature in bar 34")
    }

    @Test("playable state has no chip text")
    func playableStateHasNoChipText() throws {
        let context = TestContainer.isolatedContainer().context
        let chart = Chart(difficulty: .easy)
        context.insert(chart)
        try context.save()

        let state = ChartPracticeState.resolve(chart: chart)

        #expect(state.isPracticeEnabled)
        #expect(state.chipText == nil)
        #expect(state.badgeTitle == nil)
        #expect(state.reason == nil)
    }
}
