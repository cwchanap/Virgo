//
//  ServerCatalogScreenTests.swift
//  VirgoTests
//
//  The Server list on the real Songs screen: its states, its two refresh buttons,
//  what its rows say, and PNGs of it to compare with the boards.
//

import Foundation
import SwiftData
import SwiftUI
import Testing
@testable import Virgo

#if os(macOS)
/// Answers like `MockSimfileFetcher`, but not before it is released.
private final class HeldFetcher: SimfileFetching, @unchecked Sendable {
    var isReleased = false

    func fetchSimfiles(page: Int, pageSize: Int, search: String?) async throws -> SimfilePage {
        while !isReleased { try await Task.sleep(nanoseconds: 5_000_000) }
        return SimfilePage(simfiles: [], totalCount: 0)
    }

    func fetchSimfile(id: String) async throws -> SimfileDTO? { nil }
}

@MainActor
private final class ScreenModel: ObservableObject {
    @Published var searchText: String
    let service: ServerSongService
    let audio = AudioPlaybackService(startPlayback: { _ in false })

    init(
        searchText: String = "",
        fetcher: any SimfileFetching = MockSimfileFetcher(),
        downloader: ServerSongDownloader? = nil,
        statusManager: ServerSongStatusManager? = nil
    ) {
        self.searchText = searchText
        service = ServerSongService(
            cache: ServerSongCache(fetcher: fetcher), downloader: downloader, statusManager: statusManager
        )
        service.setModelContext(TestContainer.shared.context)
    }
}

/// The Songs screen fed from the test's store, as `ContentView` feeds it.
private struct Screen: View {
    @ObservedObject var model: ScreenModel
    @Query(sort: ContentView.serverSongSort) private var serverSongs: [ServerSong]

    var body: some View {
        SongsTabView(
            allSongs: [],
            serverSongs: serverSongs,
            serverSongService: model.service,
            searchText: $model.searchText,
            audioPlaybackService: model.audio,
            onChartSelect: { _ in },
            onShowScores: { _ in }
        )
    }
}

@Suite("Server catalog screen", .serialized, .timeLimit(.minutes(2)))
@MainActor
struct ServerCatalogScreenTests {
    private static let wide = CGSize(width: 1280, height: 832)

    /// The Songs screen switched to Server, on a store that outlives the window.
    private func openServer(_ model: ScreenModel, size: CGSize = wide) -> HostedAccessibilitySession {
        TestContainer.keepActiveStoreAlive()
        let session = HostedAccessibilitySession(
            of: Screen(model: model).modelContainer(TestContainer.shared.container), viewport: size
        )
        // With nothing downloaded the screen opens on first run.
        #expect(session.press(targetLabel: "Browse server").accepted)
        return session
    }

    private func spoken(_ session: HostedAccessibilitySession) -> [String] {
        let dump = session.labels()
        return dump.labels + dump.values
    }

    /// Lets the refresh and the rows' relationship loads run.
    private func settle() async throws {
        try await Task.sleep(nanoseconds: 200_000_000)
    }

    @discardableResult
    private func insert(_ id: String, title: String, charts: [String] = ["easy"]) throws -> ServerSong {
        let song = ServerSong(
            songId: id, title: title, artist: "Rock Masters", bpm: 140, durationSeconds: 225,
            charts: charts.map {
                ServerChart(
                    difficulty: $0, difficultyLabel: $0.uppercased(), level: 30,
                    filename: "\($0).dtx", size: 2_000_000
                )
            }
        )
        TestContainer.shared.context.insert(song)
        try TestContainer.shared.context.save()
        return song
    }

    @Test("Searching cached songs for nothing shows the no-matches card and starts no refresh")
    func noMatches() async throws {
        try await TestSetup.withTestSetup {
            try insert("thunder", title: "Thunder Beat")
            let fetcher = MockSimfileFetcher()
            let model = ScreenModel(searchText: "polka", fetcher: fetcher)
            let session = openServer(model)
            defer { session.close() }
            try await settle()

            var texts = spoken(session)
            #expect(texts.contains("No songs match “polka”"), "got \(texts)")
            #expect(texts.contains("Check the spelling."), "got \(texts)")
            #expect(!texts.contains("Nothing on the server yet"), "got \(texts)")
            #expect(fetcher.fetchSimfilesCallCount == 0)

            #expect(session.press(targetLabel: "Clear search").accepted)
            try await settle()

            texts = spoken(session)
            #expect(texts.contains("Thunder Beat"), "got \(texts)")
        }
    }

    @Test("The app lists server songs by title, whatever order they were cached in")
    func rowsSortedByTitle() async throws {
        try await TestSetup.withTestSetup {
            let titles = ["Mike", "Zulu", "Alpha", "yankee", "Delta"]
            for title in titles { try insert(title.lowercased(), title: title) }
            TestContainer.keepActiveStoreAlive()
            let app = ContentView()
                .modelContainer(TestContainer.shared.container)
                .environmentObject(MetronomeEngine(audioDriver: RecordingAudioDriver()))
                .environmentObject(PracticeSettingsService())
            let session = HostedAccessibilitySession(of: app, viewport: Self.wide)
            defer { session.close() }
            #expect(session.press(targetLabel: "Server \(titles.count)").accepted)
            try await settle()

            let shown = spoken(session).filter(titles.contains)
            #expect(shown == ["Alpha", "Delta", "Mike", "yankee", "Zulu"], "got \(shown)")
        }
    }

    @Test("Songs with the same title keep one order across catalog refreshes")
    func equalTitlesKeepTheirOrder() async throws {
        try await TestSetup.withTestSetup {
            let ids = ["e", "b", "f", "a", "d", "c"]
            let cache = ServerSongCache(fetcher: MockSimfileFetcher(all: ids.map { .stub(id: $0, title: "Same") }))
            let context = TestContainer.shared.context

            // A refresh reinserts every row, so without a tie-breaker the order is arbitrary.
            for _ in 0..<4 {
                try await cache.refreshCatalog(modelContext: context)
                let listed = try context.fetch(FetchDescriptor(sortBy: ContentView.serverSongSort))
                #expect(listed.map(\.songId) == ids.sorted())
            }
        }
    }

    @Test("A failed first refresh is recovered by either refresh button",
          arguments: ["Refresh server songs", "Try again"])
    func refreshRecovers(button: String) async throws {
        try await TestSetup.withTestSetup {
            let fetcher = MockSimfileFetcher()
            fetcher.error = URLError(.notConnectedToInternet)
            let model = ScreenModel(fetcher: fetcher)
            let session = openServer(model)
            defer { session.close() }

            #expect(await TestHelpers.waitFor { model.service.catalogRefreshFailed })
            var texts = spoken(session)
            #expect(fetcher.fetchSimfilesCallCount == 1)
            #expect(texts.contains("Couldn’t refresh the catalog."), "got \(texts)")
            #expect(texts.contains("Check your connection and try again."), "got \(texts)")
            #expect(!texts.contains("Nothing on the server yet"), "got \(texts)")

            fetcher.error = nil
            fetcher.all = [.stub(id: "recovered", title: "Recovered Song")]
            #expect(session.press(targetLabel: button).accepted)
            #expect(await TestHelpers.waitFor {
                fetcher.fetchSimfilesCallCount == 2 && !model.service.isRefreshing
            })
            try await settle()

            texts = spoken(session)
            #expect(texts.contains("Recovered Song"), "got \(texts)")
            #expect(!texts.contains("Couldn’t refresh the catalog."), "got \(texts)")
        }
    }

    @Test("Download, the bar and Retry name the song, and the bar speaks its percentage")
    func rowAccessibility() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let song = try insert("thunder", title: "Thunder Beat")
            let viewport = CGSize(width: 900, height: 120)
            var retries = 0
            func row(_ state: ServerSongDownloadState?) -> ServerSongRow {
                ServerSongRow(serverSong: song, layout: .twoLines, downloadState: state) { retries += 1 }
            }

            let download = hostedAccessibilityNode(
                of: row(nil), viewport: viewport, targetLabel: "Download Thunder Beat"
            )
            #expect(download?.help == "Download Thunder Beat")

            let progress = SongDownloadProgress()
            progress.plan([(.charts, 100), (.bgm, 900)])
            progress.receive(100, file: 0)
            progress.end(file: 0)
            progress.finish(.charts)
            progress.receive(350, file: 1)
            let bar = hostedAccessibilityNode(
                of: row(.downloading(progress)), viewport: viewport, targetLabel: "Downloading Thunder Beat"
            )
            #expect(bar?.value == "45%")

            #expect(hostedPerformPress(
                of: row(.failed), viewport: viewport, targetLabel: "Retry downloading Thunder Beat"
            ).accepted)
            #expect(retries == 1)

            song.isDownloaded = true
            let tick = hostedAccessibilityNode(
                of: row(nil), viewport: viewport, targetLabel: "Thunder Beat downloaded"
            )
            #expect(tick != nil)
        }
    }

    // MARK: - Renders

    /// Honors `TOYBOX_ARTIFACT_DIR`, like the other Toybox render tests.
    private static func artifact(_ name: String) -> URL {
        let custom = ProcessInfo.processInfo.environment["TOYBOX_ARTIFACT_DIR"] ?? ""
        let directory = custom.isEmpty
            ? FileManager.default.temporaryDirectory.appendingPathComponent("toybox-artifacts")
            : URL(fileURLWithPath: custom, isDirectory: true)
        return directory.appendingPathComponent("\(name).png")
    }

    private func snapshot(_ session: HostedAccessibilitySession, _ name: String) throws {
        try session.snapshot(to: Self.artifact("\(name)-light"), colorScheme: .light)
        try session.snapshot(to: Self.artifact("\(name)-dark"), colorScheme: .dark)
    }

    /// One song per candy, so the render shows all six tints.
    private static let tintedIDs: [String] = ToyboxCandy.allCases.map { candy in
        (0...).lazy.map { "song-\($0)" }.first { ToyboxSongTint.candy(for: $0) == candy } ?? ""
    }

    @Test("Renders the four row states and six tints at every width", arguments: [1280, 1040, 834, 700, 390])
    func renderRows(width: Int) async throws {
        try await TestSetup.withTestSetup {
            let titles = [
                "Blast Beat Fury", "Electronic Pulse", "Funk Machine",
                "Odd Meter Study in a Very Long Title That Cannot Fit on One Line", "Shuffle Blues", "Thunder Beat"
            ]
            let songs = try zip(Self.tintedIDs, titles).map { id, title in
                try insert(id, title: title, charts: ["easy", "medium", "hard", "expert"])
            }
            songs[5].isDownloaded = true
            let progress = SongDownloadProgress()
            progress.plan([(.charts, 100), (.bgm, 800), (.preview, 100)])
            progress.receive(100, file: 0)
            progress.end(file: 0)
            progress.finish(.charts)
            progress.receive(350, file: 1)
            let model = ScreenModel()
            model.service.downloadStates = [
                songs[2].songId: .downloading(progress), songs[0].songId: .failed
            ]
            let session = openServer(model, size: CGSize(width: width, height: width < 700 ? 1150 : 832))
            defer { session.close() }
            try await settle()

            try snapshot(session, "server-rows-\(width)")
        }
    }

    @Test("Renders each catalog state, wide and narrow", arguments: [1280, 390])
    func renderStates(width: Int) async throws {
        try await TestSetup.withTestSetup {
            let size = CGSize(width: width, height: 832)
            let held = HeldFetcher()
            let loading = openServer(ScreenModel(fetcher: held), size: size)
            try await settle()
            #expect(spoken(loading).contains("Loading the catalog…"))
            try snapshot(loading, "server-loading-\(width)")
            @MainActor func refreshX() -> CGFloat? {
                loading.frames().first { $0.label == "Refresh server songs" }?.frame.minX
            }
            let refreshXWhileLoading = refreshX()
            held.isReleased = true
            try await settle()
            #expect(spoken(loading).contains("Nothing on the server yet"))
            // Placeholders wider than the screen would push the header sideways.
            #expect(refreshXWhileLoading != nil && refreshXWhileLoading == refreshX())
            try snapshot(loading, "server-empty-\(width)")
            loading.close()

            let offline = MockSimfileFetcher()
            offline.error = URLError(.notConnectedToInternet)
            let unavailable = openServer(ScreenModel(fetcher: offline), size: size)
            try await settle()
            try snapshot(unavailable, "server-unavailable-\(width)")
            unavailable.close()

            try insert("thunder", title: "Thunder Beat")
            let search = openServer(ScreenModel(searchText: "polka"), size: size)
            try await settle()
            try snapshot(search, "server-no-matches-\(width)")
            search.close()

            let stale = ScreenModel(fetcher: offline)
            await stale.service.refreshCatalog()
            let cached = openServer(stale, size: size)
            try await settle()
            #expect(spoken(cached).contains("Showing the songs from your last visit."))
            try snapshot(cached, "server-refresh-failed-over-list-\(width)")
            cached.close()
        }
    }

    @Test("A download notice shows above the list until Dismiss", arguments: [1280, 390])
    func downloadNotice(width: Int) async throws {
        try await TestSetup.withTestSetup {
            let downloader = ServerSongServiceTests.MockServerSongDownloader()
            downloader.result = .imported(chartWarnings: [], missingAudio: [.bgm])
            let model = ScreenModel(
                downloader: downloader, statusManager: ServerSongServiceTests.MockServerSongStatusManager()
            )
            _ = await model.service.downloadAndImportSong(
                ServerSong(songId: "funk", title: "Funk Machine", artist: "Groove Unit", bpm: 104)
            )
            let session = openServer(model, size: CGSize(width: width, height: 832))
            defer { session.close() }
            try await settle()
            #expect(spoken(session).contains("Funk Machine was downloaded with problems."))
            try snapshot(session, "server-notice-\(width)")
            #expect(session.press(targetLabel: "Dismiss").accepted)
            try await settle()
            #expect(!spoken(session).contains("Funk Machine was downloaded with problems."))
        }
    }
}
#endif
