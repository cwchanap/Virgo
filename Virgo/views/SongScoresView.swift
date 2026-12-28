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
    let song: Song
    /// Copied at init: the song can be deleted while this list stays mounted
    /// behind Songs, and reading a deleted model while drawing crashes.
    private let title: String

    @State private var charts: [Chart] = []
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    @MainActor
    init(song: Song, initialCharts: [Chart] = []) {
        self.song = song
        self.title = song.title
        self._charts = State(initialValue: Self.sortedCharts(initialCharts))
    }

    var body: some View {
        ZStack {
            let displayCharts = charts.filter { Self.isStillPresent($0) }

            if displayCharts.isEmpty {
                Text("No charts available")
                    .foregroundColor(theme.secondary)
            } else {
                List(displayCharts, id: \.persistentModelID) { chart in
                    NavigationLink {
                        if Self.isStillPresent(chart) {
                            ChartScoresView(chart: chart)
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
                            DifficultyPips(difficulty: chart.difficulty)
                            Spacer()
                            Text("Best \(chart.bestScore)")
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
            guard charts.isEmpty else { return }
            loadCharts()
        }
        // Nothing re-evaluates a view that stays mounted behind Songs, so the
        // store's own saves are the trigger: each save re-checks the song and
        // empties the rows once its store row is gone (the production delete
        // path saves a background context). Delivered on the main thread.
        .onReceive(
            NotificationCenter.default
                .publisher(for: ModelContext.didSave)
                .receive(on: DispatchQueue.main)
        ) { _ in
            guard !charts.isEmpty, !Self.isStillPresent(song) else { return }
            charts = []
        }
    }

    private func loadCharts() {
        guard Self.isStillPresent(song) else { return }
        let data = SongRelationshipLoader.relationshipData(for: song)
        charts = Self.sortedCharts(data.charts)
    }

    private static func sortedCharts(_ charts: [Chart]) -> [Chart] {
        charts.sorted { $0.difficulty.sortOrder < $1.difficulty.sortOrder }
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
