//
//  SongScoresView.swift
//  Virgo
//
//  Per-song list of charts, each linking to its scores.
//

import Combine
import SwiftUI
import SwiftData

struct SongScoresView: View {
    /// Display values copied while the chart is known present. The model stays
    /// only for opening its scores; rows never read it while drawing, so a
    /// background-deleted chart cannot crash a stale row.
    private struct ScoreChartRow {
        let id: PersistentIdentifier
        let difficulty: Difficulty
        let bestScore: Int
        let chart: Chart

        init(chart: Chart) {
            self.id = chart.persistentModelID
            self.difficulty = chart.difficulty
            self.bestScore = chart.bestScore
            self.chart = chart
        }
    }

    let song: Song
    /// Copied at init: the song can be deleted while this list stays mounted
    /// behind Songs, and reading a deleted model while drawing crashes.
    private let title: String
    /// Copied at init for save-notification matching. A notification's context
    /// belongs to the queue that saved it, so reading that context here is unsafe;
    /// its userInfo identifiers are value copies and are precise across containers.
    private let songID: PersistentIdentifier?

    @State private var rows: [ScoreChartRow] = []
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    @MainActor
    init(song: Song, initialCharts: [Chart] = []) {
        self.song = song
        let songIsPresent = Self.isStillPresent(song)
        self.songID = songIsPresent ? song.persistentModelID : nil
        self.title = songIsPresent ? song.title : ""
        self._rows = State(initialValue: songIsPresent ? Self.sortedRows(initialCharts) : [])
    }

    var body: some View {
        ZStack {
            if rows.isEmpty {
                Text("No charts available")
                    .foregroundColor(theme.secondary)
            } else {
                List(rows, id: \.id) { row in
                    NavigationLink {
                        if Self.isStillPresent(row.chart) {
                            ChartScoresView(chart: row.chart)
                        } else {
                            // A stale row can be tapped before the save
                            // watcher below empties the rows; ChartScoresView
                            // reads the chart's relationships in init, so the
                            // deleted chart must not reach it.
                            Text("No charts available")
                                .foregroundColor(theme.secondary)
                        }
                    } label: {
                        HStack {
                            DifficultyPips(difficulty: row.difficulty)
                            Spacer()
                            Text("Best \(row.bestScore)")
                                .font(.plexMono(14))
                                .foregroundColor(theme.accent)
                        }
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.visible)
                    .listRowSeparatorTint(theme.rule)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .appSurface()
        .navigationTitle(title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(colorScheme == .dark ? .dark : .light, for: .navigationBar)
        #endif
        .task {
            guard rows.isEmpty else { return }
            loadCharts()
        }
        // Nothing re-evaluates a view that stays mounted behind Songs, so the
        // store's own saves are the trigger: a save naming this song or one of its
        // rows re-checks them and empties them once their store rows are gone (the
        // production delete path saves a background context). Delivered on the main thread.
        .onReceive(
            NotificationCenter.default
                .publisher(for: ModelContext.didSave)
                .receive(on: DispatchQueue.main)
        ) { notification in
            let rowIDs = Set(rows.map(\.id))
            guard Self.isRelevantSave(notification, songID: songID, rowIDs: rowIDs) else { return }
            guard Self.isStillPresent(song) else {
                rows = []
                return
            }
            loadCharts()
        }
    }

    static func isRelevantSave(
        _ notification: Notification,
        songID: PersistentIdentifier?,
        rowIDs: Set<PersistentIdentifier>
    ) -> Bool {
        guard let userInfo = notification.userInfo else { return false }
        if let invalidated = userInfo[ModelContext.NotificationKey.invalidatedAllIdentifiers.rawValue] {
            if invalidated as? Bool == true {
                return true
            }
            if let collection = invalidated as? any Collection, !collection.isEmpty {
                return true
            }
        }
        let keys: [ModelContext.NotificationKey] = [.insertedIdentifiers, .updatedIdentifiers, .deletedIdentifiers]
        return keys.contains { key in
            let value = userInfo[key.rawValue]
            let identifiers = (value as? [PersistentIdentifier])
                ?? (value as? Set<PersistentIdentifier>).map { Array($0) }
                ?? []
            return identifiers.contains { identifier in
                rowIDs.contains(identifier) || (songID.map { $0 == identifier } ?? false)
            }
        }
    }

    private func loadCharts() {
        guard Self.isStillPresent(song) else { return }
        let data = SongRelationshipLoader.relationshipData(for: song)
        rows = Self.sortedRows(data.charts)
    }

    private static func sortedRows(_ charts: [Chart]) -> [ScoreChartRow] {
        charts
            .filter { isStillPresent($0) }
            .map(ScoreChartRow.init)
            .sorted { $0.difficulty.sortOrder < $1.difficulty.sortOrder }
    }

    /// A background delete (the production delete path) leaves a retained
    /// model reporting `isDeleted == false`, and a model whose context was
    /// torn down reports `modelContext == nil`; the shared availability guard
    /// plus the shared store probe see both — exactly what
    /// `ChartPracticeStateLoader` uses (pinned in ChartPracticeStateLoaderTests).
    private static func isStillPresent(_ chart: Chart) -> Bool {
        SongRelationshipLoader.isModelAvailable(chart) && SongRelationshipLoader.hasStoreRow(chart)
    }

    private static func isStillPresent(_ song: Song) -> Bool {
        SongRelationshipLoader.isModelAvailable(song) && SongRelationshipLoader.hasStoreRow(song)
    }
}
