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
                    DownloadedSongRowWithDelete(
                        song: song,
                        previewState: previewState(of: song),
                        isDeleting: serverSongService.isDeleting(song),
                        onOpen: { pickerTarget = PickerTarget(song: song) },
                        onPreviewTap: { onPreviewTap(song) }
                    )
                    .accessibilityIdentifier(Self.rowViewID(for: song))
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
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

// MARK: - Downloaded Song Row
struct DownloadedSongRowWithDelete: View {
    let song: Song
    let previewState: ToyboxPreviewState
    let isDeleting: Bool
    let onOpen: () -> Void
    let onPreviewTap: () -> Void

    private var isPlaying: Bool { previewState == .playing }

    @Environment(\.theme) private var theme

    /// Unique per-song identifier for the row's play/pause button so UI tests
    /// can follow the same control across its label change.
    static func rowPlayButtonID(for song: Song) -> String {
        let stableSongID = PersistentIdentifierPersistenceKey.canonicalKey(
            for: song.persistentModelID,
            logPrefix: "DownloadedSongRowPlay"
        )
        return "downloadedSongPlayButton-\(stableSongID)"
    }

    // Cache relationship data to prevent SwiftData concurrency issues
    @State private var chartCount: Int
    @State private var measureCount: Int
    @State private var availableDifficulties: [Difficulty]

    @MainActor
    init(
        song: Song,
        previewState: ToyboxPreviewState,
        isDeleting: Bool,
        onOpen: @escaping () -> Void,
        onPreviewTap: @escaping () -> Void
    ) {
        self.song = song
        self.previewState = previewState
        self.isDeleting = isDeleting
        self.onOpen = onOpen
        self.onPreviewTap = onPreviewTap

        // Seed empty state; the .loadSongRelationships modifier populates
        // asynchronously to avoid synchronous SwiftData relationship faulting
        // during view construction.
        self._chartCount = State(initialValue: 0)
        self._measureCount = State(initialValue: 1)
        self._availableDifficulties = State(initialValue: [])
    }

    var body: some View {
        mainSongRow
        .loadSongRelationships(for: song) { data in
            chartCount = data.chartCount
            measureCount = data.measureCount
            availableDifficulties = data.availableDifficulties
        }
    }
    
    private var mainSongRow: some View {
        HStack(spacing: 12) {
            playButton
            songInfoSection
            Spacer()
            actionsSection
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(isPlaying ? theme.accent.opacity(0.12) : theme.raised)
        .cornerRadius(12)
    }
    
    private var playButton: some View {
        Button(action: onPreviewTap) {
            Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle.fill")
                .font(.system(size: 40))
                .foregroundColor(isPlaying ? theme.accent : theme.primary)
        }
        .buttonStyle(PlainButtonStyle())
        .disabled(previewState == .disabled)
        .accessibilityIdentifier(Self.rowPlayButtonID(for: song))
    }
    
    private var songInfoSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(song.title)
                .font(.headline)
                .lineLimit(1)
                .foregroundColor(theme.primary)

            Text(song.artist)
                .font(.subheadline)
                .foregroundColor(theme.secondary)
                .lineLimit(1)

            songMetadataLabels
        }
    }
    
    private var songMetadataLabels: some View {
        HStack(spacing: 12) {
            let bpmText = song.bpm.truncatingRemainder(dividingBy: 1) == 0 
                ? String(format: "%.0f", song.bpm) 
                : String(format: "%.2f", song.bpm)
            Label("\(bpmText) BPM", systemImage: "metronome")
            Label(song.duration, systemImage: "clock")
            Label(song.genre, systemImage: "music.quarternote.3")
            Label(song.timeSignature.displayName, systemImage: "music.note")
            Label("\(measureCount) measures", systemImage: "music.note.list")
        }
        .font(.caption)
        .foregroundColor(theme.secondary)
    }

    private var actionsSection: some View {
        VStack(spacing: 4) {
            difficultyBadges
            openPickerButton
        }
    }
    
    private var difficultyBadges: some View {
        HStack(spacing: 2) {
            ForEach(availableDifficulties, id: \.self) { difficulty in
                DifficultyPips(difficulty: difficulty, showLabel: false)
            }
        }
    }
    
    private var openPickerButton: some View {
        Button(action: onOpen) {
            Text("\(chartCount) charts")
                .font(.caption2)
                .foregroundColor(theme.secondary)
        }
        .buttonStyle(PlainButtonStyle())
        .disabled(isDeleting)
        .accessibilityIdentifier("downloadedSongExpandButton")
        .accessibilityLabel("\(chartCount) charts")
    }
}
