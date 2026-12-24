//
//  SongCard.swift
//  Virgo
//
//  Downloaded-song card for the wide-width grid layout. Tapping the info area
//  opens the difficulty picker; the footer button plays the preview.
//

import SwiftUI
import SwiftData

struct SongCard: View {
    let song: Song
    let previewState: ToyboxPreviewState
    let isDeleting: Bool
    let onOpen: () -> Void
    let onPreviewTap: () -> Void

    private var isPlaying: Bool { previewState == .playing }

    @Environment(\.theme) private var theme

    @State private var chartCount: Int = 0
    @State private var availableDifficulties: [Difficulty] = []

    static func cardViewID(for song: Song) -> String {
        let stableSongID = PersistentIdentifierPersistenceKey.canonicalKey(
            for: song.persistentModelID,
            logPrefix: "SongCard"
        )
        return "downloadedSongCard-\(stableSongID)"
    }

    /// Unique per-song identifier for the card's open button so UI tests can
    /// target a specific card without every card sharing the same id.
    static func cardOpenButtonID(for song: Song) -> String {
        let stableSongID = PersistentIdentifierPersistenceKey.canonicalKey(
            for: song.persistentModelID,
            logPrefix: "SongCardOpen"
        )
        return "downloadedSongCardOpenButton-\(stableSongID)"
    }

    /// Unique per-song identifier for the card's play/pause button so UI tests
    /// can follow the same control across its label change.
    static func cardPlayButtonID(for song: Song) -> String {
        let stableSongID = PersistentIdentifierPersistenceKey.canonicalKey(
            for: song.persistentModelID,
            logPrefix: "SongCardPlay"
        )
        return "downloadedSongPlayButton-\(stableSongID)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            infoButton
            RuleDivider()
            footer
        }
        .padding(Spacing.md)
        .background(isPlaying ? theme.accent.opacity(0.12) : theme.raised)
        .cornerRadius(Radius.md)
        .overlay(
            RoundedRectangle(cornerRadius: Radius.md)
                .stroke(theme.rule, lineWidth: RuleWeight.hairline)
        )
        .loadSongRelationships(for: song) { data in
            chartCount = data.chartCount
            availableDifficulties = data.availableDifficulties
        }
        .accessibilityIdentifier(Self.cardViewID(for: song))
    }

    private var infoButton: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(song.title)
                    .font(AppType.headline)
                    .foregroundColor(theme.primary)
                    .lineLimit(1)
                Text(song.artist)
                    .font(.subheadline)
                    .foregroundColor(theme.secondary)
                    .lineLimit(1)
                HStack(spacing: Spacing.sm) {
                    TempoMark(bpm: song.bpm)
                    Text(song.genre)
                        .font(.plexMono(11))
                        .foregroundColor(theme.secondary)
                        .lineLimit(1)
                }
                difficultyPipsRow
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainButtonStyle())
        .disabled(isDeleting)
        .accessibilityIdentifier(Self.cardOpenButtonID(for: song))
    }

    private var difficultyPipsRow: some View {
        HStack(spacing: Spacing.sm) {
            ForEach(availableDifficulties, id: \.self) { difficulty in
                DifficultyPips(difficulty: difficulty, showLabel: false)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: Spacing.md) {
            Button(action: onPreviewTap) {
                Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 28))
                    .foregroundColor(isPlaying ? theme.accent : theme.primary)
            }
            .buttonStyle(PlainButtonStyle())
            .disabled(isDeleting || previewState == .disabled)
            .accessibilityLabel(isPlaying ? "Pause" : "Play")
            .accessibilityIdentifier(Self.cardPlayButtonID(for: song))

            Text("\(chartCount) charts")
                .font(.caption2)
                .foregroundColor(theme.secondary)

            Spacer()
        }
    }
}
