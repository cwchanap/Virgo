//
//  ScoresView.swift
//  Virgo
//
//  The Scores screen: the downloaded songs, and the attempts of the open one.
//  It stays mounted behind the other screens, so it draws copied values only.
//

import SwiftData
import SwiftUI

struct ScoresView: View {
    let songs: [Song]
    @Binding var selection: ScoresSelection
    /// Not observed here: only the ring follows the player.
    let audioPlaybackService: AudioPlaybackService
    let onPlay: (Chart) -> Void
    let onPickBeat: () -> Void

    @State private var content: ScoresContent?
    @State private var timing: CheckedTiming?
    /// The song whose preview badge was tapped last, also while its clip is still loading.
    @State private var previewedSongID: PersistentIdentifier?
    /// A reload came while a delete was being saved, and runs again after it.
    @State private var isReloadWaiting = false
    /// The player is looking at a detail, so a switch of difficulty there does not close it.
    @State private var isDetailOpen = false

    @Environment(\.isDestinationActive) private var isDestinationActive
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        GeometryReader { area in
            let layout = ScoresLayout(size: area.size, hasLargeText: dynamicTypeSize.isAccessibilitySize)
            screen(layout)
                .onAppear { reload(layout) }
                .onChange(of: layout.isSplit) { _, _ in reload(layout) }
                .onChange(of: songs.map(\.persistentModelID)) { _, _ in reload(layout) }
                .onChange(of: isDestinationActive) { _, isActive in
                    if isActive { reload(layout) }
                }
                .onChange(of: selection) { _, selection in
                    if !isOpen(selection) { reload(layout) }
                }
                // The store reports saves of every context, also the background one that deletes songs.
                .onReceive(
                    NotificationCenter.default.publisher(for: ModelContext.didSave).receive(on: DispatchQueue.main)
                ) { _ in
                    if isDestinationActive { reload(layout) }
                }
                .task(id: isReloadWaiting) {
                    // A cancelled wait leaves the flag to the task that replaced it.
                    guard isReloadWaiting, await SongStoreLock.read({}) != nil else { return }
                    isReloadWaiting = false
                }
                .onChange(of: isReloadWaiting) { _, isWaiting in
                    if !isWaiting { reload(layout) }
                }
                .onChange(of: showsDetail && isDestinationActive) { _, isOpen in isDetailOpen = isOpen }
                .onChange(of: previewBadgeIsGone(layout)) { _, isGone in
                    guard isGone else { return }
                    audioPlaybackService.stop()
                    previewedSongID = nil
                }
        }
        .toyboxSurface()
    }

    // MARK: - Layout

    /// At narrow width: the detail instead of the list. A reload that waits for a delete leaves the
    /// previous chart in `content`, so the list stays until the chosen song and chart are there.
    private var showsDetail: Bool {
        guard selection.showsDetail, let detail = content?.detail, detail.song.id == selection.songID else {
            return false
        }
        let chosenChartID = selection.chartID ?? ScoresChart.opening(of: detail.charts)?.id
        return isDetailOpen || detail.chart.id == chosenChartID
    }

    private func screen(_ layout: ScoresLayout) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // At narrow width the open song has its own header.
            if layout.isSplit || !showsDetail {
                ToyboxScreenHeader(title: "Scores", isNarrow: layout.hasCompactHeader)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .padding(EdgeInsets(
                        top: layout.top, leading: layout.side, bottom: layout.headerSpacing, trailing: layout.side
                    ))
            }
            if let content {
                if content.hasAttempts {
                    listAndDetail(content, layout)
                } else {
                    noScores(layout)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func listAndDetail(_ content: ScoresContent, _ layout: ScoresLayout) -> some View {
        // The columns include the margins, so their scroll views do not cut off shadows and the sticker.
        let listInset: CGFloat = 8
        return ToyboxListDetailFrame(
            selection: Binding(
                get: { content.detail?.song.id },
                set: { selection = ScoresSelection(songID: $0, showsDetail: selection.showsDetail) }
            ),
            showsDetail: Binding(get: { showsDetail }, set: { selection.showsDetail = $0 }),
            listWidth: layout.side + layout.listWidth + listInset,
            columnSpacing: layout.columnSpacing - listInset
        ) { select in
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(content.rows) { row in
                        songRow(row, isSelected: layout.isSplit && row.id == content.detail?.song.id, select: select)
                    }
                }
                .padding(EdgeInsets(
                    top: 0, leading: layout.side, bottom: 24, trailing: layout.isSplit ? listInset : layout.side
                ))
            }
        } detail: { _ in
            if let detail = content.detail {
                ScrollView {
                    detailView(detail, layout)
                        .padding(EdgeInsets(
                            top: layout.isSplit ? 0 : layout.top, leading: layout.isSplit ? 0 : layout.side,
                            bottom: 24, trailing: layout.side
                        ))
                }
                // Another song starts at its top.
                .id(detail.song.id)
            }
        } emptyDetail: {
            EmptyView()
        }
    }

    private func songRow(
        _ row: ScoresSongRow,
        isSelected: Bool,
        select: @escaping (PersistentIdentifier) -> Void
    ) -> some View {
        ToyboxSelectableRow(
            title: row.title,
            subtitle: row.artist,
            accessibilityLabel: row.accessibilityLabel,
            isSelected: isSelected,
            onActivate: { select(row.id) },
            leading: { ToyboxDrumRing(bpmText: row.bpmText, tint: row.tint, size: .row) },
            trailing: {
                Text(row.scoreText)
                    .font(ToyboxType.rubik(15, weight: .extraBold).monospacedDigit())
                    .lineLimit(1)
            }
        )
        .accessibilityIdentifier("scores-song-row-\(row.title)")
    }

    private func detailView(_ detail: ScoresDetail, _ layout: ScoresLayout) -> some View {
        let key = TimingKey(chartID: detail.chart.id, fingerprint: detail.chart.timingFingerprint)
        return ScoresDetailView(
            detail: detail,
            practiceState: timing?.key == key ? timing?.state ?? .loading : detail.chart.initialPracticeState,
            layout: layout,
            audioPlaybackService: audioPlaybackService,
            // With the song, because another one can already be chosen while a reload waits.
            onSelectChart: {
                selection = ScoresSelection(songID: detail.song.id, chartID: $0, showsDetail: selection.showsDetail)
            },
            onPlay: {
                let found = SongStoreLock.tryRead { chart(detail.chart.id, of: detail.song.id) }
                guard let found, let chart = found else { return }
                // Back from gameplay this chart is open, also if the window got narrow meanwhile.
                selection.showsDetail = true
                onPlay(chart)
            },
            onPreview: {
                // Pausing reads no song, so it also works while a delete is being saved.
                if audioPlaybackService.isPlaying, audioPlaybackService.currentlyPlaying == detail.song.id {
                    audioPlaybackService.pause()
                    return
                }
                _ = SongStoreLock.tryRead {
                    guard let song = song(detail.song.id) else { return }
                    previewedSongID = detail.song.id
                    audioPlaybackService.togglePlayback(for: song)
                }
            },
            onBack: { selection.showsDetail = false }
        )
        .task(id: key) { await checkTiming(key, of: detail) }
    }

    private func noScores(_ layout: ScoresLayout) -> some View {
        GeometryReader { area in
            ScrollView {
                ToyboxEmptyStateCard(
                    title: "No scores yet",
                    message: "Finish a song and your attempts show up here.",
                    systemImage: "trophy.fill",
                    actionLabel: "Pick a beat",
                    actionSystemImage: "music.note.list",
                    actionAccessibilityIdentifier: "scoresPickBeatButton",
                    onAction: onPickBeat
                )
                .frame(maxWidth: 620)
                .padding(EdgeInsets(
                    top: 0, leading: layout.side, bottom: layout.isSplit ? 60 : 24, trailing: layout.side
                ))
                .frame(maxWidth: .infinity, minHeight: layout.isSplit ? area.size.height : 0)
            }
        }
    }

    // MARK: - Content

    private func isOpen(_ selection: ScoresSelection) -> Bool {
        content?.detail?.song.id == selection.songID && content?.detail?.chart.id == selection.chartID
    }

    /// Copies the models again, and moves the selection on when its song or chart is gone.
    private func reload(_ layout: ScoresLayout) {
        let copied = SongStoreLock.tryRead {
            ScoresContent(songs: songs, selection: self.selection, selectsDefault: layout.isSplit)
        }
        guard let content = copied else {
            isReloadWaiting = true
            return
        }
        if self.content != content { self.content = content }

        var selection = ScoresSelection()
        if let detail = content.detail {
            selection = ScoresSelection(
                songID: detail.song.id,
                chartID: detail.chart.id,
                showsDetail: self.selection.showsDetail && self.selection.songID == detail.song.id
            )
        }
        if self.selection != selection { self.selection = selection }
    }

    // MARK: - Models

    // Another window or the song sheet can delete a model that is still on screen here. Call
    // these, and read what they return, while holding `SongStoreLock`.

    private func song(_ id: PersistentIdentifier) -> Song? {
        songs.first {
            SongRelationshipLoader.isModelAvailable($0) && $0.persistentModelID == id
                && SongRelationshipLoader.hasStoreRow($0)
        }
    }

    private func chart(_ id: PersistentIdentifier, of songID: PersistentIdentifier) -> Chart? {
        song(songID).flatMap { song in
            SongSheetContent.availableCharts(of: song).first {
                $0.persistentModelID == id && SongRelationshipLoader.hasStoreRow($0)
            }
        }
    }

    // MARK: - Timing

    private struct TimingKey: Hashable {
        let chartID: PersistentIdentifier
        let fingerprint: ChartTimingFingerprint
    }

    private struct CheckedTiming {
        let key: TimingKey
        let state: ChartPracticeState
    }

    private func checkTiming(_ key: TimingKey, of detail: ScoresDetail) async {
        guard timing?.key != key else { return }
        let found = await SongStoreLock.read { chart(key.chartID, of: detail.song.id) }
        guard let found, let chart = found else { return }
        let loader = ChartPracticeStateLoader(initialState: detail.chart.initialPracticeState)
        await loader.load(chart: chart)
        // A check that gave up has no result to keep.
        guard !Task.isCancelled, loader.state.isResolved else { return }
        timing = CheckedTiming(key: key, state: loader.state)
    }

    // MARK: - Preview

    /// A clip never plays without its badge, which belongs to the song in the visible detail.
    private func previewBadgeIsGone(_ layout: ScoresLayout) -> Bool {
        guard let previewedSongID else { return false }
        let visibleSongID = layout.isSplit || showsDetail ? content?.detail?.song.id : nil
        return !isDestinationActive || previewedSongID != visibleSongID
    }
}

#if DEBUG
#Preview("Scores - Light") {
    ScoresPreview().preferredColorScheme(.light)
}

#Preview("Scores - Dark") {
    ScoresPreview().preferredColorScheme(.dark)
}

private struct ScoresPreview: View {
    @State private var selection = ScoresSelection()
    @StateObject private var audioPlaybackService = AudioPlaybackService()
    private let container: ModelContainer?
    private let songs: [Song]

    init() {
        let container = try? ModelContainer(
            for: Song.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        self.container = container
        songs = container.map { container in
            let songs = Song.sampleData.map {
                Song.insertFixtureCopy(
                    from: $0, into: container.mainContext, genre: "DTX Import", isServerImported: true
                )
            }
            try? container.mainContext.save()
            songs.first { $0.title == "Thunder Beat" }
                .map { ContentView.seedThunderBeatScoreAttempts(in: container.mainContext, for: $0) }
            return songs
        } ?? []
    }

    var body: some View {
        ScoresView(
            songs: songs,
            selection: $selection,
            audioPlaybackService: audioPlaybackService,
            onPlay: { _ in },
            onPickBeat: {}
        )
    }
}
#endif
