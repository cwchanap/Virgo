import Foundation
import SwiftData

/// Errors that can occur during server song import.
enum ServerSongImportError: LocalizedError {
    case invalidChartURL(String)
    case decodeFailed(String)
    case chartFailure(reason: String)

    var errorDescription: String? {
        switch self {
        case .invalidChartURL(let url):
            return "Invalid chart URL: \(url)"
        case .decodeFailed(let filename):
            return "Failed to decode chart file: \(filename)"
        case .chartFailure(let reason):
            return "Chart import failed: \(reason)"
        }
    }
}

/// How a server song's download ended.
enum ServerSongDownloadResult: Equatable {
    /// Saved. What could not be brought over is named: skipped charts and missing audio.
    case imported(chartWarnings: [String], missingAudio: [SongDownloadProgress.Part])
    case alreadyExists
    case failed(reason: String)
}

/// Downloads and imports a server song's charts and optional audio.
class ServerSongDownloader {
    private let downloader: FileDownloading
    private let fileManager: ServerSongFileManager
    private let config: ServerConfig

    init(
        downloader: FileDownloading = DTXAPIClient(),
        fileManager: ServerSongFileManager = ServerSongFileManager(),
        config: ServerConfig = ServerConfig()
    ) {
        self.downloader = downloader
        self.fileManager = fileManager
        self.config = config
    }

    @MainActor
    func downloadAndImportSong(
        _ serverSong: ServerSong, container: ModelContainer, progress: SongDownloadProgress? = nil
    ) async -> ServerSongDownloadResult {
        // Extract all needed data from serverSong BEFORE creating a new context
        // to avoid cross-context SwiftData relationship access.
        let snapshot = ServerSongSnapshot(from: serverSong)

        let context = ModelContext(container)
        var savedFilePaths: [String] = []
        do {
            if try songAlreadyExists(snapshot: snapshot, in: context) {
                return .alreadyExists
            }
            let song = createSong(from: snapshot)
            let audio = audioFiles(for: snapshot)
            progress?.plan(
                snapshot.charts.map { (.charts, $0.size) } + audio.map { ($0.part, $0.size) }
            )
            let chartWarnings = try await processCharts(for: song, from: snapshot, in: context, progress: progress)
            let missingAudio = await downloadAudio(audio, for: song, snapshot: snapshot, progress: progress)
            // Track saved file paths so we can clean them up if the database save fails
            if let bgmPath = song.bgmFilePath { savedFilePaths.append(bgmPath) }
            if let previewPath = song.previewFilePath { savedFilePaths.append(previewPath) }
            context.insert(song)
            try context.save()
            return .imported(chartWarnings: chartWarnings, missingAudio: missingAudio)
        } catch {
            context.rollback()
            // Delete any audio files that were written before the database save failed
            for path in savedFilePaths {
                fileManager.deleteFile(at: path, label: "audio")
            }
            return .failed(reason: "Import failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Decoding (testable)

    static func decode(_ data: Data, encoding: String) -> String? {
        let enc: String.Encoding = (encoding == "UTF_8") ? .utf8 : .shiftJIS
        if let decoded = String(data: data, encoding: enc) { return decoded }
        Logger.warning("Primary decode (\(encoding)) failed; trying UTF-8 fallback")
        return String(data: data, encoding: .utf8)
    }

    // MARK: - Private

    @MainActor
    private func songAlreadyExists(snapshot: ServerSongSnapshot, in context: ModelContext) throws -> Bool {
        let songId = snapshot.songId
        let predicate = #Predicate<Song> { song in
            song.serverSongId == songId
        }
        return !(try context.fetch(FetchDescriptor<Song>(predicate: predicate))).isEmpty
    }

    private func createSong(from snapshot: ServerSongSnapshot) -> Song {
        Song(
            title: snapshot.title,
            artist: snapshot.artist,
            bpm: snapshot.bpm,
            duration: snapshot.durationSeconds.map(Self.formatDuration) ?? "3:30",
            genre: snapshot.genre ?? "DTX Import",
            timeSignature: .fourFour,
            isServerImported: true,
            serverSongId: snapshot.songId
        )
    }

    @MainActor
    private func processCharts(
        for song: Song,
        from snapshot: ServerSongSnapshot,
        in context: ModelContext,
        progress: SongDownloadProgress?
    ) async throws -> [String] {
        var successCount = 0
        var failedCharts: [String] = []
        var warnings: [String] = []
        let serverDuration = snapshot.durationSeconds
        for (index, chartSnapshot) in snapshot.charts.enumerated() {
            // A chart's index is its file index: the charts are planned first.
            defer { progress?.end(file: index) }
            do {
                if let warning = try await processChart(
                    chartSnapshot,
                    for: song,
                    in: context,
                    serverDurationSeconds: serverDuration,
                    onBytesReceived: Self.report(to: progress, file: index)
                ) {
                    warnings.append(warning)
                }
                successCount += 1
            } catch {
                Logger.warning("Failed to process chart \(chartSnapshot.filename): \(error.localizedDescription)")
                failedCharts.append(chartSnapshot.filename)
                // Two charts can share a level (MASTER and REAL are both Expert), so name this one too.
                let level = Self.appDifficulty(chartSnapshot.difficulty).rawValue
                let name = chartSnapshot.difficultyLabel.isEmpty
                    ? chartSnapshot.filename : chartSnapshot.difficultyLabel
                warnings.append("The \(level) chart (\(name)) could not be imported.")
            }
        }
        if successCount == 0, !snapshot.charts.isEmpty {
            throw ServerSongImportError.chartFailure(
                reason: "All charts failed: \(failedCharts.joined(separator: ", "))"
            )
        }
        if successCount > 0 { progress?.finish(.charts) }
        return warnings
    }

    @MainActor
    private func processChart(
        _ chartSnapshot: ServerChartSnapshot,
        for song: Song,
        in context: ModelContext,
        serverDurationSeconds: Int?,
        onBytesReceived: @escaping @Sendable (Int64) -> Void
    ) async throws -> String? {
        guard !chartSnapshot.fileURL.isEmpty else {
            throw ServerSongImportError.invalidChartURL("(empty fileURL for \(chartSnapshot.filename))")
        }
        guard let url = URL(string: chartSnapshot.fileURL) else {
            throw ServerSongImportError.invalidChartURL(chartSnapshot.fileURL)
        }
        let data = try await downloader.downloadData(from: url, onBytesReceived: onBytesReceived)
        guard let content = Self.decode(data, encoding: chartSnapshot.fileEncoding) else {
            throw ServerSongImportError.decodeFailed(chartSnapshot.filename)
        }
        let chartData = try DTXFileParser.parseChartMetadata(from: content)
        let projection = try chartData.persistenceProjection()
        if song.charts.isEmpty {
            if chartData.bpm.isFinite && chartData.bpm > 0 { song.bpm = chartData.bpm }
            if serverDurationSeconds == nil,
               let duration = projection.timeline?.endSeconds(bpm: chartData.bpm, speed: 1) {
                song.duration = Self.formatDuration(Int(duration))
            }
        }
        let difficulty = Self.appDifficulty(chartSnapshot.difficulty)
        let chart = Chart(
            difficulty: difficulty,
            level: chartSnapshot.level,
            timeSignature: projection.timeSignature,
            song: song
        )
        try chart.setRhythmMetadata(projection.chartMetadata)
        let parsedNotes = projection.notes.map { $0.makeNote(for: chart) }
        // Set each relationship once: appending one at a time grows with the square of the count.
        chart.notes = parsedNotes
        let parsedControls = projection.controls.map { $0.makeControl(for: chart) }
        parsedControls.forEach { context.insert($0) }
        chart.controlEvents = parsedControls
        chart.bumpTimingRevision()
        context.insert(chart)
        if let warning = projection.warning {
            return "Chart \(chartSnapshot.filename): \(warning.message)"
        }
        if chartData.hasPlayableChips, parsedNotes.isEmpty {
            return "Chart \(chartSnapshot.filename) imported with no playable notes (normalization failed)."
        }
        return nil
    }

    /// The audio that will be fetched: what the song has, when an audio server is configured.
    private func audioFiles(for snapshot: ServerSongSnapshot) -> [AudioFile] {
        guard let base = config.r2BaseURL else {
            Logger.database("No R2 base URL configured; skipping audio for \(snapshot.title)")
            return []
        }
        var files: [AudioFile] = []
        if snapshot.hasBGM {
            let url = SimfileMapper.bgmURL(base: base, songId: snapshot.songId)
            files.append(AudioFile(part: .bgm, url: url, size: snapshot.bgmSize))
        }
        if snapshot.hasPreview {
            let url = SimfileMapper.previewURL(base: base, songId: snapshot.songId)
            files.append(AudioFile(part: .preview, url: url, size: snapshot.previewSize))
        }
        return files
    }

    /// Audio is optional: a failure is logged and the song is imported without it.
    /// Returns the parts that failed.
    @MainActor
    private func downloadAudio(
        _ files: [AudioFile], for song: Song, snapshot: ServerSongSnapshot, progress: SongDownloadProgress?
    ) async -> [SongDownloadProgress.Part] {
        var missing: [SongDownloadProgress.Part] = []
        for (offset, file) in files.enumerated() {
            let index = snapshot.charts.count + offset
            do {
                let data = try await downloader.downloadData(
                    from: file.url, onBytesReceived: Self.report(to: progress, file: index)
                )
                if file.part == .bgm {
                    song.bgmFilePath = try fileManager.saveBGMFile(data, for: snapshot.songId)
                } else {
                    song.previewFilePath = try fileManager.savePreviewFile(data, for: snapshot.songId)
                }
                progress?.finish(file.part)
            } catch {
                Logger.database("Failed to download \(file.part) for \(song.title): \(error.localizedDescription)")
                missing.append(file.part)
            }
            progress?.end(file: index)
        }
        return missing
    }

    /// Hands a download's byte counts, reported on any thread, to the main actor.
    private static func report(
        to progress: SongDownloadProgress?, file index: Int
    ) -> @Sendable (Int64) -> Void {
        { bytes in
            Task { @MainActor in progress?.receive(bytes, file: index) }
        }
    }

    private struct AudioFile {
        let part: SongDownloadProgress.Part
        let url: URL
        let size: Int
    }

    /// The level an imported chart gets; the server list shows the same one.
    static func appDifficulty(_ serverDifficulty: String) -> Difficulty {
        Difficulty(rawValue: serverDifficulty.capitalized) ?? .medium
    }

    static func formatDuration(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

// MARK: - Value-type snapshots for cross-context safety

/// Captures all needed data from a `ServerSong` to avoid accessing SwiftData
/// model relationships across different `ModelContext` boundaries.
struct ServerSongSnapshot: Sendable {
    let songId: String
    let title: String
    let artist: String
    let bpm: Double
    let genre: String?
    let durationSeconds: Int?
    let charts: [ServerChartSnapshot]
    let hasBGM: Bool
    let hasPreview: Bool
    let bgmSize: Int
    let previewSize: Int

    @MainActor
    init(from serverSong: ServerSong) {
        self.songId = serverSong.songId
        self.title = serverSong.title
        self.artist = serverSong.artist
        self.bpm = serverSong.bpm
        self.genre = serverSong.genre
        self.durationSeconds = serverSong.durationSeconds
        self.charts = serverSong.charts.map { ServerChartSnapshot(from: $0) }
        self.hasBGM = serverSong.hasBGM
        self.hasPreview = serverSong.hasPreview
        self.bgmSize = serverSong.bgmSize
        self.previewSize = serverSong.previewSize
    }
}

/// Captures all needed data from a `ServerChart` for cross-context-safe processing.
struct ServerChartSnapshot: Sendable {
    let difficulty: String
    let difficultyLabel: String
    let level: Int
    let filename: String
    let size: Int
    let fileURL: String
    let fileEncoding: String

    @MainActor
    init(from chart: ServerChart) {
        self.difficulty = chart.difficulty
        self.difficultyLabel = chart.difficultyLabel
        self.level = chart.level
        self.filename = chart.filename
        self.size = chart.size
        self.fileURL = chart.fileURL
        self.fileEncoding = chart.fileEncoding
    }
}
