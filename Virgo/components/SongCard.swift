//
//  SongCard.swift
//  Virgo
//
//  Downloaded-song card for the wide-width grid. Preview, title and Play are
//  separate controls; title and Play both open the difficulty picker.
//

import SwiftUI
import SwiftData

struct SongCard: View {
    let song: Song
    let previewState: ToyboxPreviewState
    let clock: PlaybackClock
    /// Length of the clip being previewed, not of the song.
    let clipDuration: TimeInterval
    let isDeleting: Bool
    let onOpen: () -> Void
    let onPreviewTap: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    @State private var availableDifficulties: [Difficulty] = []

    static func cardViewID(for song: Song) -> String {
        viewID("downloadedSongCard", for: song)
    }

    static func cardOpenButtonID(for song: Song) -> String {
        viewID("downloadedSongCardOpenButton", for: song)
    }

    static func cardPreviewButtonID(for song: Song) -> String {
        viewID("downloadedSongPreviewButton", for: song)
    }

    static func cardPlayButtonID(for song: Song) -> String {
        viewID("downloadedSongPlayButton", for: song)
    }

    /// Unique per-song identifier, so UI tests can follow one song's control.
    private static func viewID(_ prefix: String, for song: Song) -> String {
        let stableSongID = PersistentIdentifierPersistenceKey.canonicalKey(
            for: song.persistentModelID,
            logPrefix: "SongCard"
        )
        return "\(prefix)-\(stableSongID)"
    }

    private var previewLabel: String {
        switch previewState {
        case .idle: "Preview \(song.title)"
        case .playing: "Pause preview of \(song.title)"
        case .disabled: "No preview for \(song.title)"
        }
    }

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let tint = ToyboxSongTint.candy(for: song.serverSongId)
        ToyboxCard(padding: 16, tint: tint) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    ToyboxDrumRing(
                        bpmText: PracticeSettingsService.roundedBPMText(song.bpm),
                        tint: tint,
                        preview: ToyboxPreviewAction(
                            state: previewState,
                            accessibilityLabel: previewLabel,
                            accessibilityIdentifier: Self.cardPreviewButtonID(for: song),
                            action: onPreviewTap
                        )
                    )
                    VStack(alignment: .leading, spacing: 2) {
                        titleButton(theme: theme)
                        durationLine(theme: theme)
                    }
                }
                HStack(spacing: 8) {
                    ToyboxDifficultyPads(available: Set(availableDifficulties))
                    Spacer(minLength: 0)
                    ToyboxRoundIconButton(
                        systemImage: "play.fill",
                        accessibilityLabel: "Play \(song.title)",
                        diameter: 52,
                        prominent: true,
                        action: onOpen
                    )
                    .accessibilityIdentifier(Self.cardPlayButtonID(for: song))
                }
            }
        }
        .disabled(isDeleting)
        .loadSongRelationships(for: song) { data in
            availableDifficulties = data.availableDifficulties
        }
        // A container, so the card's identifier does not leak onto its controls.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Self.cardViewID(for: song))
    }

    private func titleButton(theme: ToyboxTheme) -> some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .font(ToyboxType.cardTitle)
                    .foregroundStyle(theme.ink)
                Text(song.artist)
                    .font(ToyboxType.rubik(15, weight: .medium))
                    .foregroundStyle(theme.mutedText)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(Self.cardOpenButtonID(for: song))
    }

    @ViewBuilder
    private func durationLine(theme: ToyboxTheme) -> some View {
        if previewState == .playing {
            PreviewElapsedLabel(clock: clock, clipDuration: clipDuration)
        } else {
            Text(song.duration)
                .font(ToyboxType.rubik(13, weight: .medium))
                .foregroundStyle(theme.mutedText)
                .lineLimit(1)
        }
    }
}

/// The only view that follows the playback clock, so a tick redraws this line alone.
private struct PreviewElapsedLabel: View {
    @ObservedObject var clock: PlaybackClock
    let clipDuration: TimeInterval

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "waveform")
                .symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
                .accessibilityHidden(true)
            Text("\(Self.time(clock.currentTime)) / \(Self.time(clipDuration))")
                .monospacedDigit()
                .lineLimit(1)
        }
        .font(ToyboxType.rubik(13, weight: .extraBold))
        .foregroundStyle(ToyboxTheme.resolve(colorScheme).ink)
    }

    private static func time(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond(
            padMinuteToLength: 1,
            roundFractionalSeconds: .down
        )))
    }
}
