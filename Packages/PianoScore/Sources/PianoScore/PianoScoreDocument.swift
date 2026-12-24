import Foundation
import SheetMusicCore
import SheetMusicMSCX

/// Why a file was not turned into a score. The app words these for the player.
public enum PianoScoreError: Error, Equatable, Sendable {
    case unsupportedFormat
    case unreadable
    case onlyDrums
    case noNotes
}

/// One piano part read from a MuseScore 3 or 4 file (`.mscz` or `.mscx`).
public struct PianoScoreDocument: Sendable {
    public let title: String?
    public let composer: String?
    public let playable: PlayableScore
    /// The chosen part only, as written. The sheet is drawn from this, so its IDs match `playable`.
    let score: Score

    /// `fileName` decides how `data` is read.
    public init(data: Data, fileName: String) throws(PianoScoreError) {
        let parsed = try Self.parse(data, fileName: fileName)
        // The library reads MuseScore 2 only in part: voices start early, and endings and 8va lines are lost.
        guard parsed.source != .museScore(.v2) else { throw .unsupportedFormat }
        // Without it every bar has no length.
        guard parsed.division > 0 else { throw .unreadable }
        score = try PartChoice.pianoOnly(parsed)
        // Timed from copies of their own, with the tempo marks in bar time.
        let timed = PlayableScoreBuilder.temposInBarTime(try Self.forTiming(parsed, data, fileName))
        playable = PlayableScoreBuilder.build(try PartChoice.pianoOnly(timed), of: timed)
        guard playable.notes.contains(where: \.isJudged) else { throw .noNotes }
        title = Self.text(parsed, metaTag: "workTitle", frameStyle: .title)
        composer = Self.text(parsed, metaTag: "composer", frameStyle: .composer)
    }

    private static func parse(_ data: Data, fileName: String) throws(PianoScoreError) -> Score {
        let parser: (Data) throws -> Score
        switch (fileName as NSString).pathExtension.lowercased() {
        case "mscz": parser = MSCZReader.parse
        case "mscx": parser = MSCXParser.parse
        default: throw .unsupportedFormat
        }
        do {
            return try parser(data)
        } catch let SheetMusicError.malformedScore(fault) where fault.code.hasPrefix("mscx.version") {
            // MuseScore 1, or a newer one the library cannot read: saving it again in MuseScore 3 or 4 works.
            throw .unsupportedFormat
        } catch {
            throw .unreadable
        }
    }

    /// The score to take times from. With a local time signature the tempo marks' jogs are read from the file too.
    private static func forTiming(_ parsed: Score, _ data: Data,
                                  _ fileName: String) throws(PianoScoreError) -> Score {
        guard PlayableScoreBuilder.hasLocalMeter(parsed) else { return parsed }
        do {
            return try TempoJogs.read(data, fileName: fileName) ?? parsed
        } catch {
            throw .unreadable
        }
    }

    /// The file's own tag, else the text of its title block.
    private static func text(_ score: Score, metaTag: String, frameStyle: FrameText.Style) -> String? {
        let tagged = score.metaTags[metaTag] ?? ""
        let text = tagged.isEmpty ? score.titleFrame?.texts.first { $0.style == frameStyle }?.text : tagged
        return text.flatMap { $0.isEmpty ? nil : $0 }
    }
}
