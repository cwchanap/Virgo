//
//  SongScoresView.swift
//  Virgo
//
//  Per-song list of charts, each linking to its scores.
//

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
                        ChartScoresView(chart: chart)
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
    /// model reporting `isDeleted == false`, so `isModelAvailable` alone
    /// cannot see it — the store itself is asked, exactly like
    /// `ChartPracticeStateLoader` (pinned in ChartPracticeStateLoaderTests).
    /// A context fetch includes pending changes, so unsaved models stay.
    private static func isStillPresent(_ chart: Chart) -> Bool {
        guard !chart.isDeleted else { return false }
        guard let context = chart.modelContext else { return true }
        let chartID = chart.persistentModelID
        let remaining = (try? context.fetchCount(FetchDescriptor<Chart>(
            predicate: #Predicate<Chart> { $0.persistentModelID == chartID }
        ))) ?? 0
        return remaining > 0
    }

    private static func isStillPresent(_ song: Song) -> Bool {
        guard !song.isDeleted else { return false }
        guard let context = song.modelContext else { return true }
        let songID = song.persistentModelID
        let remaining = (try? context.fetchCount(FetchDescriptor<Song>(
            predicate: #Predicate<Song> { $0.persistentModelID == songID }
        ))) ?? 0
        return remaining > 0
    }
}
