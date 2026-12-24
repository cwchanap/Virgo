//
//  DownloadedSongsView.swift
//  Virgo
//
//  Created by Chan Wai Chan on 23/7/2025.
//

import SwiftUI
import SwiftData

// MARK: - Downloaded Songs View
struct DownloadedSongsView: View {
    @Environment(\.theme) private var theme
    static let emptyStateViewID = "downloaded-empty-state"

    static func rowViewID(for song: Song) -> String {
        let stableSongID = PersistentIdentifierPersistenceKey.canonicalKey(
            for: song.persistentModelID,
            logPrefix: "DownloadedSongsView"
        )
        return "downloaded-song-row-\(stableSongID)"
    }

    let songs: [Song]
    @ObservedObject var serverSongService: ServerSongService
    @ObservedObject var audioPlaybackService: AudioPlaybackService
    let layoutMode: SongsLayoutMode
    let onChartSelect: (Chart) -> Void
    let onPreviewTap: (Song) -> Void

    // Sheet target for the grid's difficulty picker. Identifiable wrapper keeps
    // `.sheet(item:)` independent of Song's own Identifiable conformance.
    private struct PickerTarget: Identifiable {
        let song: Song
        var id: PersistentIdentifier { song.persistentModelID }
    }
    @State private var pickerTarget: PickerTarget?

    // Filter to show only downloaded songs (server-imported)
    var downloadedSongs: [Song] {
        Self.downloadedSongs(from: songs)
    }

    static func downloadedSongs(from songs: [Song]) -> [Song] {
        songs.filter { song in
            SongRelationshipLoader.isModelAvailable(song) && song.isServerImported
        }
    }

    /// What a song's preview badge shows. `playing` is the song whose clip is
    /// audible; a paused one passes `nil`.
    static func previewState(for song: Song, playing: PersistentIdentifier?) -> ToyboxPreviewState {
        guard ContentStartupPolicy.shouldUsePreviewPlayer(for: song) else { return .disabled }
        return playing == song.persistentModelID ? .playing : .idle
    }

    private func previewState(of song: Song) -> ToyboxPreviewState {
        Self.previewState(
            for: song,
            playing: audioPlaybackService.isPlaying ? audioPlaybackService.currentlyPlaying : nil
        )
    }

    var body: some View {
        // A stable container, so switching layouts does not dismiss the sheet.
        ZStack {
            layout(for: layoutMode)
        }
        .sheet(item: $pickerTarget) { target in
            DifficultyPickerSheet(
                song: target.song,
                onChartSelect: onChartSelect,
                onDismiss: { pickerTarget = nil }
            )
        }
    }

    @ViewBuilder
    private func layout(for mode: SongsLayoutMode) -> some View {
        switch mode {
        case .grid: downloadedGrid
        case .rows: downloadedList
        }
    }

    private var downloadedList: some View {
        List {
            if !downloadedSongs.isEmpty {
                ForEach(downloadedSongs, id: \.id) { song in
                    SongRow(
                        song: song,
                        isDeleting: serverSongService.isDeleting(song),
                        onOpen: { pickerTarget = PickerTarget(song: song) }
                    )
                    .accessibilityIdentifier(Self.rowViewID(for: song))
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
            } else {
                emptyState
                    .listRowBackground(Color.clear)
                    .id(Self.emptyStateViewID)
            }
        }
        .listStyle(PlainListStyle())
        .scrollContentBackground(.hidden)
        .background(Color.clear)
    }

    private var downloadedGrid: some View {
        Group {
            if downloadedSongs.isEmpty {
                emptyState
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .id(Self.emptyStateViewID)
            } else {
                ScrollView {
                    LazyVGrid(columns: SongsGrid.downloadedColumns, spacing: SongsGrid.downloadedGap) {
                        ForEach(downloadedSongs, id: \.id) { song in
                            SongCard(
                                song: song,
                                previewState: previewState(of: song),
                                clock: audioPlaybackService.clock,
                                clipDuration: audioPlaybackService.duration,
                                isDeleting: serverSongService.isDeleting(song),
                                onOpen: { pickerTarget = PickerTarget(song: song) },
                                onPreviewTap: { onPreviewTap(song) }
                            )
                        }
                    }
                    .padding(.horizontal, SongsGrid.sidePadding)
                    .padding(.bottom, SongsGrid.downloadedGap)
                }
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "arrow.down.circle")
                .font(.system(size: 50))
                .foregroundColor(theme.secondary)

            Text("No Downloaded Songs")
                .font(.title2)
                .foregroundColor(theme.primary)

            Text("Download songs from the Server tab to see them here")
                .font(.body)
                .foregroundColor(theme.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

}
