import Testing
import SwiftData
import Combine
import Foundation
@testable import Virgo

/// The states a song goes through, with the real service, downloader, cache and status
/// manager. Only the network and the audio files are faked.
@Suite("Server Song Download State Tests", .serialized)
@MainActor
struct ServerSongDownloadStateTests {
    /// Answers by "songID/file", can hold a file back before its first byte, and fails a
    /// file it has no body for.
    @MainActor
    private final class GatedDownloader: FileDownloading {
        var bodies: [String: Data] = [:]
        var held: Set<String> = []
        private var waiting: Set<String> = []

        func downloadData(
            from url: URL, onBytesReceived: @escaping @Sendable (Int64) -> Void
        ) async throws -> Data {
            let file = url.pathComponents.suffix(2).joined(separator: "/")
            while held.contains(file) {
                waiting.insert(file)
                try await Task.sleep(nanoseconds: 5_000_000)
            }
            guard let data = bodies[file] else { throw URLError(.fileDoesNotExist) }
            for count in [data.count / 2, data.count] {
                onBytesReceived(Int64(count))
                try await Task.sleep(nanoseconds: 10_000_000)
            }
            return data
        }

        func waitUntilHeld(_ file: String) async {
            let isHeld = await TestHelpers.waitFor(condition: { self.waiting.contains(file) })
            #expect(isHeld, "No download reached \(file)")
        }
    }

    private struct Rig {
        let service: ServerSongService
        let network: GatedDownloader
        let fetcher: MockSimfileFetcher
        let context: ModelContext
    }

    private func makeRig(hasAudioServer: Bool = true) -> Rig {
        let context = TestContainer.shared.context
        let network = GatedDownloader()
        let fetcher = MockSimfileFetcher()
        let (defaults, _) = TestUserDefaults.makeIsolated(
            suiteName: "ServerSongDownloadStateTests.\(UUID().uuidString)"
        )
        if hasAudioServer { defaults.set("https://r2.example", forKey: ServerConfig.r2BaseURLKey) }
        let downloader = ServerSongDownloader(
            downloader: network,
            fileManager: ServerSongDownloaderTests.MockServerSongFileManager(),
            config: ServerConfig(userDefaults: defaults, endpointDefaults: EndpointDefaults())
        )
        let service = ServerSongService(cache: ServerSongCache(fetcher: fetcher), downloader: downloader)
        service.setModelContext(context)
        return Rig(service: service, network: network, fetcher: fetcher, context: context)
    }

    /// A cached catalog row with an Easy and a Hard chart, BGM and preview, all served.
    private func insertSong(_ id: String, title: String, in rig: Rig) throws -> ServerSong {
        let dtx = Data("#TITLE: T\n#ARTIST: A\n#BPM: 120\n#DLEVEL: 50\n#03113: 01000000".utf8)
        let charts = ["easy", "hard"].map { level in
            rig.network.bodies["\(id)/\(level).dtx"] = dtx
            return ServerChart(
                difficulty: level, difficultyLabel: level.uppercased(), level: 10,
                filename: "\(level).dtx", size: dtx.count,
                fileURL: "https://r2.example/\(id)/\(level).dtx"
            )
        }
        rig.network.bodies["\(id)/bgm.m4a"] = Data(count: 3_000)
        rig.network.bodies["\(id)/preview.mp3"] = Data(count: 1_000)
        let song = ServerSong(
            songId: id, title: title, artist: "A", bpm: 120, charts: charts,
            hasBGM: true, hasPreview: true, bgmSize: 3_000, previewSize: 1_000
        )
        rig.context.insert(song)
        try rig.context.save()
        return song
    }

    private func progress(of id: String, in rig: Rig) throws -> SongDownloadProgress {
        guard case .downloading(let progress) = rig.service.downloadStates[id] else {
            throw TestError.missing("\(id) is not downloading")
        }
        return progress
    }

    private enum TestError: Error {
        case missing(String)
    }

    @Test("A whole song climbs to 100, ticking Charts, BGM and preview, and ends downloaded")
    func testWholeSong() async throws {
        try await TestSetup.withTestSetup {
            let rig = makeRig()
            let song = try insertSong("whole", title: "Whole", in: rig)
            rig.network.held = ["whole/easy.dtx", "whole/bgm.m4a"]

            let download = Task { await rig.service.downloadAndImportSong(song) }
            await rig.network.waitUntilHeld("whole/easy.dtx")
            var states: [SongDownloadProgress.State] = []
            let subscription = try progress(of: "whole", in: rig).$state.sink { states.append($0) }
            defer { subscription.cancel() }
            rig.network.held.remove("whole/easy.dtx")
            await rig.network.waitUntilHeld("whole/bgm.m4a")

            // Before the BGM's first byte, the Charts tick arrived without moving the bar.
            let last = try #require(states.last)
            let previous = try #require(states.dropLast().last)
            #expect(last.finishedParts == [.charts])
            #expect(previous.finishedParts.isEmpty)
            #expect(last.percentage == previous.percentage)

            rig.network.held = []
            let imported = await download.value

            let percentages = states.map(\.percentage)
            #expect(percentages == percentages.sorted(), "Never falls: \(percentages)")
            #expect(percentages.last == 100)
            let ticks = states.map(\.finishedParts).reduce(into: [Set<SongDownloadProgress.Part>]()) {
                if $0.last != $1 { $0.append($1) }
            }
            #expect(ticks == [[], [.charts], [.charts, .bgm], [.charts, .bgm, .preview]])
            #expect(imported)
            #expect(song.isDownloaded)
            #expect(rig.service.downloadStates.isEmpty)
            #expect(rig.service.notices.isEmpty)
        }
    }

    @Test("When the BGM and one chart fail, the song imports and one notice names all of it")
    func testIncompleteImport() async throws {
        try await TestSetup.withTestSetup {
            let rig = makeRig()
            let song = try insertSong("partial", title: "Partial", in: rig)
            rig.network.bodies["partial/hard.dtx"] = nil
            rig.network.bodies["partial/bgm.m4a"] = nil
            rig.network.held = ["partial/easy.dtx"]

            let download = Task { await rig.service.downloadAndImportSong(song) }
            await rig.network.waitUntilHeld("partial/easy.dtx")
            let progress = try progress(of: "partial", in: rig)
            rig.network.held = []
            let imported = await download.value

            #expect(imported)
            #expect(song.isDownloaded)
            #expect(progress.state.percentage == 100)
            #expect(progress.state.finishedParts == [.charts, .preview])
            #expect(rig.service.notices.map(\.title) == ["Partial was downloaded with problems."])
            #expect(rig.service.notices.first?.message ==
                    "The Hard chart (HARD) could not be imported. The BGM is missing. "
                    + "To get it, open the song under Downloaded, "
                    + "choose Delete song… and download it again. Deleting it also erases its scores.")
        }
    }

    @Test("With no audio server nothing is reported, and only Charts is listed")
    func testNoAudioServer() async throws {
        try await TestSetup.withTestSetup {
            let rig = makeRig(hasAudioServer: false)
            let song = try insertSong("quiet", title: "Quiet", in: rig)
            rig.network.held = ["quiet/easy.dtx"]

            let download = Task { await rig.service.downloadAndImportSong(song) }
            await rig.network.waitUntilHeld("quiet/easy.dtx")
            let progress = try progress(of: "quiet", in: rig)
            #expect(progress.state.parts == [.charts])
            rig.network.held = []

            #expect(await download.value)
            #expect(rig.service.notices.isEmpty)
        }
    }

    @Test("A song whose charts all fail is failed, and Retry downloads it")
    func testFailureAndRetry() async throws {
        try await TestSetup.withTestSetup {
            let rig = makeRig()
            let song = try insertSong("retry", title: "Retry", in: rig)
            let bodies = rig.network.bodies
            rig.network.bodies = [:]

            #expect(await rig.service.downloadAndImportSong(song) == false)
            #expect(rig.service.downloadStates["retry"]?.isFailed == true)
            #expect(rig.service.notices.isEmpty)

            rig.network.bodies = bodies
            rig.network.held = ["retry/easy.dtx"]
            let retry = Task { await rig.service.downloadAndImportSong(song) }
            await rig.network.waitUntilHeld("retry/easy.dtx")
            #expect(rig.service.isDownloading(song), "Retry clears the failure")
            rig.network.held = []

            #expect(await retry.value)
            #expect(song.isDownloaded)
            #expect(rig.service.downloadStates.isEmpty)
        }
    }

    @Test("A song already in the library ends downloaded, and deleting it leaves no old failure")
    func testAlreadyExistsThenDelete() async throws {
        try await TestSetup.withTestSetup {
            let rig = makeRig()
            let song = try insertSong("dup", title: "Dup", in: rig)
            let local = Song(
                title: "Dup", artist: "A", bpm: 120, duration: "3:00", genre: "DTX Import",
                isServerImported: true, serverSongId: "dup"
            )
            rig.context.insert(local)
            try rig.context.save()

            #expect(await rig.service.downloadAndImportSong(song) == false)
            #expect(song.isDownloaded)
            #expect(rig.service.downloadStates.isEmpty)

            rig.service.downloadStates["dup"] = .failed
            #expect(await rig.service.deleteLocalSong(local))

            #expect(song.isDownloaded == false)
            #expect(rig.service.downloadStates.isEmpty)
        }
    }

    @Test("Two downloads keep separate progress, and a refresh that drops one song loses neither")
    func testTwoDownloadsAcrossARefresh() async throws {
        try await TestSetup.withTestSetup {
            let rig = makeRig()
            let alpha = try insertSong("alpha", title: "Alpha", in: rig)
            let beta = try insertSong("beta", title: "Beta", in: rig)
            rig.network.held = ["alpha/bgm.m4a", "beta/bgm.m4a"]

            let first = Task { await rig.service.downloadAndImportSong(alpha) }
            let second = Task { await rig.service.downloadAndImportSong(beta) }
            await rig.network.waitUntilHeld("alpha/bgm.m4a")
            await rig.network.waitUntilHeld("beta/bgm.m4a")
            let alphaProgress = try progress(of: "alpha", in: rig)
            let betaProgress = try progress(of: "beta", in: rig)
            #expect(alphaProgress !== betaProgress)

            rig.fetcher.all = [.stub(id: "beta")]
            await rig.service.refreshCatalog()

            #expect(try progress(of: "alpha", in: rig) === alphaProgress)
            #expect(try progress(of: "beta", in: rig) === betaProgress)

            rig.network.bodies["alpha/bgm.m4a"] = nil
            rig.network.held = []
            #expect(await first.value)
            #expect(await second.value)

            let songs = try rig.context.fetch(FetchDescriptor<Song>())
            #expect(Set(songs.compactMap(\.serverSongId)) == ["alpha", "beta"])
            let cached = try rig.context.fetch(FetchDescriptor<ServerSong>())
            #expect(cached.map(\.songId) == ["beta"])
            #expect(cached.first?.isDownloaded == true)
            #expect(rig.service.notices.map(\.title) == ["Alpha was downloaded with problems."])
            #expect(rig.service.downloadStates.isEmpty)
        }
    }

    @Test("Progress and part ticks do not notify the service's observers")
    func testProgressDoesNotNotifyServiceObservers() async throws {
        try await TestSetup.withTestSetup {
            let rig = makeRig()
            let song = try insertSong("still", title: "Still", in: rig)
            rig.network.held = ["still/bgm.m4a", "still/preview.mp3"]

            let download = Task { await rig.service.downloadAndImportSong(song) }
            await rig.network.waitUntilHeld("still/bgm.m4a")
            let progress = try progress(of: "still", in: rig)
            let percentage = progress.state.percentage
            var notifications = 0
            let subscription = rig.service.objectWillChange.sink { notifications += 1 }
            defer { subscription.cancel() }

            rig.network.held.remove("still/bgm.m4a")
            await rig.network.waitUntilHeld("still/preview.mp3")

            #expect(progress.state.percentage > percentage)
            #expect(progress.state.finishedParts.contains(.bgm))
            #expect(notifications == 0)

            rig.network.held = []
            #expect(await download.value)
        }
    }

    @Test("The automatic refresh runs once with an empty cache, and not again after a failure")
    func testAutomaticRefreshRunsOnce() async throws {
        try await TestSetup.withTestSetup {
            let rig = makeRig()
            rig.fetcher.error = URLError(.notConnectedToInternet)
            #expect(rig.service.isAutomaticRefreshPending)

            await rig.service.refreshCatalogIfEmpty()
            await rig.service.refreshCatalogIfEmpty()

            #expect(rig.fetcher.fetchSimfilesCallCount == 1)
            #expect(rig.service.catalogRefreshFailed)
            #expect(rig.service.isAutomaticRefreshPending == false)
        }
    }

    @Test("With songs cached, or without a model context, there is no automatic refresh")
    func testNoAutomaticRefresh() async throws {
        try await TestSetup.withTestSetup {
            let rig = makeRig()
            _ = try insertSong("cached", title: "Cached", in: rig)

            await rig.service.refreshCatalogIfEmpty()

            #expect(rig.fetcher.fetchSimfilesCallCount == 0)
            #expect(rig.service.isAutomaticRefreshPending == false)

            let fetcher = MockSimfileFetcher()
            let detached = ServerSongService(cache: ServerSongCache(fetcher: fetcher))
            await detached.refreshCatalogIfEmpty()

            #expect(fetcher.fetchSimfilesCallCount == 0)
            #expect(detached.isAutomaticRefreshPending == false)
        }
    }
}
