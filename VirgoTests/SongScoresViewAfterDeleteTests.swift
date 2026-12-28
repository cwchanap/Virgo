//
//  SongScoresViewAfterDeleteTests.swift
//  VirgoTests
//
//  B.8 (VIRGO-39): a song's score list can stay mounted behind Songs while
//  the song is deleted in the sheet. The mounted screen keeps its copied
//  title and shows its existing "No charts available" instead of reading
//  deleted models.
//
//  The redraw is observed on the SAME mounted window: a state change inside
//  the mounted hierarchy (an observed nudge object — the same mechanism the
//  song-sheet presentation tests use with their observed service's stop())
//  invalidates the host, the mounted SongScoresView re-renders in place,
//  and each poll pass pumps the run loop and re-walks the window's
//  accessibility frames. The screen mounts in a titled window because the
//  macOS navigation title draws in the title bar: its copied title is the
//  window's accessibility label, the chart row is the List row's label, and
//  the empty state is plain SwiftUI text (empty label, text in the value).
//

import SwiftUI
import SwiftData
import Testing
@testable import Virgo

#if os(macOS)
import AppKit

/// The mounted-hierarchy redraw nudge: bumping `tick` after the delete
/// invalidates the host exactly like the song-sheet presentation tests'
/// observed-service `stop()` — the mounted `SongScoresView` re-renders in
/// place (same identity, its `charts` state kept over the original array).
@MainActor
private final class RedrawNudge: ObservableObject {
    @Published var tick = 0
}

/// The Scores screen as production presents it: pushed inside a stack whose
/// navigation title the screen owns. The host and its nudge are mounted
/// BEFORE the delete — nothing new is built afterwards.
@MainActor
private struct MountedScoresScreenHost: View {
    let song: Song
    let charts: [Chart]
    @ObservedObject var nudge: RedrawNudge

    var body: some View {
        // Read (not just observe) the tick so the dependency is explicit.
        let redrawn = nudge.tick >= 0
        NavigationStack { SongScoresView(song: song, initialCharts: charts) }
            .opacity(redrawn ? 1 : 1)
    }
}

/// Mirrors `SongSheetHostedSupport.mount` with a TITLED window: the macOS
/// navigation title draws in the title bar, so the screen's copied title is
/// observable through the window's accessibility label.
@MainActor
private func mountScoresScreen(_ view: some View, viewport: CGSize) -> (window: NSWindow, hostingView: NSView) {
    let hostingView = NSHostingView(rootView: AnyView(
        view.frame(minWidth: viewport.width, minHeight: viewport.height, alignment: .top)
    ))
    hostingView.frame = CGRect(origin: .zero, size: viewport)
    let window = NSWindow(
        contentRect: CGRect(origin: .zero, size: viewport),
        styleMask: [.titled, .resizable],
        backing: .buffered,
        defer: false
    )
    window.contentView = hostingView
    window.orderBack(nil)
    hostingView.layoutSubtreeIfNeeded()
    hostingView.displayIfNeeded()
    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    return (window: window, hostingView: hostingView)
}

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
            easy.bestScore = 204_310
            let song = SwiftUICoverageFixtures.makeSong(title: "Scores Deletion Song", charts: [easy])
            context.insert(song)
            context.insert(easy)
            try context.save()

            let charts = SongRelationshipLoader.relationshipData(for: song).charts
            #expect(charts.count == 1)

            // The score list is mounted BEFORE the delete, with its copied
            // title and its chart row visible in a real window.
            let nudge = RedrawNudge()
            let (window, hostingView) = mountScoresScreen(
                MountedScoresScreenHost(song: song, charts: charts, nudge: nudge),
                viewport: CGSize(width: 700, height: 500)
            )
            defer { window.orderOut(nil) }
            let mounted = await SongSheetHostedSupport.waitForAsync(window: window, hostingView: hostingView) {
                $0.contains { $0.label == "Scores Deletion Song" }
                    && $0.contains { $0.label.contains("Best 204,310") }
            }
            #expect(mounted.contains { $0.label == "Scores Deletion Song" })
            #expect(mounted.contains { $0.label.contains("Best 204,310") })

            // Production delete path: the manager's detached background
            // context deletes the song (charts cascade) and saves.
            let deleted = await ServerSongStatusManager()
                .deleteLocalSong(song, container: TestContainer.shared.container)
            #expect(deleted)
            #expect(
                (try? ModelContext(TestContainer.shared.container).fetchCount(FetchDescriptor<Song>())) == 0,
                "the production delete must empty the store"
            )

            // Force the mounted screen to redraw through its observed nudge
            // and poll its accessibility frames until the filter has dropped
            // the deleted chart.
            nudge.tick += 1
            let frames = await Self.redrawnFrames(window: window, hostingView: hostingView) {
                $0.contains { $0.value == "No charts available" }
            }

            #expect(frames.contains { $0.value == "No charts available" },
                    "labels/values seen: \(frames.map { ($0.label, $0.value) })")
            #expect(
                !frames.contains { $0.label.contains("Best 204,310") },
                "the deleted song's chart row must be gone: \(frames.map(\.label))"
            )
            #expect(
                frames.contains { $0.label == "Scores Deletion Song" },
                "the navigation title must still draw the copied title: \(frames.map(\.label))"
            )
        }
    }

    /// Bounded, condition-based redraw poll: each pass yields (drains the
    /// delete's task hops), pumps the run loop so the SwiftUI/AppKit update
    /// actually renders, forces layout, and re-walks the mounted window's
    /// frames. Returns the frames from the pass where `condition` held (or
    /// the deadline's).
    private static func redrawnFrames(
        window: NSWindow,
        hostingView: NSView,
        until condition: @escaping ([HostedAccessibilityElementFrameInfo]) -> Bool
    ) async -> [HostedAccessibilityElementFrameInfo] {
        let deadline = Date().addingTimeInterval(3)
        var frames = hostedAccessibilityFrames(in: window, hostingView: hostingView)
        while !condition(frames), Date() < deadline {
            await Task.yield()
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
            hostingView.layoutSubtreeIfNeeded()
            frames = hostedAccessibilityFrames(in: window, hostingView: hostingView)
        }
        return frames
    }

    @Test("a chart deleted in the view's own context is dropped by the row filter on redraw")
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
            #expect(!texts.contains("Best 204,310"), "the deleted chart's row must be gone: \(texts)")
        }
    }

    @Test("a detached persisted chart is rejected by the row filter")
    func detachedPersistedChartIsRejectedByRowFilter() async throws {
        try await TestSetup.withTestSetup {
            let detachedChart = try await Self.makeDetachedPersistedChart()

            // Precondition: detached and persisted — permanent ID, no
            // context, not flagged deleted.
            #expect(detachedChart.modelContext == nil)
            #expect(detachedChart.isDeleted == false)

            let song = SwiftUICoverageFixtures.makeSong(title: "Detached Chart Song", charts: [])
            let mount = SwiftUITestUtilities.assertViewWithEnvironment(
                NavigationStack { SongScoresView(song: song, initialCharts: [detachedChart]) },
                size: CGSize(width: 700, height: 500)
            )
            let texts = SwiftUITestUtilities.renderedTexts(from: mount.root)
            #expect(texts.contains("No charts available"), "got \(texts)")
            #expect(!texts.contains("Best"), "the detached chart must draw no row: \(texts)")
        }
    }

    /// A chart that was inserted and saved, then had its container — with it
    /// the context — discarded: permanent ID, `modelContext == nil`.
    static func makeDetachedPersistedChart() async throws -> Chart {
        let chart: Chart = try {
            let schema = Schema([
                Song.self, Chart.self, Note.self, ChartControlEvent.self,
                ServerSong.self, ServerChart.self, ScoreRecord.self
            ])
            let container = try ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]
            )
            let context = container.mainContext
            let chart = Chart(difficulty: .easy)
            context.insert(chart)
            try context.save()
            return chart
        }()
        // The container's teardown — what nils the chart's context — rides
        // runloop-pool drains whose timing varies with preceding work, so
        // poll (bounded) until the chart is actually detached.
        var spins = 0
        while chart.modelContext != nil, spins < 50 {
            spins += 1
            await Task.yield()
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
        return chart
    }
}
#endif
