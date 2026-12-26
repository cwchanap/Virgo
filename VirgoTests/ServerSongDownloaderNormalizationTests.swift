//
//  ServerSongDownloaderNormalizationTests.swift
//  VirgoTests
//
//  Caller-side coverage for DTX normalization failure paths exercised through
//  ServerSongDownloader.downloadAndImportSong. Split from ServerSongDownloaderTests
//  to keep that file under SwiftLint size limits.
//

import Testing
import SwiftData
import Foundation
@testable import Virgo

@Suite("ServerSongDownloader Normalization Failure", .serialized)
@MainActor
struct ServerSongDownloaderNormalizationTests {

    private final class MockFileDownloader: FileDownloading, @unchecked Sendable {
        var responses: [String: Data] = [:]
        func downloadData(
            from url: URL, onBytesReceived: @escaping @Sendable (Int64) -> Void
        ) async throws -> Data {
            guard let data = responses[url.absoluteString] else {
                throw URLError(.fileDoesNotExist)
            }
            return data
        }
    }

    private let r2Base = "https://r2.example"

    private func makeConfig(_ name: String) -> ServerConfig {
        let (defaults, _) = TestUserDefaults.makeIsolated(suiteName: name)
        return ServerConfig(userDefaults: defaults)
    }

    @Test("downloadAndImportSong persists fatal source identity when timeline resolution overflows")
    func testPersistsFatalSourceIdentityWhenTimelineResolutionOverflows() async throws {
        let mock = MockFileDownloader()
        // Grid sizes 65 and 64 are coprime; LCM = 4160 > maximumTicksPerMeasure (4096),
        // so sharedTicksPerMeasure returns nil and normalizedRhythmicEvents() yields [].
        let bassChips = "01" + String(repeating: "00", count: 64) // 65 positions
        let snareChips = "01" + String(repeating: "00", count: 63) // 64 positions
        let dtxContent = """
        #TITLE: Overflow Grid
        #ARTIST: Tester
        #BPM: 120
        #DLEVEL: 50
        #00113: \(bassChips)
        #00112: \(snareChips)
        """
        let dtx = dtxContent.data(using: .shiftJIS) ?? Data(dtxContent.utf8)
        mock.responses["\(r2Base)/overflow/chart.dtx"] = dtx
        let config = makeConfig("ServerSongDownloaderNorm.overflow.\(UUID().uuidString)")
        let downloader = ServerSongDownloader(
            downloader: mock,
            fileManager: ServerSongFileManager(),
            config: config
        )

        try await TestSetup.withTestSetup {
            let container = TestContainer.shared.container
            let serverChart = ServerChart(
                difficulty: "easy", difficultyLabel: "Easy", level: 10,
                filename: "chart.dtx", size: 100,
                fileURL: "\(r2Base)/overflow/chart.dtx", fileEncoding: "SHIFT_JIS"
            )
            let serverSong = ServerSong(
                songId: "overflow", title: "Overflow Grid", artist: "Tester", bpm: 120.0,
                charts: [serverChart], isDownloaded: false
            )

            let result = await downloader.downloadAndImportSong(
                serverSong, container: container
            )
            guard case .imported(let warnings, _) = result else {
                Issue.record("Import should not crash when normalization overflows: \(result)")
                return
            }
            #expect(!warnings.isEmpty, "Overflow should surface a soft warning instead of silent success")
            #expect(warnings.joined().contains("chart.dtx"), "Warning should identify the affected chart")

            let verificationContext = ModelContext(container)
            let songs = try verificationContext.fetch(FetchDescriptor<Song>())
            let importedSong = songs.first { $0.title == "Overflow Grid" && $0.artist == "Tester" }
            #expect(importedSong != nil, "Song should still be persisted despite normalization overflow")

            let allCharts = try verificationContext.fetch(FetchDescriptor<Chart>())
            let importedChart = allCharts.first { $0.song?.title == "Overflow Grid" }
            #expect(importedChart != nil, "Chart should be persisted despite normalization overflow")
            let chart = try #require(importedChart)
            guard case let .valid(metadata) = chart.rhythmMetadataState else {
                Issue.record("Expected persisted fatal rhythm metadata")
                return
            }
            #expect(metadata.timingStatus == .fatal)
            #expect(metadata.diagnostics.map(\.code).contains(.resolutionLimitExceeded))
            #expect(chart.notes.count == 2)
            #expect(chart.notes.allSatisfy { $0.sourceLaneID != nil && $0.sourceGridSize != nil })
            #expect(chart.notes.allSatisfy {
                $0.normalizedMeasureIndex == nil
                    && $0.normalizedAbsoluteTick == nil
                    && $0.normalizedTickWithinMeasure == nil
                    && $0.normalizedTicksPerMeasure == nil
            })
        }
    }

    @Test("downloadAndImportSong populates controlEvents when DTX has VIRGO_CONTROL header")
    func testPopulatesControlEventsWithHeader() async throws {
        let mock = MockFileDownloader()
        let dtxContent = """
        #TITLE: Control Download
        #ARTIST: Tester
        #BPM: 120
        #DLEVEL: 50
        #VIRGO_CONTROL: 1
        #00012: 01000000
        #00022: 16000000
        """
        let dtx = dtxContent.data(using: .shiftJIS) ?? Data(dtxContent.utf8)
        mock.responses["\(r2Base)/control/chart.dtx"] = dtx
        let config = makeConfig("ServerSongDownloaderNorm.control.\(UUID().uuidString)")
        let downloader = ServerSongDownloader(
            downloader: mock,
            fileManager: ServerSongFileManager(),
            config: config
        )

        try await TestSetup.withTestSetup {
            let container = TestContainer.shared.container
            let serverChart = ServerChart(
                difficulty: "easy", difficultyLabel: "Easy", level: 10,
                filename: "chart.dtx", size: 100,
                fileURL: "\(r2Base)/control/chart.dtx", fileEncoding: "SHIFT_JIS"
            )
            let serverSong = ServerSong(
                songId: "control-test", title: "Control Download", artist: "Tester", bpm: 120.0,
                charts: [serverChart], isDownloaded: false
            )

            let result = await downloader.downloadAndImportSong(serverSong, container: container)
            #expect(result == .imported(chartWarnings: [], missingAudio: []))

            let verificationContext = ModelContext(container)
            let songs = try verificationContext.fetch(FetchDescriptor<Song>())
            let song = try #require(songs.first)
            let chart = try #require(song.charts.first)
            #expect(song.bgmStartOffsetSeconds == nil)
            #expect(chart.rhythmMetadataData != nil)
            #expect(chart.notes.count == 1)
            #expect(chart.controlEvents.count == 1)
            let control = try #require(chart.controlEvents.first)
            #expect(control.kind == .choke)
            #expect(control.targetLaneID == "16")
            #expect(control.normalizedMeasureIndex == 0)
            #expect(control.normalizedAbsoluteTick == 0)
            #expect(control.normalizedTickWithinMeasure == 0)
            #expect(control.normalizedTicksPerMeasure == 4)
        }
    }
}
