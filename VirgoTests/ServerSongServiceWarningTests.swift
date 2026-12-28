import Testing
import SwiftData
import Foundation
@testable import Virgo

extension ServerSongServiceTests {
    @Test("An import with a chart warning posts a notice that names the song")
    func testDownloadAndImportSongSurfacesWarningOnSuccess() async throws {
        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context
            let downloader = MockServerSongDownloader()
            downloader.result = .imported(
                chartWarnings: ["Chart chart.dtx imported with no playable notes (normalization failed)."],
                missingAudio: []
            )
            let statusManager = MockServerSongStatusManager()
            let service = ServerSongService(downloader: downloader, statusManager: statusManager)
            service.setModelContext(context)

            let serverSong = ServerSong(songId: "download-warn", title: "Warn", artist: "Artist", bpm: 120.0)
            context.insert(serverSong)
            try context.save()

            let success = await service.downloadAndImportSong(serverSong)

            #expect(success)
            #expect(serverSong.isDownloaded == false)
            #expect(service.notices.map(\.title) == ["Warn was downloaded with problems."])
            #expect(service.notices.first?.message ==
                    "Chart chart.dtx imported with no playable notes (normalization failed).")

            service.dismissNotice()
            #expect(service.notices.isEmpty)
            #expect(statusManager.refreshDownloadStatusCalled)
        }
    }

    @Test("Missing BGM and preview are named together")
    func testMissingAudioNotice() async throws {
        try await TestSetup.withTestSetup {
            let downloader = MockServerSongDownloader()
            downloader.result = .imported(chartWarnings: [], missingAudio: [.bgm, .preview])
            let service = ServerSongService(
                downloader: downloader, statusManager: MockServerSongStatusManager()
            )
            service.setModelContext(TestContainer.shared.context)

            _ = await service.downloadAndImportSong(
                ServerSong(songId: "silent", title: "Silent", artist: "Artist", bpm: 120)
            )

            #expect(service.notices.first?.message ==
                    "The BGM and preview are missing. To get them, open the song under Downloaded, "
                    + "choose Delete song… and download it again. Deleting it also erases its scores.")
        }
    }

    @Test("Downloading a song again retires the notice about its last import")
    func testNewDownloadRetiresOldNotice() async throws {
        try await TestSetup.withTestSetup {
            let downloader = MockServerSongDownloader()
            downloader.result = .imported(chartWarnings: [], missingAudio: [.bgm])
            let service = ServerSongService(
                downloader: downloader, statusManager: MockServerSongStatusManager()
            )
            service.setModelContext(TestContainer.shared.context)
            let silent = ServerSong(songId: "silent", title: "Silent", artist: "Artist", bpm: 120)
            _ = await service.downloadAndImportSong(silent)
            _ = await service.downloadAndImportSong(
                ServerSong(songId: "other", title: "Other", artist: "Artist", bpm: 120)
            )

            downloader.result = .imported(chartWarnings: [], missingAudio: [])
            _ = await service.downloadAndImportSong(silent)

            #expect(service.notices.map(\.title) == ["Other was downloaded with problems."])
        }
    }
}
