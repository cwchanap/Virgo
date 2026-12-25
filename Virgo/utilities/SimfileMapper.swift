import Foundation

/// Pure conversion from catalog DTOs to SwiftData models, plus audio URL helpers.
enum SimfileMapper {
    /// The only BGM filename the server contract guarantees (AAC-in-M4A).
    static let bgmFilename = "bgm.m4a"

    static var bgmPathExtension: String {
        (bgmFilename as NSString).pathExtension
    }

    static func makeServerSong(from dto: SimfileDTO) -> ServerSong {
        let lastComponents = dto.fileKeys.map { ($0 as NSString).lastPathComponent }
        if !lastComponents.contains(Self.bgmFilename),
           let unexpectedBGM = lastComponents.first(where: { $0.hasPrefix("bgm.") }) {
            Logger.warning("Simfile \(dto.id) publishes \(unexpectedBGM); expected \(Self.bgmFilename)")
        }
        let charts = dto.dtxFiles.map { makeServerChart(from: $0) }
        let song = ServerSong(
            songId: dto.id,
            title: dto.title,
            artist: dto.artist,
            bpm: dto.bpm,
            genre: dto.genre,
            durationSeconds: dto.durationSeconds,
            charts: charts,
            isDownloaded: false,
            hasBGM: hasFile(named: Self.bgmFilename, in: dto.fileKeys),
            hasPreview: hasFile(named: "preview.mp3", in: dto.fileKeys),
            bgmSize: size(ofFile: Self.bgmFilename, in: dto.fileSizes),
            previewSize: size(ofFile: "preview.mp3", in: dto.fileSizes)
        )
        song.lastUpdated = parseDate(dto.updatedAt)
        return song
    }

    static func makeServerChart(from dto: DtxFileDTO) -> ServerChart {
        let level = Int(dto.level.rounded())
        let difficulty = DifficultyClassifier.classify(label: dto.label, level: level)
        let filename = Self.filename(from: dto.fileURL) ?? dto.label
        return ServerChart(
            difficulty: difficulty.rawValue.lowercased(),
            difficultyLabel: dto.label,
            level: level,
            filename: filename,
            size: dto.fileSizeBytes,
            fileURL: dto.fileURL,
            fileEncoding: dto.encoding.rawValue
        )
    }

    static func bgmURL(base: URL, songId: String) -> URL {
        base.appendingPathComponent(songId).appendingPathComponent(Self.bgmFilename)
    }

    static func previewURL(base: URL, songId: String) -> URL {
        base.appendingPathComponent(songId).appendingPathComponent("preview.mp3")
    }

    // MARK: - Helpers

    /// Extract the last path component from a URL string (e.g. "ext.dtx" from
    /// "https://r2/song-1/ext.dtx"). Returns nil when the URL is empty or has
    /// no path component, so callers can fall back to the label.
    private static func filename(from fileURL: String) -> String? {
        guard !fileURL.isEmpty else { return nil }
        let last = URL(string: fileURL)?.lastPathComponent
        return (last?.isEmpty == false) ? last : nil
    }

    private static func hasFile(named name: String, in keys: [String]) -> Bool {
        keys.contains { ($0 as NSString).lastPathComponent == name }
    }

    /// Catalog size of that file in bytes; 0 when the catalog does not say.
    private static func size(ofFile name: String, in sizes: [String: Int]) -> Int {
        sizes.first { ($0.key as NSString).lastPathComponent == name }?.value ?? 0
    }

    /// Shared formatter reused across all date parsing to avoid per-call allocation.
    private static let dateFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let dateFormatterNoFractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private static func parseDate(_ iso: String) -> Date {
        if let date = dateFormatter.date(from: iso) { return date }
        if let date = dateFormatterNoFractional.date(from: iso) { return date }
        Logger.warning("Malformed updatedAt date: \(iso); using .distantPast")
        return .distantPast
    }
}
