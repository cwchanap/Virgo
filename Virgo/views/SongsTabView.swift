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
    let onShowScores: (ScoresSelection) -> Void

    @State private var source = SongsSource.downloaded
    /// The song whose preview badge was tapped last. The service names a song
    /// only once it plays, which is too late for a clip that is still loading.
    @State private var previewedSongID: PersistentIdentifier?
    /// The open song sheet: values copied once in the tap action, outside
    /// rendering. `nil` means no sheet; closing drops the whole value, so
    /// nothing retains model references once the sheet is gone.
    @State private var openSong: SongSheetPrepared?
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

    // swiftlint:disable function_parameter_count
    /// The pure preview-stop rule (VIRGO-39): a clip must not keep playing
    /// without its badge. Gone when the badge's context vanished — server
    /// source, inactive destination, the song no longer listed — or when the
    /// layout is the narrow list and the open sheet is not the previewed
    /// song's: the open sheet counts as a badge for its own song only. (Grid:
    /// the card's badge stays, so the sheet is irrelevant.)
    static func previewBadgeIsGone(
        layoutMode: SongsLayoutMode,
        source: SongsSource,
        isDestinationActive: Bool,
        isPreviewedSongListed: Bool,
        openSheetSongID: PersistentIdentifier?,
        previewedSongID: PersistentIdentifier?
    ) -> Bool {
        guard let previewedSongID else { return false }
        return source == .server
            || !isDestinationActive
            || !isPreviewedSongListed
            || (layoutMode == .rows && openSheetSongID != previewedSongID)
    }
    // swiftlint:enable function_parameter_count

    /// True once the screen no longer offers the last tapped preview badge. A
    /// clip must not start or keep playing without it. Scrolling past it does
    /// not count.
    private func previewBadgeIsGone(layoutMode: SongsLayoutMode) -> Bool {
        Self.previewBadgeIsGone(
            layoutMode: layoutMode,
            source: source,
            isDestinationActive: isDestinationActive,
            isPreviewedSongListed: DownloadedSongsView.downloadedSongs(from: songs)
                .contains { $0.persistentModelID == previewedSongID },
            openSheetSongID: openSong?.content.songID,
            previewedSongID: previewedSongID
        )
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
                audioPlaybackService: audioPlaybackService,
                layoutMode: layoutMode,
                onOpen: { song in
                    // Copied here, in the tap action — nothing that draws
                    // reads a `Song` or `Chart`.
                    openSong = SongSheetPrepared(song: song)
                },
                onPreviewTap: { song in
                    previewedSongID = song.persistentModelID
                    audioPlaybackService.togglePlayback(for: song)
                }
            )
        }
    }

    private func noMatches(layoutMode: SongsLayoutMode) -> some View {
        ScrollView {
            SongsNoMatchesCard(
                searchText: searchText,
                message: "Check the spelling, or look on the server.",
                onClearSearch: { searchText = "" }
            )
            .padding(.horizontal, layoutMode == .grid ? SongsGrid.sidePadding : 16)
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let mode = SongsLayoutMode.forWidth(proxy.size.width)
            let sheetUsesCompactLayout = mode == .rows
            let headerLayout = SongsHeaderLayout.forWidth(proxy.size.width)
            VStack(spacing: 0) {
                SongsHeader(
                    layout: headerLayout,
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

                if let notice = serverSongService.notices.first {
                    ToyboxAlertBar(title: notice.title, message: notice.message, actionLabel: "Dismiss") {
                        serverSongService.dismissNotice()
                    }
                    .padding(.horizontal, mode == .grid ? SongsGrid.sidePadding : 16)
                    .padding(.bottom, 14)
                }

                switch source {
                case .downloaded:
                    downloadedContent(layoutMode: mode)
                case .server:
                    ServerSongsView(
                        serverSongs: filteredServerSongs,
                        hasCached: !serverSongs.isEmpty,
                        searchText: searchText,
                        onClearSearch: { searchText = "" },
                        serverSongService: serverSongService,
                        layout: headerLayout
                    )
                }
            }
            .onChange(of: previewBadgeIsGone(layoutMode: mode)) { _, isGone in
                guard isGone else { return }
                audioPlaybackService.stop()
                previewedSongID = nil
            }
            .onChange(of: allSongs.map(\.persistentModelID)) { _, _ in
                dismissOpenSheetIfSongMissing()
            }
            // Attached to this stable container inside the persistent GeometryReader:
            // layout switches and list/grid rebuilds replace only its children, so the
            // sheet survives them. The same measured width drives the chrome and the
            // sheet layout; width traits do not track a narrow macOS window.
            .toyboxSheet(isPresented: isSheetPresented, isCompactWidth: sheetUsesCompactLayout) {
                if let prepared = openSong {
                    SongSheet(
                        prepared: prepared,
                        previewState: sheetPreviewState(for: prepared),
                        isCompactWidth: sheetUsesCompactLayout,
                        onPlay: { chart in
                            openSong = nil
                            onChartSelect(chart)
                        },
                        onScores: { chart in
                            openSong = nil
                            onShowScores(ScoresSelection(
                                songID: prepared.content.songID,
                                chartID: chart.persistentModelID,
                                showsDetail: true
                            ))
                        },
                        onPreviewTap: {
                            guard SongRelationshipLoader.isModelAvailable(prepared.song),
                                  SongRelationshipLoader.hasStoreRow(prepared.song) else { return }
                            previewedSongID = prepared.content.songID
                            audioPlaybackService.togglePlayback(for: prepared.song)
                        },
                        onClose: { openSong = nil },
                        // Delete removes the audio file: stop the clip at once,
                        // playing or still loading, and clear the badge so it
                        // never restarts — also when the delete fails. Only the
                        // deleted song's own clip: deleting B leaves A's clip
                        // playing or loading.
                        onDelete: {
                            if previewedSongID == prepared.content.songID {
                                audioPlaybackService.stop()
                                previewedSongID = nil
                            }
                            return await serverSongService.deleteLocalSong(prepared.song)
                        }
                    )
                }
            }
        }
        .toyboxSurface()
    }

    /// Another window can delete the open sheet's song from the same store.
    /// Follow the unfiltered library (not the search-filtered rows) and close
    /// the sheet once that song is gone. The sheet's own delete keeps ownership
    /// of its in-progress/success close through `deletingSongs`.
    private func dismissOpenSheetIfSongMissing() {
        guard let prepared = openSong,
              !serverSongService.deletingSongs.contains(prepared.content.songID),
              !allSongs.contains(where: { $0.persistentModelID == prepared.content.songID }) else { return }
        openSong = nil
    }

    /// Swipe-down and Escape dismiss through the same binding as the Close
    /// button: both just drop the open song.
    private var isSheetPresented: Binding<Bool> {
        Binding(
            get: { openSong != nil },
            set: { if !$0 { openSong = nil } }
        )
    }

    /// The sheet ring's state from the copied `hasPreview` — no model read to
    /// draw. Same rule as the card's badge (`DownloadedSongsView.previewState`).
    private func sheetPreviewState(for prepared: SongSheetPrepared) -> ToyboxPreviewState {
        guard prepared.content.hasPreview else { return .disabled }
        let playing = audioPlaybackService.isPlaying ? audioPlaybackService.currentlyPlaying : nil
        return playing == prepared.content.songID ? .playing : .idle
    }
}

/// The card both lists show when the search matches none of their songs.
struct SongsNoMatchesCard: View {
    let searchText: String
    let message: String
    let onClearSearch: () -> Void

    var body: some View {
        ToyboxEmptyStateCard(
            title: "No songs match “\(searchText)”",
            message: message,
            systemImage: "magnifyingglass",
            actionLabel: "Clear search",
            actionStyle: .outline,
            actionAccessibilityIdentifier: "noMatchesClearSearchButton",
            onAction: onClearSearch
        )
        .frame(maxWidth: 620)
        .frame(maxWidth: .infinity)
    }
}
