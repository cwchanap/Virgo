//
//  LibraryView.swift
//  Virgo
//
//  Created by Claude Code on 27/7/2025.
//

import SwiftUI
import SwiftData

struct LibraryView: View {
    let songs: [Song]
    @Environment(\.theme) private var theme

    static func rowViewID(for song: Song) -> String {
        let stableSongID = PersistentIdentifierPersistenceKey.canonicalKey(
            for: song.persistentModelID,
            logPrefix: "LibraryView"
        )
        return "library-song-row-\(stableSongID)"
    }

    var downloadedSongs: [Song] {
        Self.downloadedSongs(from: songs)
    }

    static func downloadedSongs(from songs: [Song]) -> [Song] {
        songs.filter { song in
            SongRelationshipLoader.isModelAvailable(song) && song.isServerImported
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                VStack(spacing: 0) {
                    headerSection
                    if downloadedSongs.isEmpty {
                        emptyState
                    } else {
                        songsList
                    }
                }
            }
            .appSurface()
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        VStack(spacing: 10) {
            HStack {
                VStack(alignment: .leading) {
                    Text("Downloaded Songs")
                        .font(AppType.display)
                        .foregroundColor(theme.primary)
                    Text("\(downloadedSongs.count) songs downloaded")
                        .font(.plexMono(13))
                        .foregroundColor(theme.secondary)
                }
                Spacer()
                Image(systemName: "arrow.down.circle.fill")
                    .font(.title2)
                    .foregroundColor(theme.secondary)
            }
            .padding(.horizontal)
            .padding(.top)
        }
        .padding(.top, 20)
        .padding(.bottom, 16)
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "arrow.down.circle")
                .font(.system(size: 64))
                .foregroundColor(theme.rule)

            VStack(spacing: 8) {
                Text("No Downloaded Songs")
                    .font(AppType.headline)
                    .foregroundColor(theme.primary)

                Text("Download songs from the server to see them here")
                    .font(.body)
                    .foregroundColor(theme.secondary)
                    .multilineTextAlignment(.center)
            }
            Spacer()
        }
        .padding(.horizontal, 32)
    }

    // MARK: - Songs List

    private var songsList: some View {
        List {
            ForEach(downloadedSongs, id: \.id) { song in
                NavigationLink {
                    SongScoresView(song: song)
                } label: {
                    SavedSongRow(song: song)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(Self.rowViewID(for: song))
                .accessibilityLabel("\(song.title), \(song.artist)")
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
        }
        .listStyle(PlainListStyle())
        .scrollContentBackground(.hidden)
        .background(Color.clear)
    }
}

struct SavedSongRow: View {
    let song: Song
    @Environment(\.theme) private var theme

    // Cache relationship-derived display values to avoid faulting SwiftData
    // relationships (song.availableDifficulties) during view rendering. Matches
    // the pattern used by SongCard and SongRow.
    @State private var availableDifficulties: [Difficulty] = []

    var body: some View {
        LedgerRow {
            HStack(spacing: 12) {
                songInfoSection
                Spacer()
                trailingSection
            }
        }
        .loadSongRelationships(for: song) { data in
            availableDifficulties = data.availableDifficulties
        }
    }

    // MARK: - Song Info

    private var songInfoSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(song.title)
                .font(AppType.headline)
                .lineLimit(1)
                .foregroundColor(theme.primary)

            Text(song.artist)
                .font(.subheadline)
                .foregroundColor(theme.secondary)
                .lineLimit(1)

            HStack(spacing: 12) {
                let bpmText = song.bpm.truncatingRemainder(dividingBy: 1) == 0
                    ? String(format: "%.0f", song.bpm)
                    : String(format: "%.2f", song.bpm)
                Label("\(bpmText) BPM", systemImage: "metronome")
                Label(song.duration, systemImage: "clock")
                Label(song.genre, systemImage: "music.quarternote.3")
            }
            .font(.plexMono(11))
            .foregroundColor(theme.secondary)
        }
    }

    // MARK: - Trailing Section

    private var trailingSection: some View {
        HStack(spacing: 2) {
            ForEach(availableDifficulties, id: \.self) { difficulty in
                DifficultyPips(difficulty: difficulty, showLabel: false)
            }
        }
    }
}

#Preview {
    LibraryView(songs: [])
        .modelContainer(for: Song.self, inMemory: true)
}
