import Testing
import SwiftData
import Combine
import Foundation
@testable import Virgo

@Suite("ServerSongDownloader Tests", .serialized)
@MainActor
struct ServerSongDownloaderTests {
    /// In-memory `FileDownloading` keyed by absolute URL; records requests.
    private final class MockFileDownloader: FileDownloading, @unchecked Sendable {
        var responses: [String: Data] = [:]
        private(set) var requestedURLs: [String] = []

        func downloadData(
            from url: URL, onBytesReceived: @escaping @Sendable (Int64) -> Void
        ) async throws -> Data {
            requestedURLs.append(url.absoluteString)
            guard let data = responses[url.absoluteString] else {
                throw URLError(.fileDoesNotExist)
            }
            return data
        }
    }

    /// Reports each body in two halves, pausing so the reports reach the main actor.
    private final class SteppingDownloader: FileDownloading, @unchecked Sendable {
        var responses: [String: Data] = [:]   // by last path component
        /// Runs before the first byte of a file.
        var willDeliver: (@MainActor (String) -> Void)?

        func downloadData(
            from url: URL, onBytesReceived: @escaping @Sendable (Int64) -> Void
        ) async throws -> Data {
            guard let data = responses[url.lastPathComponent] else { throw URLError(.fileDoesNotExist) }
            await willDeliver?(url.lastPathComponent)
            for count in [data.count / 2, data.count] {
                onBytesReceived(Int64(count))
                try await Task.sleep(nanoseconds: 20_000_000)
            }
            return data
        }
    }

    final class MockServerSongFileManager: ServerSongFileManager {
        var savedBGMData: [Data] = []
        var savedPreviewData: [Data] = []
        var bgmPathToReturn = "/tmp/mock-bgm.m4a"
        var previewPathToReturn = "/tmp/mock-preview.mp3"

        override func saveBGMFile(_ data: Data, for songId: String) throws -> String {
            savedBGMData.append(data)
            return bgmPathToReturn
        }

        override func savePreviewFile(_ data: Data, for songId: String) throws -> String {
            savedPreviewData.append(data)
            return previewPathToReturn
        }
    }

    private let r2Base = "https://r2.example"

    private func makeConfig(_ name: String, withR2: Bool) -> ServerConfig {
        let (defaults, _) = TestUserDefaults.makeIsolated(suiteName: name)
        if withR2 { defaults.set(r2Base, forKey: ServerConfig.r2BaseURLKey) }
        return ServerConfig(userDefaults: defaults)
    }

    private func chart(_ diff: String, label: String, level: Int, file: String, songId: String) -> ServerChart {
        ServerChart(
            difficulty: diff, difficultyLabel: label, level: level,
            filename: file, size: 100,
            fileURL: "\(r2Base)/\(songId)/\(file)", fileEncoding: "SHIFT_JIS"
        )
    }

    private func makeMultiDifficultyServerSong() -> ServerSong {
        let songId = "multi-diff"
        let serverSong = ServerSong(
            songId: songId, title: "Multi Diff", artist: "Tester", bpm: 120.0,
            charts: [], isDownloaded: false, hasBGM: true, hasPreview: true
        )
        serverSong.charts = [
            chart("easy", label: "Easy", level: 10, file: "easy.dtx", songId: songId),
            chart("medium", label: "Normal", level: 20, file: "medium.dtx", songId: songId),
            chart("hard", label: "Hard", level: 30, file: "hard.dtx", songId: songId),
            chart("expert", label: "Expert", level: 40, file: "expert.dtx", songId: songId)
        ]
        return serverSong
    }

    private func dtxData(_ content: String) -> Data {
        content.data(using: .shiftJIS) ?? Data(content.utf8)
    }

    @Test("downloadAndImportSong maps all known difficulties and downloads optional files")
    func testDownloadAndImportSongMapsDifficultiesAndDownloadsOptionalFiles() async throws {
        let fileManager = MockServerSongFileManager()
        let mock = MockFileDownloader()
        let dtxWithoutBGM = dtxData(
            "#TITLE: Multi Diff\n#ARTIST: Tester\n#BPM: 200\n#DLEVEL: 88\n#03113: 01000000"
        )
        let dtxWithBGM = dtxData(
            "#TITLE: Multi Diff\n#ARTIST: Tester\n#BPM: 200\n#DLEVEL: 88\n#00001: 0000001A\n#03113: 01000000"
        )
        mock.responses["\(r2Base)/multi-diff/easy.dtx"] = dtxWithoutBGM
        for file in ["medium.dtx", "hard.dtx", "expert.dtx"] {
            mock.responses["\(r2Base)/multi-diff/\(file)"] = dtxWithBGM
        }
        mock.responses["\(r2Base)/multi-diff/bgm.m4a"] = Data([0x10, 0x11, 0x12])
        mock.responses["\(r2Base)/multi-diff/preview.mp3"] = Data([0x20, 0x21, 0x22])

        let config = makeConfig("ServerSongDownloaderTests.multi.\(UUID().uuidString)", withR2: true)
        let downloader = ServerSongDownloader(downloader: mock, fileManager: fileManager, config: config)

        try await TestSetup.withTestSetup {
            let container = TestContainer.shared.container
            let serverSong = makeMultiDifficultyServerSong()

            let result = await downloader.downloadAndImportSong(serverSong, container: container)
            #expect(result == .imported(chartWarnings: [], missingAudio: []))
            #expect(fileManager.savedBGMData == [Data([0x10, 0x11, 0x12])])
            #expect(fileManager.savedPreviewData == [Data([0x20, 0x21, 0x22])])

            let verificationContext = ModelContext(container)
            let songs = try verificationContext.fetch(FetchDescriptor<Song>())
            let importedSong = songs.first {
                $0.title == "Multi Diff" && $0.artist == "Tester" && $0.genre == "DTX Import"
            }
            #expect(importedSong?.isServerImported == true, "Downloaded song must be marked as server-imported")
            #expect(importedSong?.serverSongId == "multi-diff", "Downloaded song must persist the server songId")
            #expect(importedSong?.bgmFilePath == "/tmp/mock-bgm.m4a")
            #expect(importedSong?.previewFilePath == "/tmp/mock-preview.mp3")
            #expect(importedSong?.bgmStartOffsetSeconds == nil)

            let allCharts = try verificationContext.fetch(FetchDescriptor<Chart>())
            let importedCharts = allCharts.filter { $0.song?.title == "Multi Diff" && $0.song?.artist == "Tester" }
            #expect(importedCharts.count == 4)
            #expect(importedCharts.contains { $0.difficulty == .easy })
            #expect(importedCharts.contains { $0.difficulty == .medium })
            #expect(importedCharts.contains { $0.difficulty == .hard })
            #expect(importedCharts.contains { $0.difficulty == .expert })

            #expect(
                mock.requestedURLs == [
                    "\(r2Base)/multi-diff/easy.dtx",
                    "\(r2Base)/multi-diff/medium.dtx",
                    "\(r2Base)/multi-diff/hard.dtx",
                    "\(r2Base)/multi-diff/expert.dtx",
                    "\(r2Base)/multi-diff/bgm.m4a",
                    "\(r2Base)/multi-diff/preview.mp3"
                ]
            )
        }
    }

    @Test("downloadAndImportSong fails when all charts are undecodable")
    func testDownloadAndImportSongFailsWhenAllChartsUndecodable() async throws {
        let mock = MockFileDownloader()
        mock.responses["\(r2Base)/non-shift/broken.dtx"] = Data([0xFF, 0xFF, 0xFF])
        let config = makeConfig("ServerSongDownloaderTests.broken.\(UUID().uuidString)", withR2: false)
        let downloader = ServerSongDownloader(downloader: mock, fileManager: ServerSongFileManager(), config: config)

        try await TestSetup.withTestSetup {
            let container = TestContainer.shared.container
            let brokenChart = chart("easy", label: "Easy", level: 7, file: "broken.dtx", songId: "non-shift")
            let serverSong = ServerSong(
                songId: "non-shift", title: "Broken Encoding", artist: "Tester", bpm: 123.0,
                charts: [brokenChart], isDownloaded: false
            )

            let result = await downloader.downloadAndImportSong(serverSong, container: container)
            #expect(result.failureReason != nil)

            // Song must NOT be persisted when all charts fail.
            let verificationContext = ModelContext(container)
            let songs = try verificationContext.fetch(FetchDescriptor<Song>())
            let importedSong = songs.first { $0.title == "Broken Encoding" && $0.artist == "Tester" }
            #expect(importedSong == nil)
        }
    }

    @Test("downloadAndImportSong imports valid charts when some charts fail")
    func testDownloadAndImportSongSucceedsWithPartialChartFailure() async throws {
        let mock = MockFileDownloader()
        let dtx = dtxData("#TITLE: Partial\n#ARTIST: Tester\n#BPM: 150\n#DLEVEL: 50\n#03113: 01000000")
        mock.responses["\(r2Base)/partial-fail/good.dtx"] = dtx
        // broken.dtx returns non-decodable bytes
        mock.responses["\(r2Base)/partial-fail/broken.dtx"] = Data([0xFF, 0xFF, 0xFF])
        let config = makeConfig("ServerSongDownloaderTests.partial.\(UUID().uuidString)", withR2: false)
        let downloader = ServerSongDownloader(downloader: mock, fileManager: ServerSongFileManager(), config: config)

        try await TestSetup.withTestSetup {
            let container = TestContainer.shared.container
            let goodChart = chart("easy", label: "Easy", level: 10, file: "good.dtx", songId: "partial-fail")
            let brokenChart = chart("hard", label: "Hard", level: 30, file: "broken.dtx", songId: "partial-fail")
            let serverSong = ServerSong(
                songId: "partial-fail", title: "Partial", artist: "Tester", bpm: 150.0,
                charts: [goodChart, brokenChart], isDownloaded: false
            )

            let result = await downloader.downloadAndImportSong(serverSong, container: container)
            #expect(result == .imported(
                chartWarnings: ["The Hard chart (Hard) could not be imported."], missingAudio: []
            ))

            // The valid chart should be persisted; the broken chart should be skipped.
            let verificationContext = ModelContext(container)
            let allCharts = try verificationContext.fetch(FetchDescriptor<Chart>())
            let importedCharts = allCharts.filter { $0.song?.title == "Partial" }
            #expect(importedCharts.count == 1)
            #expect(importedCharts.contains { $0.difficulty == .easy })

            let allSongs = try verificationContext.fetch(FetchDescriptor<Song>())
            let importedSong = allSongs.first { $0.title == "Partial" && $0.artist == "Tester" }
            #expect(importedSong != nil)
        }
    }

    @Test("downloadAndImportSong fails when all charts fail with multiple charts")
    func testDownloadAndImportSongFailsWhenAllChartsFail() async throws {
        let mock = MockFileDownloader()
        mock.responses["\(r2Base)/all-bad/bad1.dtx"] = Data([0xFF, 0xFF, 0xFF])
        mock.responses["\(r2Base)/all-bad/bad2.dtx"] = Data([0xFE, 0xFE, 0xFE])
        let config = makeConfig("ServerSongDownloaderTests.allbad.\(UUID().uuidString)", withR2: false)
        let downloader = ServerSongDownloader(downloader: mock, fileManager: ServerSongFileManager(), config: config)

        try await TestSetup.withTestSetup {
            let container = TestContainer.shared.container
            let brokenChart1 = chart("easy", label: "Easy", level: 10, file: "bad1.dtx", songId: "all-bad")
            let brokenChart2 = chart("hard", label: "Hard", level: 30, file: "bad2.dtx", songId: "all-bad")
            let serverSong = ServerSong(
                songId: "all-bad", title: "All Bad", artist: "Tester", bpm: 130.0,
                charts: [brokenChart1, brokenChart2], isDownloaded: false
            )

            let result = await downloader.downloadAndImportSong(serverSong, container: container)
            #expect(result.failureReason != nil)

            // Song must NOT be persisted when all charts fail.
            let verificationContext = ModelContext(container)
            let songs = try verificationContext.fetch(FetchDescriptor<Song>())
            let importedSong = songs.first { $0.title == "All Bad" && $0.artist == "Tester" }
            #expect(importedSong == nil)
        }
    }

    @Test("downloadAndImportSong uses canonical one-measure duration for charts with no notes")
    func testDownloadAndImportSongUsesEmptyNotesCanonicalDuration() async throws {
        let mock = MockFileDownloader()
        mock.responses["\(r2Base)/empty-notes/empty.dtx"] =
            dtxData("#TITLE: Empty Notes\n#ARTIST: Tester\n#BPM: 120\n#DLEVEL: 12")
        let config = makeConfig("ServerSongDownloaderTests.empty.\(UUID().uuidString)", withR2: false)
        let downloader = ServerSongDownloader(downloader: mock, fileManager: ServerSongFileManager(), config: config)

        try await TestSetup.withTestSetup {
            let container = TestContainer.shared.container
            let emptyChart = chart("easy", label: "Easy", level: 12, file: "empty.dtx", songId: "empty-notes")
            let serverSong = ServerSong(
                songId: "empty-notes", title: "Empty Notes", artist: "Tester", bpm: 120.0,
                charts: [emptyChart], isDownloaded: false
            )

            let result = await downloader.downloadAndImportSong(serverSong, container: container)
            #expect(result == .imported(chartWarnings: [], missingAudio: []))

            let verificationContext = ModelContext(container)
            let songs = try verificationContext.fetch(FetchDescriptor<Song>())
            let importedSong = songs.first { $0.title == "Empty Notes" && $0.artist == "Tester" }
            #expect(importedSong != nil)
            #expect(importedSong?.duration == "0:02")
        }
    }

    @Test("downloadAndImportSong rejects duplicate by serverSongId even with different title")
    func testDuplicateDetectionByServerSongId() async throws {
        let mock = MockFileDownloader()
        let config = makeConfig("ServerSongDownloaderTests.dupId.\(UUID().uuidString)", withR2: false)
        let downloader = ServerSongDownloader(downloader: mock, fileManager: ServerSongFileManager(), config: config)

        try await TestSetup.withTestSetup {
            let container = TestContainer.shared.container
            let context = TestContainer.shared.context

            // Pre-existing song with serverSongId "dup-test" but different title
            let existing = Song(
                title: "Original Title",
                artist: "Original Artist",
                bpm: 120.0,
                duration: "3:00",
                genre: "DTX Import",
                isServerImported: true,
                serverSongId: "dup-test"
            )
            context.insert(existing)
            try context.save()

            // Attempt to import a different server song with same serverSongId
            let serverSong = ServerSong(
                songId: "dup-test",
                title: "Different Title",
                artist: "Different Artist",
                bpm: 140.0,
                charts: [],
                isDownloaded: false
            )

            let result = await downloader.downloadAndImportSong(serverSong, container: container)
            #expect(result == .alreadyExists)
        }
    }

    @Test("downloadAndImportSong preserves server durationSeconds over chart-based estimate")
    func testPreservesServerDurationWhenAvailable() async throws {
        let mock = MockFileDownloader()
        // DTX with a note that would produce a chart-based estimate different from server duration
        let dtx = dtxData("#TITLE: Duration Test\n#ARTIST: Tester\n#BPM: 120\n#DLEVEL: 50\n#03113: 01000000")
        mock.responses["\(r2Base)/dur-test/chart.dtx"] = dtx
        let config = makeConfig("ServerSongDownloaderTests.dur.\(UUID().uuidString)", withR2: false)
        let downloader = ServerSongDownloader(downloader: mock, fileManager: ServerSongFileManager(), config: config)

        try await TestSetup.withTestSetup {
            let container = TestContainer.shared.container
            let serverChart = chart("easy", label: "Easy", level: 10, file: "chart.dtx", songId: "dur-test")
            // Server reports 210 seconds (3:30); chart-based estimate would differ
            let serverSong = ServerSong(
                songId: "dur-test",
                title: "Duration Test",
                artist: "Tester",
                bpm: 120.0,
                durationSeconds: 210,
                charts: [serverChart],
                isDownloaded: false
            )

            let result = await downloader.downloadAndImportSong(serverSong, container: container)
            #expect(result == .imported(chartWarnings: [], missingAudio: []))

            let verificationContext = ModelContext(container)
            let songs = try verificationContext.fetch(FetchDescriptor<Song>())
            let importedSong = songs.first { $0.title == "Duration Test" && $0.artist == "Tester" }
            #expect(importedSong != nil)
            // Must use server's 210s (3:30), not the chart-based estimate
            #expect(importedSong?.duration == "3:30")
        }
    }

    @Test("downloadAndImportSong falls back to chart-based duration when server has none")
    func testFallsBackToChartDurationWhenServerHasNone() async throws {
        let mock = MockFileDownloader()
        let dtx = dtxData("#TITLE: No Dur\n#ARTIST: Tester\n#BPM: 120\n#DLEVEL: 50\n#03113: 01000000")
        mock.responses["\(r2Base)/no-dur/chart.dtx"] = dtx
        let config = makeConfig("ServerSongDownloaderTests.nodur.\(UUID().uuidString)", withR2: false)
        let downloader = ServerSongDownloader(downloader: mock, fileManager: ServerSongFileManager(), config: config)

        try await TestSetup.withTestSetup {
            let container = TestContainer.shared.container
            let serverChart = chart("easy", label: "Easy", level: 10, file: "chart.dtx", songId: "no-dur")
            // No durationSeconds from server
            let serverSong = ServerSong(
                songId: "no-dur",
                title: "No Dur",
                artist: "Tester",
                bpm: 120.0,
                charts: [serverChart],
                isDownloaded: false
            )

            let result = await downloader.downloadAndImportSong(serverSong, container: container)
            #expect(result == .imported(chartWarnings: [], missingAudio: []))

            let verificationContext = ModelContext(container)
            let songs = try verificationContext.fetch(FetchDescriptor<Song>())
            let importedSong = songs.first { $0.title == "No Dur" && $0.artist == "Tester" }
            #expect(importedSong != nil)
            // Should use chart-based estimate, not "3:30" default from createSong
            // Exact value depends on parsed measure numbers from DTX content
            #expect(importedSong?.duration != "3:30")
        }
    }

    @Test("downloadAndImportSong gives descriptive error for empty fileURL")
    func testEmptyFileURLGivesDescriptiveError() async throws {
        let config = makeConfig("ServerSongDownloaderTests.emptyurl.\(UUID().uuidString)", withR2: false)
        let downloader = ServerSongDownloader(
            downloader: MockFileDownloader(),
            fileManager: ServerSongFileManager(),
            config: config
        )

        try await TestSetup.withTestSetup {
            let container = TestContainer.shared.container
            let emptyURLChart = ServerChart(
                difficulty: "easy", difficultyLabel: "Easy", level: 10,
                filename: "empty.dtx", size: 100,
                fileURL: "", fileEncoding: "SHIFT_JIS"
            )
            let serverSong = ServerSong(
                songId: "empty-url", title: "Empty URL", artist: "Tester", bpm: 120.0,
                charts: [emptyURLChart], isDownloaded: false
            )

            let result = await downloader.downloadAndImportSong(serverSong, container: container)
            // Empty fileURL causes chartFailure since the single chart can't be processed.
            // The error message includes the filename.
            #expect(result.failureReason?.contains("empty.dtx") == true,
                    "Error must reference the chart filename, got: \(result)")
        }
    }

    @Test("downloadAndImportSong allows distinct server songs with same title/artist")
    func testAllowsDistinctServerSongsWithSameTitleArtist() async throws {
        let mock = MockFileDownloader()
        let dtx = dtxData("#TITLE: Same Name\n#ARTIST: Same Artist\n#BPM: 120\n#DLEVEL: 50\n#03113: 01000000")
        mock.responses["\(r2Base)/server-song-a/chart.dtx"] = dtx
        mock.responses["\(r2Base)/server-song-b/chart.dtx"] = dtx
        let config = makeConfig("ServerSongDownloaderTests.diffta.\(UUID().uuidString)", withR2: false)
        let downloader = ServerSongDownloader(downloader: mock, fileManager: ServerSongFileManager(), config: config)

        try await TestSetup.withTestSetup {
            let container = TestContainer.shared.container
            let context = TestContainer.shared.context

            // Insert first server song with serverSongId "server-song-a"
            let existing = Song(
                title: "Same Name",
                artist: "Same Artist",
                bpm: 120.0,
                duration: "3:00",
                genre: "DTX Import",
                isServerImported: true,
                serverSongId: "server-song-a"
            )
            context.insert(existing)
            try context.save()

            // Import a second distinct server song with same title/artist but different serverSongId
            let serverChart = chart("easy", label: "Easy", level: 10, file: "chart.dtx", songId: "server-song-b")
            let serverSong = ServerSong(
                songId: "server-song-b",
                title: "Same Name",
                artist: "Same Artist",
                bpm: 140.0,
                charts: [serverChart],
                isDownloaded: false
            )

            let result = await downloader.downloadAndImportSong(serverSong, container: container)
            #expect(
                result == .imported(chartWarnings: [], missingAudio: []),
                "A distinct server song with a different serverSongId should be importable"
            )

            let verificationContext = ModelContext(container)
            let songs = try verificationContext.fetch(FetchDescriptor<Song>())
            let matchingSongs = songs.filter { $0.title == "Same Name" && $0.artist == "Same Artist" }
            #expect(matchingSongs.count == 2, "Both songs should exist in database")
        }
    }

    @Test("downloadAndImportSong allows current server ID when same-title local song has no server ID")
    func testAllowsImportWhenSameTitleArtistSongHasNoServerID() async throws {
        let mock = MockFileDownloader()
        let config = makeConfig("ServerSongDownloaderTests.currentid.\(UUID().uuidString)", withR2: false)
        let downloader = ServerSongDownloader(downloader: mock, fileManager: ServerSongFileManager(), config: config)

        try await TestSetup.withTestSetup {
            let container = TestContainer.shared.container
            let context = TestContainer.shared.context

            // Insert a local song with no serverSongId.
            let localSong = Song(
                title: "Legacy Song",
                artist: "Legacy Artist",
                bpm: 100.0,
                duration: "2:30",
                genre: "Rock",
                isServerImported: false,
                serverSongId: nil
            )
            context.insert(localSong)
            try context.save()

            // Import a current-format server song with the same title/artist but a server ID.
            let serverSong = ServerSong(
                songId: "current-server-id",
                title: "Legacy Song",
                artist: "Legacy Artist",
                bpm: 110.0,
                charts: [],
                isDownloaded: false
            )

            let result = await downloader.downloadAndImportSong(serverSong, container: container)
            #expect(
                result == .imported(chartWarnings: [], missingAudio: []),
                "A same-title/artist local row without serverSongId must not block import"
            )

            let verificationContext = ModelContext(container)
            let songs = try verificationContext.fetch(FetchDescriptor<Song>())
            #expect(songs.contains { $0.serverSongId == "current-server-id" })
        }
    }

    @Test("The warning names the chart that failed when another shares its level",
          arguments: [("REAL", "REAL"), ("", "real.dtx")])
    func testFailedChartIsNamed(label: String, name: String) async throws {
        let mock = MockFileDownloader()
        // Only MASTER is served; the other Expert chart fails to download.
        mock.responses["\(r2Base)/two-experts/master.dtx"] =
            dtxData("#TITLE: Two\n#ARTIST: Tester\n#BPM: 150\n#DLEVEL: 80\n#03113: 01000000")
        let config = makeConfig("ServerSongDownloaderTests.experts.\(UUID().uuidString)", withR2: false)
        let downloader = ServerSongDownloader(downloader: mock, fileManager: ServerSongFileManager(), config: config)

        try await TestSetup.withTestSetup {
            let serverSong = ServerSong(
                songId: "two-experts", title: "Two Experts", artist: "Tester", bpm: 150.0,
                charts: [
                    chart("expert", label: "MASTER", level: 80, file: "master.dtx", songId: "two-experts"),
                    chart("expert", label: label, level: 90, file: "real.dtx", songId: "two-experts")
                ]
            )

            let result = await downloader.downloadAndImportSong(serverSong, container: TestContainer.shared.container)

            #expect(result == .imported(
                chartWarnings: ["The Expert chart (\(name)) could not be imported."], missingAudio: []
            ))
        }
    }

    // MARK: - Progress

    @Test("Download progress climbs to 100 and ticks each part as it is saved")
    func testDownloadFeedsProgress() async throws {
        let mock = SteppingDownloader()
        let dtx = dtxData("#TITLE: Steps\n#ARTIST: Tester\n#BPM: 120\n#DLEVEL: 50\n#03113: 01000000")
        mock.responses = ["chart.dtx": dtx, "bgm.m4a": Data(count: 3_000), "preview.mp3": Data(count: 1_000)]
        let config = makeConfig("ServerSongDownloaderTests.steps.\(UUID().uuidString)", withR2: true)
        let downloader = ServerSongDownloader(
            downloader: mock, fileManager: MockServerSongFileManager(), config: config
        )

        try await TestSetup.withTestSetup {
            let serverSong = ServerSong(
                songId: "steps", title: "Steps", artist: "Tester", bpm: 120.0,
                charts: [ServerChart(
                    difficulty: "easy", difficultyLabel: "Easy", level: 10, filename: "chart.dtx",
                    size: dtx.count, fileURL: "\(r2Base)/steps/chart.dtx"
                )],
                hasBGM: true, hasPreview: true, bgmSize: 3_000, previewSize: 1_000
            )
            let progress = SongDownloadProgress()
            var states: [SongDownloadProgress.State] = []
            let subscription = progress.$state.dropFirst().sink { states.append($0) }
            defer { subscription.cancel() }
            var stateBeforeBGM: SongDownloadProgress.State?
            mock.willDeliver = { name in
                if name == "bgm.m4a" { stateBeforeBGM = progress.state }
            }

            _ = await downloader.downloadAndImportSong(
                serverSong, container: TestContainer.shared.container, progress: progress
            )

            let percentages = states.map(\.percentage)
            #expect(percentages == percentages.sorted(), "Never falls: \(percentages)")
            #expect(percentages.last == 100)
            #expect(percentages.contains { $0 > 20 && $0 < 60 }, "Bytes inside a file count: \(percentages)")
            #expect(progress.state.parts == [.charts, .bgm, .preview])
            #expect(progress.state.finishedParts == [.charts, .bgm, .preview])
            #expect(stateBeforeBGM?.finishedParts == [.charts], "Charts tick before the BGM's first byte")
            let chartShare = Double(dtx.count) / Double(dtx.count + 4_000)
            #expect(stateBeforeBGM?.percentage == ToyboxProgressMath.percentage(chartShare))
        }
    }

    // MARK: - Audio download failure / no-R2 skip

    @Test("download continues successfully when audio download fails")
    func testAudioDownloadFailureIsNonFatal() async throws {
        final class SelectiveFailDownloader: FileDownloading, @unchecked Sendable {
            let dtxData: Data
            init(dtxData: Data) { self.dtxData = dtxData }
            func downloadData(
                from url: URL, onBytesReceived: @escaping @Sendable (Int64) -> Void
            ) async throws -> Data {
                if url.absoluteString.hasSuffix(".dtx") { return dtxData }
                throw URLError(.fileDoesNotExist)
            }
        }

        let fileManager = MockServerSongFileManager()
        let config = makeConfig("ServerSongDownloaderTests.audio-fail.\(UUID().uuidString)", withR2: true)
        let dtx = dtxData("#TITLE: Audio Fail\n#ARTIST: Tester\n#BPM: 120\n#DLEVEL: 50\n#03113: 01000000")
        let downloader = ServerSongDownloader(
            downloader: SelectiveFailDownloader(dtxData: dtx), fileManager: fileManager, config: config
        )

        try await TestSetup.withTestSetup {
            let container = TestContainer.shared.container
            let serverSong = ServerSong(
                songId: "audio-fail", title: "Audio Fail", artist: "Tester", bpm: 120.0,
                charts: [chart("easy", label: "Easy", level: 10, file: "chart.dtx", songId: "audio-fail")],
                isDownloaded: false, hasBGM: true, hasPreview: true
            )

            let progress = SongDownloadProgress()
            let result = await downloader.downloadAndImportSong(
                serverSong, container: container, progress: progress
            )
            #expect(
                result == .imported(chartWarnings: [], missingAudio: [.bgm, .preview]),
                "Import should succeed even when audio download fails, and name what is missing"
            )
            #expect(fileManager.savedBGMData.isEmpty, "BGM must not be saved when download fails")
            #expect(fileManager.savedPreviewData.isEmpty, "Preview must not be saved when download fails")
            #expect(progress.state.percentage == 100)
            #expect(progress.state.finishedParts == [.charts], "A part that failed never ticks")
        }
    }

    @Test("downloadOptionalFiles skips audio when R2 is not configured even with audio flags")
    func testNoR2SkipsAudioDownload() async throws {
        final class StubDownloader: FileDownloading, @unchecked Sendable {
            let dtx: Data
            init(dtx: Data) { self.dtx = dtx }
            func downloadData(
                from url: URL, onBytesReceived: @escaping @Sendable (Int64) -> Void
            ) async throws -> Data { dtx }
        }

        let fileManager = MockServerSongFileManager()
        // Empty EndpointDefaults so a bundled ServerEndpoints.env cannot supply an
        // R2 base and turn this into a with-R2 run.
        let (defaults, _) = TestUserDefaults.makeIsolated(
            suiteName: "ServerSongDownloaderTests.no-r2.\(UUID().uuidString)"
        )
        let config = ServerConfig(userDefaults: defaults, endpointDefaults: EndpointDefaults())
        let dtx = dtxData("#TITLE: No R2\n#ARTIST: Tester\n#BPM: 120\n#DLEVEL: 50\n#03113: 01000000")
        let downloader = ServerSongDownloader(
            downloader: StubDownloader(dtx: dtx), fileManager: fileManager, config: config
        )

        try await TestSetup.withTestSetup {
            let container = TestContainer.shared.container
            let serverSong = ServerSong(
                songId: "no-r2", title: "No R2", artist: "Tester", bpm: 120.0,
                charts: [chart("easy", label: "Easy", level: 10, file: "chart.dtx", songId: "no-r2")],
                isDownloaded: false, hasBGM: true, hasPreview: true
            )

            let progress = SongDownloadProgress()
            let result = await downloader.downloadAndImportSong(
                serverSong, container: container, progress: progress
            )
            #expect(
                result == .imported(chartWarnings: [], missingAudio: []),
                "Audio skipped for want of an audio server is not reported"
            )
            #expect(progress.state.parts == [.charts], "Audio that is not fetched is not listed")
            #expect(progress.state.percentage == 100)
            #expect(fileManager.savedBGMData.isEmpty)
            #expect(fileManager.savedPreviewData.isEmpty)
        }
    }
}

private extension ServerSongDownloadResult {
    var failureReason: String? {
        if case .failed(let reason) = self { return reason }
        return nil
    }
}
