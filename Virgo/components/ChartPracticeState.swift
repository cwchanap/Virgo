//
//  ChartPracticeState.swift
//  Virgo
//
//  Created by Claude Code on 12/26/2025.
//

import SwiftUI
import SwiftData

@MainActor
struct ChartPracticeState: Hashable {
    let isResolved: Bool
    let isPracticeEnabled: Bool
    let badgeTitle: String?
    /// Short chip wording for the song-sheet row; `nil` while loading or when
    /// the chart is playable. The long `reason` stays the gameplay error
    /// screen and VoiceOver wording.
    let chipText: String?
    let reason: String?
    let accessibilityExplanation: String

    static let loading = ChartPracticeState(
        isResolved: false,
        isPracticeEnabled: false,
        badgeTitle: nil,
        chipText: nil,
        reason: nil,
        accessibilityExplanation: String(localized: "Checking chart timing")
    )

    init(chart: Chart) {
        let resolved = RhythmTimelineResolver().resolve(chart: chart)
        guard let fatalDiagnostic = Self.fatalDiagnostic(
            for: resolved,
            bpm: chart.bpm
        ) else {
            self = Self.availableState
            return
        }

        let additionalFatalCount = Self.additionalFatalCount(
            in: resolved.runtimeDiagnostics
        )
        self = Self.unavailableState(
            diagnostic: fatalDiagnostic,
            additionalFatalCount: additionalFatalCount
        )
    }

    static func resolve(chart: Chart) -> ChartPracticeState {
        ChartPracticeState(chart: chart)
    }

    /// Produces an initializer-safe state without traversing SwiftData relationships.
    /// Metadata-fatal charts can render their error immediately; all other charts
    /// remain disabled until ``ChartPracticeStateLoader`` resolves them from a task.
    static func initial(chart: Chart) -> ChartPracticeState {
        switch chart.rhythmMetadataState {
        case let .invalid(code):
            return unavailableState(diagnostic: makeFatalDiagnostic(code: code))
        case let .valid(metadata) where metadata.timingStatus == .fatal:
            let fatalDiagnostics = metadata.diagnostics.filter { $0.severity == .timingFatal }
            let diagnostic = fatalDiagnostics.first ?? metadata.diagnostics.first
            let additionalFatalCount = max(0, fatalDiagnostics.count - 1)
            return unavailableState(
                diagnostic: diagnostic,
                additionalFatalCount: additionalFatalCount
            )
        case .missing, .valid:
            return .loading
        }
    }

    private static let fallbackReason = String(localized: "Unsupported chart timing")

    private static let availableState = ChartPracticeState(
        isResolved: true,
        isPracticeEnabled: true,
        badgeTitle: nil,
        chipText: nil,
        reason: nil,
        accessibilityExplanation: String(localized: "Practice available")
    )

    private init(
        isResolved: Bool,
        isPracticeEnabled: Bool,
        badgeTitle: String?,
        chipText: String?,
        reason: String?,
        accessibilityExplanation: String
    ) {
        self.isResolved = isResolved
        self.isPracticeEnabled = isPracticeEnabled
        self.badgeTitle = badgeTitle
        self.chipText = chipText
        self.reason = reason
        self.accessibilityExplanation = accessibilityExplanation
    }

    private static func unavailableState(
        diagnostic: PersistedRhythmDiagnostic?,
        additionalFatalCount: Int = 0
    ) -> ChartPracticeState {
        var reason = reason(for: diagnostic)
        if additionalFatalCount > 0 {
            // Surface the count of further timing-fatal diagnostics so the badge
            // does not silently drop multi-error charts to a single reason.
            let issueSuffix = additionalFatalCount == 1 ? "" : "s"
            reason = String(
                localized: "\(reason) (+\(additionalFatalCount) more timing issue\(issueSuffix))"
            )
        }
        return ChartPracticeState(
            isResolved: true,
            isPracticeEnabled: false,
            badgeTitle: String(localized: "Timing issue"),
            chipText: chipText(for: diagnostic),
            reason: reason,
            accessibilityExplanation: String(localized: "Practice unavailable. \(reason)")
        )
    }

    /// Chip wording: "Can't play: " plus the diagnostic's short reason, naming
    /// the bar when the diagnostic carries one — only the first timing problem
    /// is shown, so the chip never gets the "(+N more)" suffix.
    private static func chipText(for diagnostic: PersistedRhythmDiagnostic?) -> String {
        let shortReason = diagnostic.map { RhythmDiagnosticPresentation(code: $0.code).shortReason }
            ?? String(localized: "unreadable timing")
        guard let barNumber = diagnostic?.sourceMeasureIndex.map({ $0 + 1 }) else {
            return String(localized: "Can't play: \(shortReason)")
        }
        return String(localized: "Can't play: \(shortReason) in bar \(barNumber)")
    }

    /// Count of timing-fatal diagnostics beyond the primary one already surfaced.
    /// Only the `.fatal` availability path carries multiple runtime diagnostics;
    /// the synthesized single-diagnostic paths (`makeFatalDiagnostic`) pass 0.
    private static func additionalFatalCount(
        in diagnostics: [PersistedRhythmDiagnostic]
    ) -> Int {
        let fatalCount = diagnostics.filter { $0.severity == .timingFatal }.count
        return max(0, fatalCount - 1)
    }

    private static func fatalDiagnostic(
        for resolved: ResolvedChartRhythm,
        bpm: Double
    ) -> PersistedRhythmDiagnostic? {
        switch resolved.availability {
        case .fatal:
            return resolved.runtimeDiagnostics.first { $0.severity == .timingFatal }
                ?? resolved.runtimeDiagnostics.first
        case .legacy:
            return nil
        case .valid:
            break
        }
        guard let timeline = resolved.timeline else {
            return makeFatalDiagnostic(code: .inconsistentPersistedTiming)
        }
        do {
            _ = try RhythmMetronomeSchedule.preflight(timeline: timeline, bpm: bpm)
            return nil
        } catch let error as RhythmTimelineBuildError {
            return makeFatalDiagnostic(code: error.diagnosticCode)
        } catch {
            return makeFatalDiagnostic(code: .inconsistentPersistedTiming)
        }
    }

    private static func makeFatalDiagnostic(
        code: RhythmDiagnosticCode
    ) -> PersistedRhythmDiagnostic {
        do {
            return try PersistedRhythmDiagnostic(code: code, severity: .timingFatal)
        } catch {
            preconditionFailure("Timing-fatal rhythm code has invalid severity: \(code)")
        }
    }

    private static func reason(for diagnostic: PersistedRhythmDiagnostic?) -> String {
        guard let diagnostic else { return fallbackReason }
        let presentation = RhythmDiagnosticPresentation(code: diagnostic.code)
        if let measureIndex = diagnostic.sourceMeasureIndex {
            return String(
                localized: "\(presentation.title): measure \(measureIndex + 1) \(presentation.description)"
            )
        }
        return String(localized: "\(presentation.title): \(presentation.description)")
    }
}
