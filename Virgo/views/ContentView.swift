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
    @Query private var serverSongs: [ServerSong]
    @StateObject private var serverSongService = ServerSongService()
    @StateObject private var playbackService = PlaybackService()
    @StateObject private var audioPlaybackService = AudioPlaybackService()
    @State private var searchText = ""
    @State private var expandedSongId: PersistentIdentifier?
    @State private var gameplayNavigation = GameplayNavigationState()
    @State private var isPreparingStartupData =
        ContentStartupPolicy.shouldPrepareBeforeFirstRender(arguments: ProcessInfo.processInfo.arguments)
    @State private var startupSongsOverride: [Song]?

    var body: some View {
        currentContent
            .onChange(of: gameplayNavigation.isShowingGameplay) { _, isNavigating in
                guard isNavigating else { return }
                audioPlaybackService.stop()
                playbackService.stopAll()
            }
            .onChange(of: allSongs.count) { _, newCount in
                // The live @Query has caught up with startup seeding:
                // drop the startup snapshot so displayedSongs follows
                // live mutations (e.g. song deletion) from now on.
                if newCount > 0 {
                    startupSongsOverride = nil
                }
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
                // once the live @Query already reflects the seeded songs,
                // so displayedSongs falls back to live mutations (e.g. song
                // deletion). Clearing it unconditionally left the list
                // empty until an unrelated save happened to refresh @Query
                // (observed on CI 2026-12-15: seeded rows missing 30s+,
                // because @Query's initial fetch raced the seeding saves
                // and no later save re-triggered it). If @Query is still
                // empty here, the onChange above clears the snapshot when
                // it catches up; an empty snapshot (clearOnly) clears now.
                await Task.yield()
                guard !Task.isCancelled else { return }
                if !allSongs.isEmpty || startupSongsOverride?.isEmpty == true {
                    startupSongsOverride = nil
                }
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

    private var startupPreparationView: some View {
        ProgressView()
            .controlSize(.large)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .toyboxSurface()
            .accessibilityIdentifier("startupPreparationView")
    }

    // The retained Toybox shell (HPA-1014): ToyboxAppShell owns selection,
    // the monotonic visited set and the floating dock; this switch only
    // supplies each destination's real content with its spec stack
    // ownership. Songs bindings, preview policy, save and chart callbacks
    // are unchanged from the old TabView wiring.
    private var tabShell: some View {
        ToyboxAppShell { destination in
            switch destination {
            case .songs:
                NavigationStack {
                    SongsTabView(
                        allSongs: displayedSongs,
                        serverSongs: serverSongs,
                        serverSongService: serverSongService,
                        searchText: $searchText,
                        currentlyPlaying: $playbackService.currentlyPlaying,
                        expandedSongId: $expandedSongId,
                        audioPlaybackService: audioPlaybackService,
                        onChartSelect: openGameplay,
                        onPlayTap: { song in
                            if ContentStartupPolicy.shouldUsePreviewPlayer(for: song) {
                                audioPlaybackService.togglePlayback(for: song)
                            } else {
                                playbackService.togglePlayback(for: song)
                            }
                        },
                        onSaveTap: toggleSave
                    )
                }
            case .metronome:
                // Built only on first visit and kept mounted by the shell:
                // MetronomeSettingsView owns temporary BPM/time-signature
                // state and configures the shared engine on appear, so it
                // must not be remounted (or eagerly created) per switch.
                MetronomeView()
            case .scores:
                // LibraryView already owns its NavigationStack.
                LibraryView(songs: displayedSongs, serverSongService: serverSongService)
            case .settings:
                NavigationStack {
                    SettingsView()
                }
            }
        }
    }

    private func toggleSave(for song: Song) {
        song.isSaved.toggle()
        Logger.database("Song \(song.title) \(song.isSaved ? "saved" : "unsaved")")
    }

    private func dismissGameplay() {
        gameplayNavigation.dismissGameplay()
    }

    private func openGameplay(with chart: Chart) {
        gameplayNavigation.openGameplay(with: chart)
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

    private func seedUITestData(missingFixtures: Set<String>? = nil) {
        let fixturesToSeed = missingFixtures ?? Set(Song.sampleData.map { $0.title })
        let sampleSongs = Song.sampleData.filter { fixturesToSeed.contains($0.title) }

        for templateSong in sampleSongs {
            let song = Song.fixtureCopy(from: templateSong, genre: "DTX Import", isServerImported: true)
            modelContext.insert(song)
            for chart in song.charts {
                modelContext.insert(chart)
                for note in chart.notes {
                    modelContext.insert(note)
                }
            }
        }

        do {
            try modelContext.save()
            let titles = fixturesToSeed.sorted().joined(separator: ", ")
            Logger.database("Seeded \(sampleSongs.count) UI test songs: \(titles)")
        } catch {
            Logger.databaseError(error)
            assertionFailure("Failed to seed UI test data: \(error.localizedDescription)")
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
    ContentView()
        .modelContainer(for: Song.self, inMemory: true)
        .environmentObject(MetronomeEngine())
        .environmentObject(PracticeSettingsService())
}
