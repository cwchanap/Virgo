//
//  ContentView.swift
//  Virgo
//
//  Created by Chan Wai Chan on 29/6/2025.
//

import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var metronome: MetronomeEngine
    @Query private var allSongs: [Song]
    /// The Server list's order. `songId` breaks ties: a refresh reinserts every row, so equal
    /// titles would otherwise change places.
    static let serverSongSort = [
        SortDescriptor(\ServerSong.title, comparator: .localizedStandard),
        SortDescriptor(\ServerSong.songId)
    ]
    private static let settingsStore = LaunchArguments.settingsStore(for: ProcessInfo.processInfo.arguments)
    @Query(sort: ContentView.serverSongSort) private var serverSongs: [ServerSong]
    @StateObject private var serverSongService = ServerSongService()
    @StateObject private var audioPlaybackService = AudioPlaybackService()
    @State private var searchText = ""
    @State private var gameplayNavigation = GameplayNavigationState()
    /// Kept here because gameplay replaces the shell: leaving it returns to where it was started.
    @State private var selectedDestination = AppDestination.songs
    @State private var scoresSelection = ScoresSelection()
    @State private var isPreparingStartupData =
        ContentStartupPolicy.shouldPrepareBeforeFirstRender(arguments: ProcessInfo.processInfo.arguments)
    @State private var startupSongsOverride: [Song]?

    var body: some View {
        currentContent
            .onChange(of: gameplayNavigation.isShowingGameplay) { _, isNavigating in
                guard isNavigating else { return }
                audioPlaybackService.stop()
            }
            .onChange(of: allSongs.map(\.persistentModelID)) { _, _ in
                releaseStartupSongsOverrideIfCovered()
            }
            .onAppear {
                let args = ProcessInfo.processInfo.arguments
                let missingFixtures: Set<String>
                if args.contains(LaunchArguments.uiTesting) {
                    let fixtureTitles = Set(Song.sampleData.map { $0.title })
                    let existingTitles = Set(fetchLiveSongs().map { $0.title })
                    missingFixtures = fixtureTitles.subtracting(existingTitles)
                } else {
                    missingFixtures = []
                }

                var startupSongs: [Song]?
                var shouldRefreshStartupSongs = false
                switch ContentStartupPolicy.startupAction(arguments: args, missingFixtureTitles: missingFixtures) {
                case .clearAndSeed:
                    clearPersistedTestState()
                    seedUITestData()
                    shouldRefreshStartupSongs = true
                case .clearOnly:
                    clearPersistedTestState()
                    startupSongs = []
                    startupSongsOverride = []
                case .seedIfNeeded:
                    seedUITestData(missingFixtures: missingFixtures)
                    shouldRefreshStartupSongs = true
                case .noAction:
                    break
                }
                if ContentStartupPolicy.shouldImportBundledLocalDTXFixtures(arguments: args) {
                    seedLocalDTXFixtures()
                    shouldRefreshStartupSongs = true
                }
                if shouldRefreshStartupSongs {
                    startupSongs = fetchLiveSongs()
                    startupSongsOverride = startupSongs
                }
                serverSongService.setModelContext(modelContext)
                isPreparingStartupData = false
                // The startup load runs in the lifecycle-bound `.task`
                // below, NOT an unstructured Task here: an unstructured
                // task outlives the view, and if the view's container is
                // torn down first (hosted tests release theirs at scope
                // exit) its fetch traps on the reset context — CI host
                // crashes (xcresult stacks via loadServerSongs).
                // The startup-snapshot clear runs in the lifecycle-bound
                // `.task` below (see its comment): as an unstructured Task
                // it read `allSongs` after teardown and trapped on the
                // reset context (CI .ips stacks via allSongs.getter).
            }
            .task {
                // Lifecycle-bound startup work (see onAppear note):
                // SwiftUI cancels this when the view disappears, and
                // loadServerSongs checks cancellation before fetching, so
                // a torn-down container can never be fetched from.
                await serverSongService.loadServerSongs()

                // Clear the startup snapshot on the next run loop tick ONLY
                // once the live @Query contains those rows. A first fetch
                // can instead hold rows clearPersistedTestState just deleted:
                // its count is nonzero, but every row is unavailable and the
                // count need not change again when the same fixtures reseed.
                // If the query has not caught up here, the onChange above
                // clears the snapshot when its live IDs cover the snapshot.
                await Task.yield()
                guard !Task.isCancelled else { return }
                releaseStartupSongsOverrideIfCovered()
            }
    }

    @ViewBuilder
    private var currentContent: some View {
        if isPreparingStartupData {
            startupPreparationView
        } else if let chart = gameplayNavigation.selectedChart {
            GameplayView(
                chart: chart,
                metronome: metronome,
                onDismiss: dismissGameplay
            )
        } else {
            tabShell
        }
    }

    private var displayedSongs: [Song] {
        let source = startupSongsOverride ?? allSongs
        return source.filter { SongRelationshipLoader.isModelAvailable($0) }
    }

    private func releaseStartupSongsOverrideIfCovered() {
        guard let startupSongsOverride,
              ContentStartupPolicy.shouldReleaseStartupSongsOverride(
                  liveSongs: allSongs,
                  startupSongs: startupSongsOverride
              ) else { return }
        self.startupSongsOverride = nil
    }

    private var startupPreparationView: some View {
        ProgressView()
            .controlSize(.large)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .toyboxSurface()
            .accessibilityIdentifier("startupPreparationView")
    }

    // The retained Toybox shell (HPA-1014): ToyboxAppShell owns
    // the monotonic visited set and the floating dock; this switch only
    // supplies each destination's real content with its spec stack
    // ownership. Songs bindings and chart callbacks are
    // unchanged from the old TabView wiring.
    private var tabShell: some View {
        ToyboxAppShell(selection: $selectedDestination) { destination in
            switch destination {
            case .songs:
                NavigationStack {
                    SongsTabView(
                        allSongs: displayedSongs,
                        serverSongs: serverSongs,
                        serverSongService: serverSongService,
                        searchText: $searchText,
                        audioPlaybackService: audioPlaybackService,
                        onChartSelect: openGameplay,
                        onShowScores: showScores
                    )
                }
            case .metronome:
                MetronomeView()
            case .scores:
                ScoresView(
                    songs: displayedSongs,
                    selection: $scoresSelection,
                    audioPlaybackService: audioPlaybackService,
                    onPlay: openGameplay,
                    onPickBeat: { selectedDestination = .songs }
                )
            case .settings:
                SettingsView(userDefaults: Self.settingsStore)
            }
        }
    }

    private func dismissGameplay() {
        gameplayNavigation.dismissGameplay()
    }

    private func openGameplay(with chart: Chart) {
        gameplayNavigation.openGameplay(with: chart)
    }

    private func showScores(_ selection: ScoresSelection) {
        scoresSelection = selection
        selectedDestination = .scores
    }

    private func fetchLiveSongs() -> [Song] {
        do {
            return try modelContext.fetch(FetchDescriptor<Song>())
                .filter { SongRelationshipLoader.isModelAvailable($0) }
        } catch {
            Logger.databaseError(error)
            return []
        }
    }

    private func clearPersistedTestState() {
        // Fetch live objects instead of relying on a potentially stale @Query snapshot.
        let songsToDelete: [Song]
        do {
            songsToDelete = try modelContext.fetch(FetchDescriptor<Song>())
        } catch {
            Logger.databaseError(error)
            songsToDelete = allSongs
        }

        // Delete all existing songs and their cascaded charts/notes for a clean test slate.
        for song in songsToDelete {
            modelContext.delete(song)
        }
        // The cached catalog goes too, so every UI test starts with an empty Server list.
        for serverSong in (try? modelContext.fetch(FetchDescriptor<ServerSong>())) ?? [] {
            modelContext.delete(serverSong)
        }
        // Also drop the bundled-fixture deletion tombstone so a `-ResetState` run
        // re-seeds the bundled demo into the clean slate. Without this, a prior
        // recorded delete would suppress the re-seed even after wiping all songs.
        BundledFixtureDeletionStore.standard.clear()
        do {
            try modelContext.save()
            Logger.database("Cleared persisted test state for UI test isolation")
        } catch {
            Logger.databaseError(error)
            assertionFailure("Failed to clear persisted test state: \(error.localizedDescription)")
        }
    }

    /// The two Thunder Beat score attempts the UI tests rely on (VIRGO-39):
    /// a full-speed Easy run whose score sets the best ("204,310" on the
    /// sheet's chip), and a 75% Medium run that only records history, so the
    /// Medium chip shows a dash. Through `ScorePersistenceService.recordAttempt`
    /// because a bare `ScoreRecord` never sets the best score.
    @MainActor
    static func seedThunderBeatScoreAttempts(in context: ModelContext, for song: Song) {
        let service = ScorePersistenceService(modelContext: context)
        // A memorable full-speed best for Easy (grouped "204,310" on the chip).
        if let easyChart = song.charts.first(where: { $0.difficulty == .easy }) {
            service.recordAttempt(
                LiveScoreSnapshot(score: 204_310, maxCombo: 48, hitAccuracy: 96.4),
                for: easyChart,
                atFullSpeed: true,
                speedMultiplier: 1.0
            )
        }
        // A 75% Medium run: history only, so Medium's chip shows a dash.
        if let mediumChart = song.charts.first(where: { $0.difficulty == .medium }) {
            service.recordAttempt(
                LiveScoreSnapshot(score: 96_420, maxCombo: 31, hitAccuracy: 88.2),
                for: mediumChart,
                atFullSpeed: false,
                speedMultiplier: 0.75
            )
        }
    }

    private func seedUITestData(missingFixtures: Set<String>? = nil) {
        let fixturesToSeed = missingFixtures ?? Set(Song.sampleData.map { $0.title })
        let sampleSongs = Song.sampleData.filter { fixturesToSeed.contains($0.title) }

        for templateSong in sampleSongs {
            _ = Song.insertFixtureCopy(
                from: templateSong,
                into: modelContext,
                genre: "DTX Import",
                isServerImported: true
            )
        }

        do {
            try modelContext.save()
            let titles = fixturesToSeed.sorted().joined(separator: ", ")
            Logger.database("Seeded \(sampleSongs.count) UI test songs: \(titles)")
        } catch {
            Logger.databaseError(error)
            assertionFailure("Failed to seed UI test data: \(error.localizedDescription)")
        }

        // The scores chips and the Scores screen render from persisted attempts, so
        // record them right after Thunder Beat's songs are (re-)seeded.
        if fixturesToSeed.contains("Thunder Beat"),
           let thunderBeat = fetchLiveSongs().first(where: { $0.title == "Thunder Beat" }) {
            Self.seedThunderBeatScoreAttempts(in: modelContext, for: thunderBeat)
        }
    }

    private func seedLocalDTXFixtures() {
        do {
            let song = try LocalDTXFixtureImporter.importBundledSoukyuuIfAvailable(into: modelContext)
            if let song {
                Logger.database("Seeded local DTX fixture: \(song.title)")
            }
        } catch {
            Logger.databaseError(error)
            assertionFailure("Failed to seed local DTX fixture: \(error.localizedDescription)")
        }
    }
}

#Preview {
    let metronome = MetronomeEngine()
    ContentView()
        .modelContainer(for: Song.self, inMemory: true)
        .environmentObject(metronome)
        .environmentObject(MetronomeControls(metronome: metronome))
        .environmentObject(PracticeSettingsService())
}
