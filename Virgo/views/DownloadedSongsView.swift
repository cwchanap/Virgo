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
    /// Reports which song a card or row opened; `SongsTabView` owns the sheet.
    let onOpen: (Song) -> Void
    let onPreviewTap: (Song) -> Void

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
        layout(for: layoutMode)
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
            ForEach(downloadedSongs, id: \.id) { song in
                SongRow(
                    song: song,
                    isDeleting: serverSongService.isDeleting(song),
                    onOpen: { onOpen(song) }
                )
                .accessibilityIdentifier(Self.rowViewID(for: song))
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
        }
        .listStyle(PlainListStyle())
        .scrollContentBackground(.hidden)
        .background(Color.clear)
    }

    private var downloadedGrid: some View {
        ScrollView {
            LazyVGrid(columns: SongsGrid.downloadedColumns, spacing: SongsGrid.downloadedGap) {
                ForEach(downloadedSongs, id: \.id) { song in
                    SongCard(
                        song: song,
                        previewState: previewState(of: song),
                        clock: audioPlaybackService.clock,
                        clipDuration: audioPlaybackService.duration,
                        isDeleting: serverSongService.isDeleting(song),
                        onOpen: { onOpen(song) },
                        onPreviewTap: { onPreviewTap(song) }
                    )
                }
            }
            .padding(.horizontal, SongsGrid.sidePadding)
            .padding(.bottom, SongsGrid.downloadedGap)
        }
    }
}
