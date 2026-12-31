//
//  SongScoresViewAfterDeleteTests.swift
//  VirgoTests
//
//  B.8 (VIRGO-39): a song's score list can stay mounted behind Songs while
//  the song is deleted in the sheet. The mounted screen keeps its copied
//  title and shows its existing "No charts available" instead of reading
//  deleted models.
//
//  The production path is observed on the SAME mounted window with NO nudge:
//  the view watches the store's saves itself (ModelContext.didSave on the
//  main thread), so after the background delete each poll pass pumps the
//  run loop, lets the delivered save empty the rows, and re-walks the
//  window's accessibility frames. The screen mounts in a titled window
//  because the macOS navigation title draws in the title bar: its copied
//  title is the window's accessibility label, the chart row is the List
//  row's label, and the empty state is plain SwiftUI text (empty label,
//  text in the value).
//

import SwiftUI
import SwiftData
import Testing
@testable import Virgo

#if os(macOS)
import AppKit

@Suite("SongScoresView survives its song's deletion", .serialized)
@MainActor
struct SongScoresViewAfterDeleteTests {
    @Test("deleting the song outside Scores leaves the mounted screen its copied title and No charts available")
    func deletingTheSongLeavesTheMountedScreenClean() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            // The app draws from the container's main context; the delete
            // below goes through a background context, exactly as in the app.
            let context = TestContainer.shared.container.mainContext
            let easy = SwiftUICoverageFixtures.makeChart(difficulty: .easy, level: 30)
            easy.bestScore = 310
            let song = SwiftUICoverageFixtures.makeSong(title: "Scores Deletion Song", charts: [easy])
            context.insert(song)
            context.insert(easy)
            try context.save()

            let charts = SongRelationshipLoader.relationshipData(for: song).charts
            #expect(charts.count == 1)

            // The score list is mounted BEFORE the delete, with its copied
            // title and its chart row visible in a real window. A TITLED
            // window: the navigation title draws in the title bar, so the
            // copied title is observable through the window's own
            // accessibility label (the shared mount's styleMask parameter).
            let (window, hostingView) = SongSheetHostedSupport.mount(
                NavigationStack { SongScoresView(song: song, initialCharts: charts) },
                viewport: CGSize(width: 700, height: 500),
                styleMask: [.titled, .resizable]
            )
            defer { window.orderOut(nil) }
            let mounted = await SongSheetHostedSupport.waitForAsync(window: window, hostingView: hostingView) {
                $0.contains { $0.label == "Scores Deletion Song" }
                    && $0.contains { $0.label.contains("Best 310") }
            }
            #expect(mounted.contains { $0.label == "Scores Deletion Song" })
            #expect(mounted.contains { $0.label.contains("Best 310") })

            // Production delete path: the manager's detached background
            // context deletes the song (charts cascade) and saves.
            let deleted = await ServerSongStatusManager()
                .deleteLocalSong(song, container: TestContainer.shared.container)
            #expect(deleted)
            #expect(
                (try? ModelContext(TestContainer.shared.container).fetchCount(FetchDescriptor<Song>())) == 0,
                "the production delete must empty the store"
            )

            // NO nudge: the view itself observes the store's saves, so the
            // bounded condition poll only pumps the run loop while the
            // delivered didSave empties the rows on the main thread.
            let frames = await SongSheetHostedSupport.waitUntilSheetFrames(
                { $0.contains { $0.value == "No charts available" } },
                window: window, hostingView: hostingView
            )

            #expect(frames.contains { $0.value == "No charts available" },
                    "labels/values seen: \(frames.map { ($0.label, $0.value) })")
            #expect(
                !frames.contains { $0.label.contains("Best 310") },
                "the deleted song's chart row must be gone: \(frames.map(\.label))"
            )
            #expect(
                frames.contains { $0.label == "Scores Deletion Song" },
                "the navigation title must still draw the copied title: \(frames.map(\.label))"
            )
        }
    }

    @Test("a chart deleted in the view's own context is dropped by the row filter on redraw")
    func sameContextDeletedChartLeavesRowGoneOnRedraw() async throws {
        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.container.mainContext
            let easy = SwiftUICoverageFixtures.makeChart(difficulty: .easy, level: 30)
            easy.bestScore = 310
            let song = SwiftUICoverageFixtures.makeSong(title: "Own Context Deletion Song", charts: [easy])
            context.insert(song)
            context.insert(easy)
            try context.save()

            let charts = SongRelationshipLoader.relationshipData(for: song).charts
            #expect(charts.count == 1)
            context.delete(easy)
            try context.save()

            // The loader the view uses drops a chart deleted in its own
            // context.
            let remainingCharts = SongRelationshipLoader.relationshipData(for: song).charts
            #expect(remainingCharts.isEmpty)

            // The redrawn view keeps the ORIGINAL chart array through the
            // deletion; its row filter must be what drops the deleted chart.
            let redrawn = SongScoresView(song: song, initialCharts: charts)
            let redrawnMount = SwiftUITestUtilities.assertViewWithEnvironment(
                NavigationStack { redrawn },
                size: CGSize(width: 700, height: 500)
            )
            let texts = SwiftUITestUtilities.renderedTexts(from: redrawnMount.root)
            #expect(texts.contains("No charts available"), "got \(texts)")
            #expect(!texts.contains("Best 310"), "the deleted chart's row must be gone: \(texts)")
        }
    }

    @Test("a stale row whose chart is gone cannot reach ChartScoresView")
    func staleRowCannotReachChartScoresView() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let context = TestContainer.shared.container.mainContext
            let easy = SwiftUICoverageFixtures.makeChart(difficulty: .easy, level: 30)
            easy.bestScore = 310
            let song = SwiftUICoverageFixtures.makeSong(title: "Stale Row Song", charts: [easy])
            context.insert(song)
            context.insert(easy)
            try context.save()

            let charts = SongRelationshipLoader.relationshipData(for: song).charts
            #expect(charts.count == 1)
            // Capture the row models in the view's initial state BEFORE the
            // background delete. Mounting after that save reproduces the race
            // with no didSave left to clean the rows up first.
            let staleView = SongScoresView(song: song, initialCharts: charts)
            let deleted = await ServerSongStatusManager()
                .deleteLocalSong(song, container: TestContainer.shared.container)
            #expect(deleted)

            let viewport = CGSize(width: 700, height: 500)
            let (window, hostingView) = SongSheetHostedSupport.mount(
                NavigationStack { staleView }, viewport: viewport, styleMask: [.titled, .resizable]
            )
            defer { window.orderOut(nil) }
            let stale = await SongSheetHostedSupport.waitForAsync(window: window, hostingView: hostingView) {
                $0.contains { $0.label.contains("Best 310") }
            }
            let row = try #require(
                stale.first { $0.label.contains("Best 310") },
                "the stale row did not draw"
            )
            // Activate the row the way VoiceOver does (AX press): the
            // destination guard is under test, not hit geometry, and the
            // hosted List refuses synthesized mouse clicks.
            let pressed = pressLabeledElement(roots: [hostingView, window], targetLabel: row.label)
            #expect(pressed.accepted, "the stale row refused its activation press")

            // The destination guard keeps the deleted chart out of
            // ChartScoresView (whose init reads relationships) and shows the
            // empty state instead.
            let frames = await SongSheetHostedSupport.waitUntilSheetFrames(
                { $0.contains { $0.value == "No charts available" } },
                window: window, hostingView: hostingView
            )
            #expect(frames.contains { $0.value == "No charts available" },
                    "labels/values seen: \(frames.map { ($0.label, $0.value) })")
            #expect(
                !frames.contains { $0.value == "BEST SCORE" },
                "ChartScoresView must not mount for a deleted chart: \(frames.map { ($0.label, $0.value) })"
            )
        }
    }

    @Test("a pushed chart detail drops its score and attempts when its song is deleted outside Scores")
    func pushedChartDetailDropsAttemptsOnDelete() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let context = TestContainer.shared.container.mainContext
            let easy = SwiftUICoverageFixtures.makeChart(difficulty: .easy, level: 30)
            let song = SwiftUICoverageFixtures.makeSong(title: "Detail Deletion Song", charts: [easy])
            context.insert(song)
            context.insert(easy)
            try context.save()
            let service = ScorePersistenceService(modelContext: context)
            #expect(service.recordAttempt(
                LiveScoreSnapshot(score: 310, maxCombo: 12, hitAccuracy: 90),
                for: easy,
                atFullSpeed: true,
                speedMultiplier: 1.0
            ) == .newBest)

            let charts = SongRelationshipLoader.relationshipData(for: song).charts
            let (window, hostingView) = SongSheetHostedSupport.mount(
                NavigationStack { SongScoresView(song: song, initialCharts: charts) },
                viewport: CGSize(width: 700, height: 500),
                styleMask: [.titled, .resizable]
            )
            defer { window.orderOut(nil) }
            let mounted = await SongSheetHostedSupport.waitForAsync(window: window, hostingView: hostingView) {
                $0.contains { $0.label.contains("Best 310") }
            }
            let row = try #require(
                mounted.first { $0.label.contains("Best 310") },
                "the chart row did not draw"
            )
            #expect(pressLabeledElement(roots: [hostingView, window], targetLabel: row.label).accepted)

            let detail = await SongSheetHostedSupport.waitUntilSheetFrames(
                { $0.contains { $0.label == "100% speed" || $0.value == "100% speed" } },
                window: window, hostingView: hostingView
            )
            #expect(detail.contains { $0.label == "100% speed" || $0.value == "100% speed" })
            #expect(detail.contains { $0.label == "310" || $0.value == "310" })

            let deleted = await ServerSongStatusManager()
                .deleteLocalSong(song, container: TestContainer.shared.container)
            #expect(deleted)
            #expect(
                (try? ModelContext(TestContainer.shared.container).fetchCount(FetchDescriptor<ScoreRecord>())) == 0,
                "the production delete must remove the score rows"
            )

            let frames = await SongSheetHostedSupport.waitUntilSheetFrames(
                { $0.contains { $0.label == "This chart is no longer available"
                    || $0.value == "This chart is no longer available" } },
                window: window, hostingView: hostingView
            )
            #expect(
                frames.contains {
                    $0.label == "This chart is no longer available"
                        || $0.value == "This chart is no longer available"
                },
                "the open chart detail never reached its deleted state: \(frames.map { ($0.label, $0.value) })"
            )
            #expect(
                !frames.contains {
                    $0.label == "Play this chart to record a score"
                        || $0.value == "Play this chart to record a score"
                },
                "the deleted chart still invited play: \(frames.map { ($0.label, $0.value) })"
            )
            #expect(
                !frames.contains { $0.label == "100% speed" || $0.value == "100% speed" },
                "the deleted chart's attempt stayed visible: \(frames.map { ($0.label, $0.value) })"
            )
            #expect(
                !frames.contains { $0.label == "310" || $0.value == "310" },
                "the deleted chart's best score stayed visible: \(frames.map { ($0.label, $0.value) })"
            )
        }
    }

    @Test("a chart best-score save refreshes the copied row")
    func bestScoreSaveRefreshesCopiedRow() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let context = TestContainer.shared.container.mainContext
            let easy = SwiftUICoverageFixtures.makeChart(difficulty: .easy, level: 30)
            easy.bestScore = 100
            let song = SwiftUICoverageFixtures.makeSong(title: "Refresh Best Song", charts: [easy])
            context.insert(song)
            context.insert(easy)
            try context.save()

            let viewport = CGSize(width: 700, height: 500)
            let (window, hostingView) = SongSheetHostedSupport.mount(
                NavigationStack { SongScoresView(song: song, initialCharts: [easy]) },
                viewport: viewport,
                styleMask: [.titled, .resizable]
            )
            defer { window.orderOut(nil) }
            let initial = await SongSheetHostedSupport.waitForAsync(window: window, hostingView: hostingView) {
                $0.contains { $0.label.contains("Best 100") }
            }
            #expect(initial.contains { $0.label.contains("Best 100") })

            easy.bestScore = 300
            try context.save()
            let refreshed = await SongSheetHostedSupport.waitForAsync(window: window, hostingView: hostingView) {
                $0.contains { $0.label.contains("Best 300") }
            }
            #expect(refreshed.contains { $0.label.contains("Best 300") })
        }
    }

    @Test("the save watcher accepts only identifiers belonging to its song or rows")
    func saveWatcherAcceptsOnlyItsOwnIdentifiers() throws {
        let ownStore = TestContainer.ephemeralContainer()
        let otherStore = TestContainer.ephemeralContainer()
        let ownChart = SwiftUICoverageFixtures.makeChart(difficulty: .easy, level: 30)
        let ownSong = SwiftUICoverageFixtures.makeSong(title: "Own Save Song", charts: [ownChart])
        let otherSong = SwiftUICoverageFixtures.makeSong(title: "Other Save Song", charts: [])
        ownStore.context.insert(ownSong)
        ownStore.context.insert(ownChart)
        otherStore.context.insert(otherSong)
        try ownStore.context.save()
        try otherStore.context.save()

        let ownSongSave = Notification(
            name: ModelContext.didSave,
            userInfo: [ModelContext.NotificationKey.deletedIdentifiers.rawValue: [ownSong.persistentModelID]]
        )
        let ownChartSave = Notification(
            name: ModelContext.didSave,
            userInfo: [ModelContext.NotificationKey.updatedIdentifiers.rawValue: [ownChart.persistentModelID]]
        )
        let otherSave = Notification(
            name: ModelContext.didSave,
            userInfo: [ModelContext.NotificationKey.deletedIdentifiers.rawValue: [otherSong.persistentModelID]]
        )

        #expect(
            SongScoresView.isRelevantSave(
                ownSongSave, songID: ownSong.persistentModelID, rowIDs: [ownChart.persistentModelID]
            )
        )
        #expect(
            SongScoresView.isRelevantSave(
                ownChartSave, songID: ownSong.persistentModelID, rowIDs: [ownChart.persistentModelID]
            )
        )
        #expect(
            !SongScoresView.isRelevantSave(
                otherSave, songID: ownSong.persistentModelID, rowIDs: [ownChart.persistentModelID]
            )
        )
        #expect(
            !SongScoresView.isRelevantSave(
                Notification(name: ModelContext.didSave),
                songID: ownSong.persistentModelID,
                rowIDs: [ownChart.persistentModelID]
            )
        )
    }

    @Test("the save watcher treats only non-empty or true invalidatedAllIdentifiers as relevant")
    func saveWatcherHandlesInvalidatedAllIdentifiers() throws {
        let store = TestContainer.ephemeralContainer()
        let otherSong = SwiftUICoverageFixtures.makeSong(title: "Invalidated Song", charts: [])
        store.context.insert(otherSong)
        try store.context.save()

        let invalidatedKey = ModelContext.NotificationKey.invalidatedAllIdentifiers.rawValue
        let cases: [(Any, Bool)] = [
            ([PersistentIdentifier](), false),
            (Set<PersistentIdentifier>(), false),
            (false, false),
            (Set([otherSong.persistentModelID]), true),
            (true, true)
        ]
        for (value, expected) in cases {
            let note = Notification(name: ModelContext.didSave, userInfo: [invalidatedKey: value])
            #expect(SongScoresView.isRelevantSave(note, songID: nil, rowIDs: []) == expected)
        }
    }

    @Test("a missing song short-circuits initial rows even when a live chart is passed")
    func missingSongShortCircuitsInitialRows() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let context = TestContainer.shared.context
            let liveChart = SwiftUICoverageFixtures.makeChart(difficulty: .easy, level: 30)
            liveChart.bestScore = 456
            let deletedSong = SwiftUICoverageFixtures.makeSong(title: "Deleted Song", charts: [])
            context.insert(liveChart)
            context.insert(deletedSong)
            try context.save()
            #expect(await ServerSongStatusManager().deleteLocalSong(
                deletedSong, container: TestContainer.shared.container
            ))
            #expect(SongRelationshipLoader.isModelAvailable(liveChart))
            #expect(SongRelationshipLoader.hasStoreRow(liveChart))

            let (window, hostingView) = SongSheetHostedSupport.mount(
                NavigationStack { SongScoresView(song: deletedSong, initialCharts: [liveChart]) },
                viewport: CGSize(width: 700, height: 500),
                styleMask: [.titled, .resizable]
            )
            defer { window.orderOut(nil) }
            let frames = await SongSheetHostedSupport.waitForAsync(window: window, hostingView: hostingView) {
                $0.contains { $0.value == "No charts available" }
            }
            #expect(
                frames.contains { $0.value == "No charts available" },
                "labels/values seen: \(frames.map { ($0.label, $0.value) })"
            )
            #expect(
                !frames.contains { $0.label.contains("Best 456") },
                "a deleted song must not show chart rows: \(frames.map(\.label))"
            )
        }
    }

    @Test("a detached persisted chart is rejected by the row filter")
    func detachedPersistedChartIsRejectedByRowFilter() async throws {
        try await TestSetup.withTestSetup {
            let detachedChart = try await DetachedPersistedChartFixture.make()

            // Precondition: detached and persisted — permanent ID, no
            // context, not flagged deleted.
            #expect(detachedChart.modelContext == nil)
            #expect(detachedChart.isDeleted == false)

            // Keep the song stored so this exercises the chart row filter
            // rather than the missing-song short-circuit in init.
            let context = TestContainer.shared.context
            let song = SwiftUICoverageFixtures.makeSong(title: "Detached Chart Song", charts: [])
            context.insert(song)
            try context.save()
            let mount = SwiftUITestUtilities.assertViewWithEnvironment(
                NavigationStack { SongScoresView(song: song, initialCharts: [detachedChart]) },
                size: CGSize(width: 700, height: 500)
            )
            let texts = SwiftUITestUtilities.renderedTexts(from: mount.root)
            #expect(texts.contains("No charts available"), "got \(texts)")
            #expect(!texts.contains { $0.contains("Best") }, "the detached chart must draw no row: \(texts)")
        }
    }

}
#endif
