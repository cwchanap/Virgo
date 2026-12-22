import SheetMusicCore

/// A score the app can play and judge. Times are in seconds from the start, with the repeats played out.
public struct PlayableScore: Sendable, Equatable {
    /// Every note in time order, grace notes included.
    public let notes: [PlayableNote]
    /// The bars in playing order: a repeated bar is here twice.
    public let bars: [PlayedBar]
    /// In playing order. The first is at time zero.
    public let tempoChanges: [PianoTempoChange]
    /// The end of the last played bar, in seconds.
    public let length: Double
    /// Whether the part has two staves, so the two hands can be practised apart.
    public let hasTwoStaves: Bool

    /// The notes the player is judged on, for both hands or for one. A key both hands share is in each.
    public func judgedNotes(for hand: PianoHand? = nil) -> [PlayableNote] {
        notes.filter { note in note.isJudged && (hand.map(note.hands.contains) ?? true) }
    }
}

public enum PianoHand: Sendable, Hashable, CaseIterable {
    case right
    case left
}

/// One key to press at one moment. A repeat plays the same printed note twice, as two of these.
public struct PlayableNote: Sendable, Equatable, Identifiable {
    public let id: Int
    /// MIDI key number, as it sounds.
    public let pitch: UInt8
    public let start: Double
    /// The hands of the staves it is printed on. Empty when the part has one staff.
    public let hands: Set<PianoHand>
    /// Grace notes are listed but not judged.
    public let isJudged: Bool
    /// The `PlayedBar` it starts in.
    public let barID: Int
    /// Where it is on the sheet: more than one notehead when hands or voices share the key.
    public let printedIDs: [PrintedNoteID]
}

public struct PlayedBar: Sendable, Equatable, Identifiable {
    public let id: Int
    /// The bar on the sheet.
    public let printedID: PrintedBarID
    /// The number printed on the sheet. A short first bar has none.
    public let number: Int?
    public let start: Double
    public let length: Double
    public let timeSignature: PianoTimeSignature
    /// When each beat starts. A beat is the lower number of the time signature.
    public let beatTimes: [Double]
}

public struct PianoTimeSignature: Sendable, Hashable {
    public let beats: Int
    public let noteValue: Int
}

public struct PianoTempoChange: Sendable, Equatable {
    public let time: Double
    public let quarterNotesPerMinute: Double
    /// The marking as written: the note it counts in, and how many of those a minute.
    public let beatUnit: PianoBeatUnit
    public let beatsPerMinute: Double

    public init(time: Double, quarterNotesPerMinute: Double, beatUnit: PianoBeatUnit, beatsPerMinute: Double) {
        self.time = time
        self.quarterNotesPerMinute = quarterNotesPerMinute
        self.beatUnit = beatUnit
        self.beatsPerMinute = beatsPerMinute
    }
}

public struct PianoBeatUnit: Sendable, Equatable {
    /// 2 for a half note, 4 for a quarter, 8 for an eighth.
    public let noteValue: Int
    public let dots: Int

    public init(noteValue: Int, dots: Int) {
        self.noteValue = noteValue
        self.dots = dots
    }
}

/// A notehead on the sheet.
public struct PrintedNoteID: Sendable, Hashable {
    enum Source: Sendable, Hashable {
        case note(NoteID)
        case grace(GraceNoteID)
    }

    let source: Source
}

/// A bar on the sheet.
public struct PrintedBarID: Sendable, Hashable {
    /// Counts every bar of the sheet from 0, numbered or not.
    public let index: Int
}
