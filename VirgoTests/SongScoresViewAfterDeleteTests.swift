//
//  SongScoresViewAfterDeleteTests.swift
//  VirgoTests
//
//  B.8 (VIRGO-39): a song's score list can stay mounted behind Songs while
//  the song is deleted in the sheet. The view keeps its copied title and
//  shows its existing "No charts available" instead of reading deleted models.
//
//  The mounted-window frames probe only ever sees a window's first-render
//  AX tree, so the real window proves the charts-loaded list, and the forced
//  redraw — the view value rebuilt from the deleted song, what SwiftUI
//  produces on a pop-and-repush — is asserted through the same rendered-text
//  harness as the other SongScoresView tests.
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
    @Test("deleting the song outside Scores leaves the copied title and No charts available")
    func deletingTheSongLeavesCopiedTitleAndNoCharts() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            // The app draws from the container's main context; the delete
            // below goes through a background context, exactly as in the app.
            let context = TestContainer.shared.container.mainContext
            let easy = SwiftUICoverageFixtures.makeChart(difficulty: .easy, level: 30)
            easy.bestScore = 204_310
            let song = SwiftUICoverageFixtures.makeSong(title: "Scores Deletion Song", charts: [easy])
            context.insert(song)
            context.insert(easy)
            try context.save()

            let charts = SongRelationshipLoader.relationshipData(for: song).charts
            #expect(charts.count == 1)

            // The score list is mounted with its charts loaded in a real window.
            let (window, hostingView) = SongSheetHostedSupport.mount(
                NavigationStack { SongScoresView(song: song, initialCharts: charts) },
                viewport: CGSize(width: 700, height: 500)
            )
            defer { window.orderOut(nil) }
            _ = await SongSheetHostedSupport.waitForAsync(window: window, hostingView: hostingView) {
                $0.contains { $0.label.contains("Best 204,310") }
            }

            // Production delete path: the manager's detached background
            // context deletes the song (charts cascade) and saves.
            let deleted = await ServerSongStatusManager()
                .deleteLocalSong(song, container: TestContainer.shared.container)
            #expect(deleted)
            #expect(
                (try? ModelContext(TestContainer.shared.container).fetchCount(FetchDescriptor<Song>())) == 0,
                "the production delete must empty the store"
            )

            // The forced redraw: the list is rebuilt from the deleted song.
            // Building it reads the song's title into the copy — it must not
            // crash, and the copy must hold.
            let redrawn = SongScoresView(song: song, initialCharts: charts)
            let mountedTitle = Mirror(reflecting: redrawn).children.first { $0.label == "title" }
            #expect(mountedTitle?.value as? String == "Scores Deletion Song")

            let redrawnMount = SwiftUITestUtilities.assertViewWithEnvironment(
                NavigationStack { redrawn },
                size: CGSize(width: 700, height: 500)
            )
            let texts = SwiftUITestUtilities.renderedTexts(from: redrawnMount.root)
            #expect(texts.contains("No charts available"), "got \(texts)")
            #expect(!texts.contains("Best 204,310"), "the deleted song's chart row must be gone: \(texts)")
        }
    }

    @Test("a chart deleted in the view's own context leaves no row on redraw")
    func sameContextDeletedChartLeavesRowGoneOnRedraw() async throws {
        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.container.mainContext
            let easy = SwiftUICoverageFixtures.makeChart(difficulty: .easy, level: 30)
            easy.bestScore = 204_310
            let song = SwiftUICoverageFixtures.makeSong(title: "Own Context Deletion Song", charts: [easy])
            context.insert(song)
            context.insert(easy)
            try context.save()

            let charts = SongRelationshipLoader.relationshipData(for: song).charts
            #expect(charts.count == 1)
            context.delete(easy)
            try context.save()

            // The loader the view uses drops a chart deleted in its own
            // context, and the empty state replaces the row.
            let remainingCharts = SongRelationshipLoader.relationshipData(for: song).charts
            #expect(remainingCharts.isEmpty)

            let redrawn = SongScoresView(song: song, initialCharts: remainingCharts)
            let redrawnMount = SwiftUITestUtilities.assertViewWithEnvironment(
                NavigationStack { redrawn },
                size: CGSize(width: 700, height: 500)
            )
            let texts = SwiftUITestUtilities.renderedTexts(from: redrawnMount.root)
            #expect(texts.contains("No charts available"), "got \(texts)")
            #expect(!texts.contains("Best 204,310"), "the deleted chart's row must be gone: \(texts)")
        }
    }
}
#endif
