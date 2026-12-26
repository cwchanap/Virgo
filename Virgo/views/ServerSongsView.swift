//
//  ServerSongsView.swift
//  Virgo
//
//  Created by Chan Wai Chan on 23/7/2025.
//

import SwiftUI
import SwiftData

/// What the Server list shows. "Cached" means the whole catalog, before the search filter.
enum ServerCatalogDisplayState: Equatable {
    /// Nothing cached, and the first refresh is pending or running.
    case loading
    /// Nothing cached, and the refresh failed.
    case unavailable
    /// Nothing cached, after a refresh that worked.
    case empty
    case noMatches(refreshFailed: Bool)
    case songs(refreshFailed: Bool)

    static func resolve(
        hasCached: Bool,
        hasMatches: Bool,
        isAutomaticRefreshPending: Bool,
        isRefreshing: Bool,
        refreshFailed: Bool
    ) -> Self {
        guard hasCached else {
            if isAutomaticRefreshPending || isRefreshing { return .loading }
            return refreshFailed ? .unavailable : .empty
        }
        return hasMatches ? .songs(refreshFailed: refreshFailed) : .noMatches(refreshFailed: refreshFailed)
    }
}

// MARK: - Server Songs View
struct ServerSongsView: View {
    /// The cached songs that match the search.
    let serverSongs: [ServerSong]
    let hasCached: Bool
    let searchText: String
    let onClearSearch: () -> Void
    @ObservedObject var serverSongService: ServerSongService
    let layout: SongsHeaderLayout

    @Environment(\.colorScheme) private var colorScheme

    private static let spacing: CGFloat = 14

    private var sidePadding: CGFloat { layout == .stacked ? 16 : SongsGrid.sidePadding }

    private var state: ServerCatalogDisplayState {
        .resolve(
            hasCached: hasCached,
            hasMatches: !serverSongs.isEmpty,
            isAutomaticRefreshPending: serverSongService.isAutomaticRefreshPending,
            isRefreshing: serverSongService.isRefreshing,
            refreshFailed: serverSongService.catalogRefreshFailed
        )
    }

    private var refreshFailureMessage: String? {
        switch state {
        case .unavailable: "Check your connection and try again."
        case .noMatches(refreshFailed: true), .songs(refreshFailed: true):
            "Showing the songs from your last visit."
        default: nil
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Above the scrolling list, so a failure is seen wherever the list is.
            if let refreshFailureMessage {
                refreshFailedBar(refreshFailureMessage)
            }
            ScrollView {
                content
                    .padding(.horizontal, sidePadding)
                    .padding(.bottom, Self.spacing)
            }
        }
        // Not `.task`: leaving the list must not cancel the refresh.
        .onAppear { Task { await serverSongService.refreshCatalogIfEmpty() } }
    }

    private func refreshFailedBar(_ message: String) -> some View {
        ToyboxAlertBar(
            title: "Couldn’t refresh the catalog.",
            message: message,
            actionLabel: "Try again",
            actionSystemImage: "arrow.clockwise",
            onAction: refresh
        )
        .padding(.horizontal, sidePadding)
        .padding(.bottom, Self.spacing)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("serverSongsRefreshErrorState")
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .loading:
            loadingRows
        case .unavailable:
            EmptyView() // the bar says it all
        case .empty:
            emptyCard
        case .noMatches:
            SongsNoMatchesCard(
                searchText: searchText, message: "Check the spelling.", onClearSearch: onClearSearch
            )
        case .songs:
            songRows
        }
    }

    private var songRows: some View {
        LazyVStack(spacing: Self.spacing) {
            // Keyed by persistentModelID: a catalog refresh replaces every ServerSong, so each row
            // is rebuilt and reloads its chart values instead of keeping a deleted model's.
            ForEach(serverSongs, id: \.persistentModelID) { serverSong in
                ServerSongRow(
                    serverSong: serverSong,
                    layout: layout,
                    downloadState: serverSongService.downloadStates[serverSong.songId]
                ) {
                    Task { await serverSongService.downloadAndImportSong(serverSong) }
                }
            }
        }
    }

    private var loadingRows: some View {
        VStack(alignment: .leading, spacing: Self.spacing) {
            Text("Loading the catalog…")
                .font(ToyboxType.rubik(14, weight: .extraBold))
                .foregroundStyle(ToyboxTheme.resolve(colorScheme).ink)
            ForEach(0..<4, id: \.self) { _ in ServerSkeletonRow() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("serverSongsLoadingState")
    }

    private var emptyCard: some View {
        ToyboxEmptyStateCard(
            title: "Nothing on the server yet",
            message: "There are no songs to download right now.",
            systemImage: "cloud",
            actionLabel: "Refresh",
            actionSystemImage: "arrow.clockwise",
            actionStyle: .outline,
            onAction: refresh
        )
        .frame(maxWidth: 620)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("serverSongsEmptyState")
        .frame(maxWidth: .infinity)
    }

    private func refresh() {
        Task { await serverSongService.refreshCatalog() }
    }
}

/// The shape of a row while the first catalog is on its way. Not animated.
private struct ServerSkeletonRow: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        HStack(spacing: 14) {
            Circle().fill(theme.neutralChip).frame(width: 56, height: 56)
            // The bars shrink so the row fits a narrow screen.
            VStack(alignment: .leading, spacing: 8) {
                Capsule().fill(theme.neutralChip).frame(maxWidth: 180).frame(height: 10)
                Capsule().fill(theme.neutralChip).frame(maxWidth: 110).frame(height: 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Circle().fill(theme.neutralChip).frame(width: 52, height: 52)
        }
        .padding(EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 20))
        .toyboxSlab(
            fill: theme.card,
            outlineColor: theme.outline,
            outlineWidth: ToyboxMetrics.outlineWidth,
            cornerRadius: ToyboxMetrics.smallCardRadius,
            shadowOffset: ToyboxMetrics.noShadow
        )
        .accessibilityHidden(true)
    }
}
