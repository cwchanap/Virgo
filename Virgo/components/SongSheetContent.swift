//
//  SongSheetContent.swift
//  Virgo
//
//  Plain values for one song and its charts, built once when the song is
//  tapped, outside rendering (VIRGO-39). The song sheet draws only these
//  values and never reads a `Song` or `Chart` again to draw, so delete can
//  remove the song while its sheet is still on screen.
//

import SwiftData
import SwiftUI

// MARK: - Score state

/// The three score states a song-sheet chart row can show. A best score wins
/// even when no attempt rows are saved; attempts without a full-speed best
/// show a dash; no attempts shows no chip at all.
enum SongSheetScoreState: Equatable {
    case best(Int)
    case slowedOnly
    case noAttempts

    /// Fixed locale, so the grouped score text never depends on the device's
    /// or test host's region settings.
    private static let displayLocale = Locale(identifier: "en_US")

    /// Chip text: the grouped best score ("204,310") or a dash for
    /// slowed-only; `nil` when the row shows no chip.
    var chipText: String? {
        switch self {
        case .best(let score):
            // Automatic grouping under the pinned en_US locale = thousands
            // separators, deterministic regardless of the device region.
            return score.formatted(
                .number.grouping(.automatic).locale(Self.displayLocale)
            )
        case .slowedOnly:
            return "–"
        case .noAttempts:
            return nil
        }
    }

    /// The trophy chip shows whenever there are attempts (best or slowed-only).
    var showsScoresChip: Bool {
        self != .noAttempts
    }
}

// MARK: - Chart entry

/// One chart's copied values for the song sheet. `@MainActor` because the
/// carried `ChartPracticeState` is.
@MainActor
struct SongSheetChartEntry: Equatable {
    let id: PersistentIdentifier
    let difficulty: Difficulty
    let level: Int
    let noteCount: Int
    let scoreState: SongSheetScoreState
    /// Copied timing fingerprint — the row's `.task(id:)` trigger. Views must
    /// never read `chart.timingFingerprint` during rendering.
    let timingFingerprint: ChartTimingFingerprint
    /// What is already known about the chart's timing at tap time.
    let initialPracticeState: ChartPracticeState

    /// Play reads "Play Easy".
    var playAccessibilityLabel: String {
        "Play \(difficulty.rawValue)"
    }

    /// The trophy chip reads "Best score 204,310. Show scores for Easy." or
    /// "No full-speed score yet. Show scores for Medium."
    var scoresAccessibilityLabel: String {
        switch scoreState {
        case .best:
            return "Best score \(scoreState.chipText ?? ""). Show scores for \(difficulty.rawValue)."
        case .slowedOnly:
            return "No full-speed score yet. Show scores for \(difficulty.rawValue)."
        case .noAttempts:
            return ""
        }
    }
}

// MARK: - Content

/// Everything the song sheet draws, copied from the tapped `Song` through
/// `SongRelationshipLoader.relationshipData(for:)`, which already drops
/// unavailable models.
@MainActor
struct SongSheetContent: Equatable {
    let songID: PersistentIdentifier
    let title: String
    let artist: String
    let bpmText: String
    /// The copied tint source: `ToyboxSongTint.candy(for:)` over this stays
    /// the exact rule the song card and row use, without reading the model.
    let serverSongId: String?
    let hasPreview: Bool
    /// Time signature, duration, genre — in this order, empty values skipped.
    let headerChips: [String]
    /// Sorted by difficulty, then level.
    let charts: [SongSheetChartEntry]

    init(song: Song) {
        guard SongRelationshipLoader.isModelAvailable(song) else {
            self.songID = song.persistentModelID
            self.title = ""
            self.artist = ""
            self.bpmText = ""
            self.serverSongId = nil
            self.hasPreview = false
            self.headerChips = []
            self.charts = []
            return
        }
        let data = SongRelationshipLoader.relationshipData(for: song)
        self.songID = song.persistentModelID
        self.title = song.title
        self.artist = song.artist
        self.bpmText = PracticeSettingsService.roundedBPMText(song.bpm)
        self.serverSongId = song.serverSongId
        self.hasPreview = ContentStartupPolicy.shouldUsePreviewPlayer(for: song)
        self.headerChips = [song.timeSignature.rawValue, song.duration, song.genre]
            .filter { !$0.isEmpty }
        self.charts = data.charts
            .map(Self.entry(for:))
            .sorted { ($0.difficulty.sortOrder, $0.level) < ($1.difficulty.sortOrder, $1.level) }
    }

    var tint: ToyboxCandy {
        ToyboxSongTint.candy(for: serverSongId)
    }

    /// The sheet's VoiceOver title.
    var accessibilityTitle: String {
        "\(title): choose difficulty"
    }

    private static func entry(for chart: Chart) -> SongSheetChartEntry {
        SongSheetChartEntry(
            id: chart.persistentModelID,
            difficulty: chart.difficulty,
            level: chart.level,
            noteCount: chart.notesCount,
            scoreState: scoreState(for: chart),
            timingFingerprint: chart.timingFingerprint,
            initialPracticeState: ChartPracticeState.initial(chart: chart)
        )
    }

    /// Best wins even when no attempt rows are saved; slowed-only needs at
    /// least one attempt that is not deleted; otherwise there are no attempts.
    private static func scoreState(for chart: Chart) -> SongSheetScoreState {
        if chart.bestScore > 0 { return .best(chart.bestScore) }
        if chart.scoreRecords.contains(where: { !$0.isDeleted }) { return .slowedOnly }
        return .noAttempts
    }
}

// MARK: - Content + chart references

/// The song sheet's content together with its charts, built once when the
/// song is tapped, outside rendering. `charts` matches `content.charts` by
/// index — the content's single difficulty-then-level sort fixed both orders
/// at build time, so rendering pairs rows by index and never reads a `Song`
/// or `Chart` again to draw. The `Chart` references exist only to start each
/// row's timing check and to open its scores.
@MainActor
struct SongSheetPrepared {
    let content: SongSheetContent
    let charts: [Chart]
    /// The tapped song, for actions only (the sheet's preview toggle reads it
    /// to start the clip) — never to draw. Closing the sheet drops the whole
    /// prepared value, so nothing retains model references once it is gone.
    let song: Song

    init(song: Song) {
        self.content = SongSheetContent(song: song)
        self.song = song
        let chartsByID = Dictionary(
            SongRelationshipLoader.relationshipData(for: song).charts.map {
                ($0.persistentModelID, $0)
            },
            uniquingKeysWith: { first, _ in first }
        )
        self.charts = content.charts.compactMap { chartsByID[$0.id] }
    }
}
