//
//  SongsTabView.swift
//  Virgo
//
//  Created by Chan Wai Chan on 23/7/2025.
//

import SwiftUI
import SwiftData

// MARK: - Songs Tab with Sub-tabs
struct SongsTabView: View {
    let allSongs: [Song]
    let serverSongs: [ServerSong]
    @ObservedObject var serverSongService: ServerSongService
    @Binding var searchText: String
    @ObservedObject var audioPlaybackService: AudioPlaybackService
    let onChartSelect: (Chart) -> Void

    @State private var source = SongsSource.downloaded
    /// The song whose preview badge was tapped last. The service names a song
    /// only once it plays, which is too late for a clip that is still loading.
    @State private var previewedSongID: PersistentIdentifier?
    @Environment(\.isDestinationActive) private var isDestinationActive

    // Computed property for filtered songs
    var songs: [Song] {
        if searchText.isEmpty {
            return allSongs
        } else {
            return allSongs.filter { song in
                song.title.localizedCaseInsensitiveContains(searchText) ||
                    song.artist.localizedCaseInsensitiveContains(searchText)
            }
        }
    }

    // Computed property for filtered server songs
    var filteredServerSongs: [ServerSong] {
        if searchText.isEmpty {
            return serverSongs
        } else {
            return serverSongs.filter { song in
                song.title.localizedCaseInsensitiveContains(searchText) ||
                    song.artist.localizedCaseInsensitiveContains(searchText)
            }
        }
    }

    /// True once the screen no longer offers the last tapped preview badge. A clip
    /// must not start or keep playing without it. Scrolling past it does not count.
    private func previewBadgeIsGone(layoutMode: SongsLayoutMode) -> Bool {
        guard let previewedSongID else { return false }
        return layoutMode == .rows || source == .server || !isDestinationActive
            || !DownloadedSongsView.downloadedSongs(from: songs)
                .contains { $0.persistentModelID == previewedSongID }
    }

    /// First run, no matches, or the downloaded songs.
    @ViewBuilder
    private func downloadedContent(layoutMode: SongsLayoutMode) -> some View {
        if DownloadedSongsView.downloadedSongs(from: allSongs).isEmpty {
            SongsFirstRunView(showsConfetti: layoutMode == .grid) { source = .server }
        } else if DownloadedSongsView.downloadedSongs(from: songs).isEmpty {
            noMatches(layoutMode: layoutMode)
        } else {
            DownloadedSongsView(
                songs: songs,
                serverSongService: serverSongService,
                audioPlaybackService: audioPlaybackService,
                layoutMode: layoutMode,
                onChartSelect: onChartSelect,
                onPreviewTap: { song in
                    previewedSongID = song.persistentModelID
                    audioPlaybackService.togglePlayback(for: song)
                }
            )
        }
    }

    private func noMatches(layoutMode: SongsLayoutMode) -> some View {
        ScrollView {
            ToyboxEmptyStateCard(
                title: "No songs match “\(searchText)”",
                message: "Check the spelling, or look on the server.",
                systemImage: "magnifyingglass",
                actionLabel: "Clear search",
                actionStyle: .outline,
                actionAccessibilityIdentifier: "noMatchesClearSearchButton",
                onAction: { searchText = "" }
            )
            .frame(maxWidth: 620)
            .padding(.horizontal, layoutMode == .grid ? SongsGrid.sidePadding : 16)
            .frame(maxWidth: .infinity)
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let mode = SongsLayoutMode.forWidth(proxy.size.width)
            VStack(spacing: 0) {
                SongsHeader(
                    layout: SongsHeaderLayout.forWidth(proxy.size.width),
                    source: $source,
                    searchText: $searchText,
                    downloadedCount: DownloadedSongsView.downloadedSongs(from: allSongs).count,
                    serverCount: serverSongs.count,
                    isRefreshing: serverSongService.isRefreshing,
                    onRefresh: { Task { await serverSongService.refreshCatalog() } }
                )
                .padding(.horizontal, mode == .grid ? SongsGrid.sidePadding : 16)
                .padding(.top, mode == .grid ? 30 : 12)
                .padding(.bottom, mode == .grid ? 23 : 12)

                switch source {
                case .downloaded:
                    downloadedContent(layoutMode: mode)
                case .server:
                    ServerSongsView(
                        serverSongs: filteredServerSongs,
                        serverSongService: serverSongService,
                        layoutMode: mode
                    )
                }
            }
            .onChange(of: previewBadgeIsGone(layoutMode: mode)) { _, isGone in
                guard isGone else { return }
                audioPlaybackService.stop()
                previewedSongID = nil
            }
        }
        .toyboxSurface()
        .alert(item: $serverSongService.errorMessage) { message in
            Alert(
                title: Text("Error"),
                message: Text(message.text),
                dismissButton: .cancel(Text("OK"))
            )
        }
        .alert(item: $serverSongService.warningMessage) { message in
            Alert(
                title: Text("Imported with warnings"),
                message: Text(message.text),
                dismissButton: .cancel(Text("OK"))
            )
        }
    }
}
