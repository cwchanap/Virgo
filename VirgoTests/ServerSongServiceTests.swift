import Testing
import SwiftData
import Foundation
@testable import Virgo

@Suite("ServerSongService Tests", .serialized)
@MainActor
// swiftlint:disable:next type_body_length
struct ServerSongServiceTests {
    /// Coordinates a real detached deletion save with the cache replacement save.
    /// The two save closures block at their exact persistence boundaries so the
    /// test observes the replacement row after the deletion/refresh overlap,
    /// rather than asserting only that a mock method was called.
    private final class DeletionRefreshRaceCoordinator: @unchecked Sendable {
        let deletionSaveStarted = DispatchSemaphore(value: 0)
        let deletionSavePermission = DispatchSemaphore(value: 0)
        let deletionSaveCompleted = DispatchSemaphore(value: 0)
        let cacheSaveStarted = DispatchSemaphore(value: 0)
        let cacheSavePermission = DispatchSemaphore(value: 0)

        static func wait(on semaphore: DispatchSemaphore, timeout: TimeInterval = 10) {
            if semaphore.wait(timeout: .now() + timeout) != .success {
                Issue.record("Semaphore coordination timed out after \(timeout)s")
            }
        }
    }

    /// In-memory `FileDownloading` keyed by absolute URL; can throw for missing keys.
    private final class MockFileDownloader: FileDownloading, @unchecked Sendable {
        var responses: [String: Data] = [:]
        var throwsForAll = false

        func downloadData(
            from url: URL, onBytesReceived: @escaping @Sendable (Int64) -> Void
        ) async throws -> Data {
            if throwsForAll { throw URLError(.notConnectedToInternet) }
            guard let data = responses[url.absoluteString] else {
                throw URLError(.fileDoesNotExist)
            }
            return data
        }
    }

    @MainActor
    private final class MockServerSongCache: ServerSongCache {
        var refreshError: Error?
        var refreshCallCount = 0
        var onRefresh: (() -> Void)?

        init() { super.init(fetcher: MockSimfileFetcher()) }

        override func refreshCatalog(modelContext: ModelContext) async throws {
            refreshCallCount += 1
            onRefresh?()
            if let refreshError {
                throw refreshError
            }
        }
    }

    final class MockServerSongDownloader: ServerSongDownloader {
        var result = ServerSongDownloadResult.imported(chartWarnings: [], missingAudio: [])
        var receivedSongIDs: [String] = []

        @MainActor
        override func downloadAndImportSong(
            _ serverSong: ServerSong, container: ModelContainer, progress: SongDownloadProgress?
        ) async -> ServerSongDownloadResult {
            receivedSongIDs.append(serverSong.songId)
            return result
        }
    }

    @MainActor
    final class MockServerSongStatusManager: ServerSongStatusManager {
        var deleteLocalResult = true
        var refreshDownloadStatusCalled = false

        override func deleteLocalSong(_ song: Song, container: ModelContainer) async -> Bool {
            deleteLocalResult
        }

        override func refreshDownloadStatus(modelContext: ModelContext) async {
            refreshDownloadStatusCalled = true
        }
    }

    private func makeConfig(_ name: String, withR2: Bool) -> ServerConfig {
        let (defaults, _) = TestUserDefaults.makeIsolated(suiteName: name)
        if withR2 { defaults.set("https://r2.example", forKey: ServerConfig.r2BaseURLKey) }
        return ServerConfig(userDefaults: defaults)
    }

    private struct RaceWiring {
        let service: ServerSongService
    }

    private func makeRaceWiring(
        coordinator: DeletionRefreshRaceCoordinator,
        context: ModelContext
    ) -> RaceWiring {
        let statusManager = ServerSongStatusManager(
            saveContext: { backgroundContext in
                coordinator.deletionSaveStarted.signal()
                DeletionRefreshRaceCoordinator.wait(on: coordinator.deletionSavePermission)
                defer { coordinator.deletionSaveCompleted.signal() }
                try backgroundContext.save()
            }
        )
        let fetcher = MockSimfileFetcher(all: [.stub(id: "overlap")])
        let cache = ServerSongCache(
            fetcher: fetcher,
            statusManager: statusManager,
            saveContext: { replacementContext in
                coordinator.cacheSaveStarted.signal()
                DeletionRefreshRaceCoordinator.wait(on: coordinator.cacheSavePermission)
                try replacementContext.save()
            }
        )
        let service = ServerSongService(cache: cache, statusManager: statusManager)
        service.setModelContext(context)
        return RaceWiring(service: service)
    }

    private struct RaceSongData {
        let localSong: Song
    }

    private func seedRaceSongs(into context: ModelContext) throws -> RaceSongData {
        let temporaryDirectory = FileManager.default.temporaryDirectory
        let cachedSong = ServerSong(
            songId: "overlap",
            title: "Overlap",
            artist: "Race",
            bpm: 120,
            isDownloaded: true,
            bgmDownloaded: true,
            previewDownloaded: true
        )
        let localSong = Song(
            title: "Overlap",
            artist: "Race",
            bpm: 120,
            duration: "3:00",
            genre: "DTX Import",
            isServerImported: true,
            serverSongId: "overlap",
            bgmFilePath: temporaryDirectory.appendingPathComponent("virgo-overlap-bgm.ogg").path,
            previewFilePath: temporaryDirectory.appendingPathComponent("virgo-overlap-preview.mp3").path
        )
        context.insert(cachedSong)
        context.insert(localSong)
        try context.save()
        return RaceSongData(localSong: localSong)
    }

    @Test("loadServerSongs without model context is a no-op")
    func testLoadServerSongsWithoutModelContext() async {
        let status = MockServerSongStatusManager()
        let service = ServerSongService(statusManager: status)

        await service.loadServerSongs()

        #expect(status.refreshDownloadStatusCalled == false)
    }

    @Test("refreshCatalog is a no-op when modelContext is not set")
    func testRefreshWithoutModelContext() async {
        let service = ServerSongService()

        await service.refreshCatalog()
        #expect(service.isRefreshing == false)
        #expect(service.catalogRefreshFailed == false)
    }

    @Test("loadServerSongs reconciles status without owning catalog rows")
    func testLoadServerSongsReconcilesStatus() async throws {
        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context
            let status = MockServerSongStatusManager()

            let service = ServerSongService(statusManager: status)
            service.setModelContext(context)

            await service.loadServerSongs()
            #expect(status.refreshDownloadStatusCalled)
        }
    }

    @Test("refreshCatalog delegates to the cache")
    func testRefreshCatalogCallsCache() async throws {
        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context
            let cache = MockServerSongCache()
            let service = ServerSongService(cache: cache)
            service.setModelContext(context)

            await service.refreshCatalog()

            #expect(cache.refreshCallCount == 1)
            #expect(service.isRefreshing == false)
            #expect(service.catalogRefreshFailed == false)
        }
    }

    @Test("A refresh asked for while one is running is ignored")
    func testRefreshCatalogIgnoresReentry() async throws {
        try await TestSetup.withTestSetup {
            let cache = MockServerSongCache()
            let service = ServerSongService(cache: cache)
            service.setModelContext(TestContainer.shared.context)
            service.isRefreshing = true

            await service.refreshCatalog()

            #expect(cache.refreshCallCount == 0)
            #expect(service.isRefreshing)
        }
    }

    @Test("refreshCatalog populates cache from fetcher")
    func testServiceRefreshCatalog() async throws {
        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context
            let fetcher = MockSimfileFetcher(all: [.stub(id: "x"), .stub(id: "y")])
            let service = ServerSongService(cache: ServerSongCache(fetcher: fetcher, pageSize: 50))
            service.setModelContext(context)

            await service.refreshCatalog()

            let songs = try context.fetch(FetchDescriptor<ServerSong>())
            #expect(Set(songs.map(\.songId)) == ["x", "y"])
        }
    }

    @Test("A failed refresh uses only the refresh state, which the next refresh clears as it starts")
    func testRefreshCatalogFailureSetsRefreshState() async throws {
        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context
            let cache = MockServerSongCache()
            cache.refreshError = URLError(.notConnectedToInternet)
            let service = ServerSongService(cache: cache)
            service.setModelContext(context)

            await service.refreshCatalog()

            #expect(cache.refreshCallCount == 1)
            #expect(service.isRefreshing == false)
            #expect(service.catalogRefreshFailed)
            #expect(service.notices.isEmpty)

            var failedWhileRefreshing: Bool?
            cache.onRefresh = { failedWhileRefreshing = service.catalogRefreshFailed }
            await service.refreshCatalog()

            #expect(failedWhileRefreshing == false)
        }
    }

    @Test("deleteLocalSong returns false and posts a notice when modelContext is missing")
    func testDeleteLocalSongWithoutModelContext() async {
        let service = ServerSongService()
        let song = Song(title: "Missing", artist: "Context", bpm: 100.0, duration: "1:00", genre: "DTX Import")

        let success = await service.deleteLocalSong(song)

        #expect(success == false)
        #expect(service.notices.map(\.title) == ["Couldn’t delete Missing."])
        #expect(service.deletingSongs.isEmpty)
    }

    @Test("deleteLocalSong returns false immediately when song is already deleting")
    func testDeleteLocalSongWhenAlreadyDeleting() async {
        let service = ServerSongService()
        let song = Song(title: "A", artist: "B", bpm: 100.0, duration: "1:00", genre: "DTX Import")
        let key = song.persistentModelID
        service.deletingSongs = [key]

        let success = await service.deleteLocalSong(song)

        #expect(success == false)
        #expect(service.deletingSongs == [key])
    }

    @Test("deleteLocalSong posts a notice naming the song when the manager fails")
    func testDeleteLocalSongFailureWithContext() async throws {
        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context
            let statusManager = MockServerSongStatusManager()
            statusManager.deleteLocalResult = false
            let service = ServerSongService(statusManager: statusManager)
            service.setModelContext(context)

            let song = Song(title: "Fail Local", artist: "Artist", bpm: 100.0, duration: "1:00", genre: "DTX Import")
            let success = await service.deleteLocalSong(song)

            #expect(success == false)
            #expect(service.notices.map(\.title) == ["Couldn’t delete Fail Local."])
            #expect(service.deletingSongs.isEmpty)
        }
    }

    @Test("deleteLocalSong succeeds and clears deleting state when manager succeeds")
    func testDeleteLocalSongSuccessWithContext() async throws {
        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context
            let statusManager = MockServerSongStatusManager()
            statusManager.deleteLocalResult = true
            let service = ServerSongService(statusManager: statusManager)
            service.setModelContext(context)

            let song = Song(title: "Delete Local", artist: "Artist", bpm: 100.0, duration: "1:00", genre: "DTX Import")
            let success = await service.deleteLocalSong(song)

            #expect(success)
            #expect(service.notices.isEmpty)
            #expect(service.deletingSongs.isEmpty)
        }
    }

    @Test("local deletion reconciles a replacement cache row after refresh overlap")
    func testDeleteLocalSongReconcilesReplacementAfterRefreshOverlap() async throws {
        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context
            let container = TestContainer.shared.container
            let coordinator = DeletionRefreshRaceCoordinator()

            let wiring = makeRaceWiring(coordinator: coordinator, context: context)
            let songs = try seedRaceSongs(into: context)

            // Keep the detached deletion paused before persistence. The refresh
            // then snapshots the still-present local song and blocks at its own
            // replacement save, guaranteeing the intended interleaving.
            let deletionReady = Task.detached {
                DeletionRefreshRaceCoordinator.wait(on: coordinator.deletionSaveStarted)
            }
            let arbiter = Task.detached {
                DeletionRefreshRaceCoordinator.wait(on: coordinator.cacheSaveStarted)
                coordinator.deletionSavePermission.signal()
                DeletionRefreshRaceCoordinator.wait(on: coordinator.deletionSaveCompleted)
                // The service reconciliation saves the now-cleared replacement
                // row after the cache save resumes, using the same injected hook.
                coordinator.deletionSavePermission.signal()
                coordinator.cacheSavePermission.signal()
            }

            let deletionTask = Task { @MainActor in
                await wiring.service.deleteLocalSong(songs.localSong)
            }
            await deletionReady.value

            let refreshTask = Task { @MainActor in
                await wiring.service.refreshCatalog()
            }

            await refreshTask.value
            _ = await deletionTask.value
            await arbiter.value

            let verificationContext = ModelContext(container)
            let replacement = try #require(
                verificationContext.fetch(FetchDescriptor<ServerSong>())
                    .first { $0.songId == "overlap" }
            )
            #expect(replacement.isDownloaded == false)
            #expect(replacement.bgmDownloaded == false)
            #expect(replacement.previewDownloaded == false)
            let remainingSongs = try verificationContext.fetch(FetchDescriptor<Song>())
            #expect(remainingSongs.isEmpty)
        }
    }

    @Test("downloadAndImportSong returns false when song is already downloaded")
    func testDownloadAndImportSongAlreadyDownloaded() async {
        let service = ServerSongService()
        let serverSong = ServerSong(
            songId: "already-downloaded",
            title: "Downloaded",
            artist: "Artist",
            bpm: 120.0,
            isDownloaded: true
        )

        let success = await service.downloadAndImportSong(serverSong)

        #expect(success == false)
        #expect(service.downloadStates.isEmpty)
    }

    @Test("A failed download leaves the song failed, with no notice")
    func testDownloadAndImportSongDownloaderFailure() async throws {
        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context
            let downloader = MockServerSongDownloader()
            downloader.result = .failed(reason: "Synthetic downloader failure")
            let service = ServerSongService(downloader: downloader)
            service.setModelContext(context)

            let serverSong = ServerSong(songId: "download-fail", title: "Fail", artist: "Artist", bpm: 120.0)
            let success = await service.downloadAndImportSong(serverSong)

            #expect(success == false)
            #expect(service.downloadStates["download-fail"]?.isFailed == true)
            #expect(service.notices.isEmpty)
            #expect(serverSong.isDownloaded == false)
            #expect(downloader.receivedSongIDs == ["download-fail"])
        }
    }

    @Test("download success delegates cache status without direct cache write")
    func testDownloadSuccessDoesNotAuthorCapturedServerSong() async throws {
        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context
            let downloader = MockServerSongDownloader()
            let statusManager = MockServerSongStatusManager()
            var serviceSaveHookCalls = 0

            let service = ServerSongService(
                downloader: downloader,
                statusManager: statusManager,
                saveModelContext: { context in
                    serviceSaveHookCalls += 1
                    try context.save()
                }
            )
            service.setModelContext(context)

            let serverSong = ServerSong(songId: "download-ok", title: "OK", artist: "Artist", bpm: 120.0)
            context.insert(serverSong)
            try context.save()

            let success = await service.downloadAndImportSong(serverSong)

            #expect(success)
            #expect(serverSong.isDownloaded == false)
            #expect(serviceSaveHookCalls == 0)
            #expect(statusManager.refreshDownloadStatusCalled)
            #expect(downloader.receivedSongIDs == ["download-ok"])
        }
    }

    @Test("downloadAndImportSong returns false when song is already being downloaded")
    func testDownloadAndImportSongAlreadyDownloading() async {
        let service = ServerSongService()
        let serverSong = ServerSong(songId: "in-flight", title: "In Flight", artist: "Artist", bpm: 120.0)
        service.downloadStates = ["in-flight": .downloading(SongDownloadProgress())]

        let success = await service.downloadAndImportSong(serverSong)

        #expect(success == false)
        #expect(service.isDownloading(serverSong))
    }

    @Test("downloadAndImportSong leaves the song failed when modelContext is nil")
    func testDownloadAndImportSongWithoutModelContext() async {
        let service = ServerSongService()
        let serverSong = ServerSong(songId: "no-context", title: "No Context", artist: "Artist", bpm: 120.0)

        let success = await service.downloadAndImportSong(serverSong)

        #expect(success == false)
        #expect(service.downloadStates["no-context"]?.isFailed == true)
    }

    @Test("isDownloading and isDeleting helpers reflect tracking sets")
    func testHelperMethodsTrackState() async {
        let service = ServerSongService()
        let serverSong = ServerSong(songId: "song-x", title: "Song X", artist: "Artist X", bpm: 120.0)
        let localSong = Song(title: "Mixed Case", artist: "Artist", bpm: 100.0, duration: "1:00", genre: "Rock")

        service.downloadStates = ["song-x": .downloading(SongDownloadProgress())]
        service.deletingSongs = [localSong.persistentModelID]

        #expect(service.isDownloading(serverSong))
        #expect(service.isDeleting(localSong))
    }

    @Test("downloadAndImportSong imports song without charts and marks as downloaded")
    func testDownloadAndImportSongSuccessWithoutCharts() async throws {
        let config = makeConfig("ServerSongServiceTests.noCharts.\(UUID().uuidString)", withR2: false)
        let downloader = ServerSongDownloader(downloader: MockFileDownloader(), config: config)

        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context
            let service = ServerSongService(downloader: downloader)
            service.setModelContext(context)

            let serverSong = ServerSong(
                songId: "download-success",
                title: "Fresh Song",
                artist: "Fresh Artist",
                bpm: 135.5,
                charts: [],
                isDownloaded: false
            )
            context.insert(serverSong)
            try context.save()

            let success = await service.downloadAndImportSong(serverSong)

            #expect(success)
            #expect(service.notices.isEmpty)
            #expect(service.downloadStates.isEmpty)
            #expect(serverSong.isDownloaded == true)

            let importedSongs = try context.fetch(FetchDescriptor<Song>())
            let matchedSongs = importedSongs.filter {
                $0.title == "Fresh Song" &&
                    $0.artist == "Fresh Artist" &&
                    $0.genre == "DTX Import"
            }
            #expect(matchedSongs.count == 1)
            #expect(matchedSongs.first?.duration == "3:30")
        }
    }

    @Test("A song already in the library becomes downloaded, with no failure and no notice")
    func testDownloadAndImportSongDuplicateLocalSong() async throws {
        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context
            let service = ServerSongService()
            service.setModelContext(context)

            let existingSong = Song(
                title: "Duplicate Song",
                artist: "Duplicate Artist",
                bpm: 120.0,
                duration: "3:00",
                genre: "DTX Import",
                isServerImported: true,
                serverSongId: "duplicate-server-song"
            )
            context.insert(existingSong)
            try context.save()

            let serverSong = ServerSong(
                songId: "duplicate-server-song",
                title: "Duplicate Song",
                artist: "Duplicate Artist",
                bpm: 120.0,
                isDownloaded: false
            )
            context.insert(serverSong)
            try context.save()

            let success = await service.downloadAndImportSong(serverSong)

            #expect(success == false)
            #expect(serverSong.isDownloaded)
            #expect(service.notices.isEmpty)
            #expect(service.downloadStates.isEmpty)

            let allSongs = try context.fetch(FetchDescriptor<Song>())
            let duplicates = allSongs.filter {
                $0.title == "Duplicate Song" && $0.artist == "Duplicate Artist"
            }
            #expect(duplicates.count == 1)
        }
    }

    @Test("A song whose charts cannot be fetched is left failed")
    func testDownloadAndImportSongChartDownloadFailure() async throws {
        let mock = MockFileDownloader()
        mock.throwsForAll = true
        let config = makeConfig("ServerSongServiceTests.chartFail.\(UUID().uuidString)", withR2: false)
        let downloader = ServerSongDownloader(downloader: mock, config: config)

        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context
            let service = ServerSongService(downloader: downloader)
            service.setModelContext(context)

            let serverChart = ServerChart(
                difficulty: "expert",
                difficultyLabel: "MASTER",
                level: 90,
                filename: "master.dtx",
                size: 1024,
                fileURL: "https://r2.example/invalid-download/master.dtx"
            )
            let serverSong = ServerSong(
                songId: "invalid-download",
                title: "Invalid Download",
                artist: "Networkless",
                bpm: 160.0,
                charts: [serverChart],
                isDownloaded: false
            )

            let success = await service.downloadAndImportSong(serverSong)

            #expect(success == false)
            #expect(service.downloadStates["invalid-download"]?.isFailed == true)
            #expect(serverSong.isDownloaded == false)

            let allSongs = try context.fetch(FetchDescriptor<Song>())
            let matchedSongs = allSongs.filter { $0.title == "Invalid Download" && $0.artist == "Networkless" }
            #expect(matchedSongs.isEmpty)
        }
    }

    @Test("downloadAndImportSong imports chart notes and maps unknown difficulty to medium")
    func testDownloadAndImportSongWithChartSuccess() async throws {
        let mock = MockFileDownloader()
        let dtxContent = """
        #TITLE: Long Song
        #ARTIST: Long Artist
        #BPM: 165.55
        #DLEVEL: 88
        #03113: 01000000
        """
        mock.responses["https://r2.example/networked-song/master.dtx"] =
            dtxContent.data(using: .shiftJIS) ?? Data(dtxContent.utf8)
        let config = makeConfig("ServerSongServiceTests.chartOK.\(UUID().uuidString)", withR2: false)
        let downloader = ServerSongDownloader(downloader: mock, config: config)
        let service = ServerSongService(downloader: downloader)

        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context
            service.setModelContext(context)

            let serverChart = ServerChart(
                difficulty: "insane",
                difficultyLabel: "MASTER",
                level: 88,
                filename: "master.dtx",
                size: 4096,
                fileURL: "https://r2.example/networked-song/master.dtx"
            )
            let serverSong = ServerSong(
                songId: "networked-song",
                title: "Networked Song",
                artist: "Networked Artist",
                bpm: 100.0,
                charts: [serverChart],
                isDownloaded: false
            )
            context.insert(serverSong)
            try context.save()

            let success = await service.downloadAndImportSong(serverSong)

            #expect(success)
            #expect(service.notices.isEmpty)
            #expect(service.downloadStates.isEmpty)
            #expect(serverSong.isDownloaded == true)

            let importedSongs = try context.fetch(FetchDescriptor<Song>())
            let imported = importedSongs.first {
                $0.title == "Networked Song" && $0.artist == "Networked Artist"
            }
            #expect(imported != nil)
            #expect(imported?.bpm == 165.55)
            #expect(imported?.duration == "0:46")

            let charts = try context.fetch(FetchDescriptor<Chart>())
            let importedChart = charts.first { $0.song?.title == "Networked Song" }
            #expect(importedChart != nil)
            #expect(importedChart?.difficulty == .medium)
            #expect(importedChart?.level == 88)
            #expect(importedChart?.notesCount == 1)
        }
    }

}

extension ServerSongDownloadState {
    var isFailed: Bool {
        if case .failed = self { return true }
        return false
    }
}
