import SheetMusicCore
import SheetMusicMIDI

/// Turns a one-part score into a `PlayableScore`. It walks the written notes itself, because the library's MIDI
/// output loses the staff a note is printed on and the link back to the drawing.
struct PlayableScoreBuilder {
    private let score: Score
    private let tempoMap: ResolvedTempoMap
    private let clock: NotatedClock
    private let staves: [Staff]
    private let durations: [[Fraction]]
    private let ottavas: [[OttavaRange]]
    private let staffMeters: [[StaffMeter]]
    /// The staves a bar's time signature is read from: the piano's, then every staff of the whole score.
    private let meterStaves: [[StaffMeter]]

    private var notes: [PendingNote] = []
    private var bars: [PlayedBar] = []
    private var tempos: [PianoTempoChange] = []
    private var judged: [Moment: Int] = [:]
    /// The written bar played last.
    private var previous: Int?
    /// The keys tied over the barline into the bar being read, by staff, voice and key.
    private var tied: Set<[Int]> = []
    /// The keys the bar being read leaves tied over its own barline.
    private var tying: Set<[Int]> = []
    /// Where each key held into a later note by a tie from a hidden one started, by staff, voice and key.
    private var heldUnseen: [[Int]: Moment] = [:]
    /// The notes of the bar being read that such a tie lands on, with where it started.
    private var landings: [Landing] = []

    /// The library places a tempo mark at its written moment on the staff it was written on, and counts a bar in bar
    /// time. This is done on the whole file, before choosing a part moves a dropped part's marks to another staff.
    static func temposInBarTime(_ score: Score) -> Score {
        var copy = score
        let meters = score.parts.map { $0.staves.map(Self.meters) }
        for index in copy.systemMeasures.indices {
            copy.systemMeasures.updateValue(at: index) { bar in
                for element in bar.elements.indices {
                    bar.elements.updateValue(at: element) { mark in
                        let written = mark.originalStaff ?? StaffAddress(partIndex: 0, staffIndexInPart: 0)
                        let staff = meters[written.partIndex][written.staffIndexInPart]
                        guard staff.indices.contains(index) else { return }
                        // Only the written values before the mark are squeezed; its jog is in bar time already.
                        let jog = TempoJogs.jog(of: mark.element)
                        let value = mark.position.offset - jog
                        mark.position = MeasurePosition(offset: inBarTime(value, staff[index]) + jog)
                    }
                }
            }
        }
        return copy
    }

    /// `piano` is the part that is played. The `whole` score it came from sets the tempo and the time signature,
    /// which can be written on parts that are left out.
    static func build(_ piano: Score, of whole: Score) -> PlayableScore {
        var builder = PlayableScoreBuilder(piano, of: whole)
        return builder.build()
    }

    private init(_ written: Score, of whole: Score) {
        score = PlaybackCopy.of(written)
        staves = Array(score.parts[0].staves)
        durations = staves.map { $0.measures.effectiveMeasureDurations() }
        ottavas = staves.map(Self.ottavaRanges)
        staffMeters = staves.map(Self.meters)
        meterStaves = staffMeters + whole.parts.flatMap(\.staves).map(Self.meters)
        tempoMap = Self.writtenInBarTime(PlaybackCopy.of(whole)).resolvedTempoMap()
        clock = Self.writtenInBarTime(score).notatedClock(tempoMap: tempoMap)
    }

    /// The library times a bar and places a gradual tempo change by written values, which on a staff with its own
    /// time signature are not the bar's time. For those sums, such a staff is rewritten in the bar's time.
    static func writtenInBarTime(_ score: Score) -> Score {
        var copy = score
        for partIndex in copy.parts.indices {
            copy.parts.updateValue(at: partIndex) { part in
                for index in part.staves.indices {
                    part.staves.updateValue(at: index) { writeInBarTime(&$0) }
                }
            }
        }
        return copy
    }

    private static func writeInBarTime(_ staff: inout Staff) {
        let durations = staff.measures.effectiveMeasureDurations()
        for (bar, meter) in meters(staff).enumerated() where meter.squeeze != StaffMeter.whole {
            staff.measures[bar].actualLength = staff.measures[bar].actualLength ?? inBarTime(durations[bar], meter)
            for voice in staff.measures[bar].voices.indices {
                for element in staff.measures[bar].voices[voice].elements.indices {
                    staff.measures[bar].voices[voice].elements.updateValue(at: element) {
                        guard case var .chord(chord) = $0 else { return }
                        let value = chord.duration.resolved(in: durations[bar]).asFraction
                        chord.duration = .fraction(inBarTime(value, meter))
                        $0 = .chord(chord)
                    }
                }
            }
        }
    }

    private mutating func build() -> PlayableScore {
        var elapsed = 0.0
        for (played, span) in MidiRenderer.playbackUnroll(score: score).spans.enumerated() {
            let measure = span.measureIndex
            let length = barLength(measure).ticks(division: score.division)
            let origin = clock.seconds(measureIndex: measure, tickInMeasure: 0)
            let seconds = { [clock, elapsed] (tick: Int) in
                elapsed + (clock.seconds(measureIndex: measure, tickInMeasure: tick) - origin)
            }
            addTempos(measure: measure, length: length,
                      jumped: previous.map { measure != $0 + 1 } ?? true, seconds: seconds)
            bars.append(PlayedBar(
                id: played,
                printedID: PrintedBarID(index: measure),
                number: score.displayedMeasureNumber(at: measure),
                start: elapsed,
                length: seconds(length) - elapsed,
                timeSignature: meter(of: measure),
                beatTimes: beatTicks(measure: measure, length: length).map(seconds)
            ))
            for staffIndex in staves.indices {
                addNotes(staffIndex: staffIndex, measure: measure, played: played, seconds: seconds)
            }
            endBar()
            elapsed = seconds(length)
            previous = measure
        }
        return PlayableScore(
            notes: numberedNotes(),
            bars: bars,
            tempoChanges: tempos,
            length: elapsed,
            hasTwoStaves: staves.count >= 2
        )
    }

    /// The bar's own length. The library sums the first voice instead, which tuplets can round short.
    /// A written bar length (`len`) is already in the bar's time.
    private func barLength(_ measure: Int) -> Fraction {
        staves[0].measures[measure].actualLength
            ?? Self.inBarTime(durations[0][measure], staffMeters[0][measure])
    }

    private func numberedNotes() -> [PlayableNote] {
        notes
            .sorted { ($0.start, $0.pitch, $0.isJudged ? 1 : 0) < ($1.start, $1.pitch, $1.isJudged ? 1 : 0) }
            .enumerated()
            .map { index, note in
                PlayableNote(id: index, pitch: note.pitch, start: note.start, hands: note.hands,
                             isJudged: note.isJudged, barID: note.barID, printedIDs: note.printedIDs)
            }
    }

    // MARK: - Tempo and beats

    /// The markings inside this bar. After a jump the tempo in force here is listed again.
    private mutating func addTempos(measure: Int, length: Int, jumped: Bool, seconds: (Int) -> Double) {
        let marked = tempoMap.points(inMeasure: measure).filter { $0.tickInMeasure < length }
        if jumped, marked.first?.tickInMeasure != 0 {
            let inForce = tempoMap.point(inForceAtMeasure: measure, tickInMeasure: 0)
            tempos.append(change(inForce, at: seconds(0)))
        }
        tempos += marked.map { change($0, at: seconds($0.tickInMeasure)) }
    }

    /// `nil` is a score without a tempo mark, which plays at 120.
    private func change(_ point: ResolvedTempoMap.Point?, at time: Double) -> PianoTempoChange {
        let perSecond = point?.beatsPerSecond ?? ResolvedTempoMap.defaultBeatsPerSecond
        return PianoTempoChange(
            time: time,
            quarterNotesPerMinute: perSecond * 60,
            beatUnit: PianoBeatUnit(noteValue: point?.beatNote.asFraction.denominator ?? 4, dots: point?.beatDots ?? 0),
            beatsPerMinute: point?.beatsPerMinute ?? perSecond * 60
        )
    }

    private func beatTicks(measure: Int, length: Int) -> [Int] {
        let meter = meter(of: measure)
        let beat = max(1, score.division * 4 / meter.noteValue)
        // A short first bar is the end of a full one, so its beats are counted back from the barline.
        let missing = measure == 0 ? max(0, meter.beats * beat - length) : 0
        return Array(stride(from: (beat - missing % beat) % beat, to: length, by: beat))
    }

    /// The score's time signature for a bar: that of the first staff which does not have a local one.
    private func meter(of measure: Int) -> PianoTimeSignature {
        let meters = meterStaves.compactMap { $0.indices.contains(measure) ? $0[measure] : nil }
        return (meters.first { $0.squeeze == StaffMeter.whole } ?? meters[0]).signature
    }

    /// A note value as a time in the bar. They differ only on a staff with a local time signature. Gaps, `len` and
    /// the ends of lines are stored in the bar's time already.
    private static func inBarTime(_ value: Fraction, _ meter: StaffMeter) -> Fraction {
        Fraction(numerator: value.numerator * meter.squeeze.numerator,
                 denominator: value.denominator * meter.squeeze.denominator)
    }

    private static func meters(_ staff: Staff) -> [StaffMeter] {
        var current = StaffMeter()
        return staff.measures.map { measure in
            for case let .timeSignature(signature) in measure.voices.flatMap(\.elements) {
                current = StaffMeter(signature)
            }
            return current
        }
    }

    // MARK: - Notes

    private mutating func addNotes(staffIndex: Int, measure: Int, played: Int, seconds: (Int) -> Double) {
        let staff = staves[staffIndex]
        let source = Self.sourceBar(measure, in: staff)
        let address = StaffAddress(partIndex: 0, staffIndexInPart: staffIndex)
        // Not so after a jump, or where a bar repeats itself.
        let followsOn = previous.map { source == Self.sourceBar($0, in: staff) + 1 } ?? false
        let barline = Position(measure: 0, offset: barLength(measure))
        for (voiceIndex, voice) in staff.measures[source].voices.enumerated() {
            var offset = Fraction(numerator: 0, denominator: 1)
            for (elementIndex, element) in voice.elements.enumerated() {
                if case let .locationShift(delta) = element { offset += delta }
                guard case let .chord(chord) = element else { continue }
                let length = Self.inBarTime(chord.duration.resolved(in: durations[staffIndex][source]).asFraction,
                                            staffMeters[staffIndex][source])
                defer { offset += length }

                let shift = ottavaShift(staffIndex: staffIndex, at: Position(measure: source, offset: offset))
                func add(_ note: Note, at moment: Fraction, judged: Bool, printed: PrintedNoteID.Source,
                         heldFrom: Moment? = nil) {
                    guard chord.visible, note.visible else { return }
                    // A grace note is drawn on the staff it is written in, also before a chord that crosses over.
                    let printedStaff = if case .grace = printed { staffIndex } else { staffIndex + chord.staffMove }
                    let hands: Set<PianoHand> = staves.count < 2 ? [] : [printedStaff <= 0 ? .right : .left]
                    let pending = PendingNote(
                        pitch: UInt8(clamping: note.pitch + shift),
                        start: seconds(moment.ticks(division: score.division)),
                        hands: hands, isJudged: judged, barID: played,
                        printedIDs: [PrintedNoteID(source: printed)]
                    )
                    if let heldFrom { return landings.append(Landing(start: heldFrom, note: pending, offset: moment)) }
                    addNote(pending, at: moment)
                }

                let endsBar = !(Position(measure: 0, offset: offset + length) < barline)
                let parent = VoiceElementID(staff: address, measureIndex: source, voiceIndex: voiceIndex,
                                            elementIndex: elementIndex)
                for grace in chord.listedGraces(parent: parent, start: offset, end: offset + length) {
                    add(grace.note, at: grace.moment, judged: false, printed: .grace(grace.id))
                }
                for (noteIndex, note) in chord.notes.enumerated() {
                    let start = Moment(barID: played, offset: offset, pitch: UInt8(clamping: note.pitch + shift))
                    let key = [staffIndex, voiceIndex, note.pitch]
                    if note.tieForward != nil, endsBar { tying.insert(key) } else { tying.remove(key) }
                    let (pressed, heldFrom) = press(note, of: chord, key: key, at: start,
                                                    barBreak: !followsOn && offset.numerator == 0)
                    guard pressed else { continue }
                    add(note, at: offset, judged: true, printed: .note(NoteID(
                        staff: address, measureIndex: source, voiceIndex: voiceIndex,
                        elementIndex: elementIndex, noteIndexInChord: noteIndex)), heldFrom: heldFrom)
                }
            }
        }
    }

    /// Whether the player may press a note, and where the hidden tie it lands from started. A tied note counts once,
    /// at its start. A tie from a grace note or a hidden note starts nothing the player is judged on, so there the
    /// note it lands on is the start. A hidden note tied into another voice is not followed. At a break between the
    /// bars played, a tie holds only a key the bar just played left tied over its barline; any other is struck again.
    private mutating func press(_ note: Note, of chord: Chord, key: [Int], at moment: Moment,
                                barBreak: Bool) -> (Bool, Moment?) {
        // The library keeps the tie of only the last of several tied grace notes, so a roll of them counts as a whole.
        let graceNotes = chord.graceNotesBefore.flatMap(\.notes)
        let fromGrace = graceNotes.contains { $0.tieForward != nil } && graceNotes.contains { $0.pitch == note.pitch }
        let continues = note.tieBack != nil && (!barBreak || tied.contains(key))
        // Every note takes the entry, so one whose landing note is never met does not wait for a later tie.
        let waiting = heldUnseen.removeValue(forKey: key)
        let held = continues ? waiting : nil
        guard !continues || fromGrace || held != nil else { return (false, nil) }
        if note.tieForward != nil, !(chord.visible && note.visible) { heldUnseen[key] = held ?? moment }
        return (true, fromGrace ? nil : held)
    }

    /// What is known only once the whole bar is read. A note a hidden tie lands on is judged unless the same hand
    /// has a shown note that started that key with the hidden one.
    private mutating func endBar() {
        // A landing can start the key another one holds, so they are taken in the order they are played.
        for landing in landings.sorted(by: {
            Position(measure: 0, offset: $0.offset) < Position(measure: 0, offset: $1.offset)
        }) where !(judged[landing.start].map { notes[$0].hands.isSuperset(of: landing.note.hands) } ?? false) {
            addNote(landing.note, at: landing.offset)
        }
        landings = []
        // Only a tie over the barline reaches the next bar. Any other was never followed.
        tied = tying
        tying = []
        heldUnseen = heldUnseen.filter { tied.contains($0.key) }
    }

    /// Two judged notes on one key at one moment, decided in exact score time, are one note.
    private mutating func addNote(_ note: PendingNote, at offset: Fraction) {
        guard note.isJudged else { return notes.append(note) }
        let moment = Moment(barID: note.barID, offset: offset, pitch: note.pitch)
        if let index = judged[moment] {
            notes[index].hands.formUnion(note.hands)
            notes[index].printedIDs += note.printedIDs
        } else {
            judged[moment] = notes.count
            notes.append(note)
        }
    }

    /// The bar whose notes a bar plays: a "repeat the last bar" sign points back over its own length.
    private static func sourceBar(_ index: Int, in staff: Staff) -> Int {
        var index = index
        while let back = repeatLength(index, in: staff), back > 0, index >= back {
            index -= back
        }
        return index
    }

    private static func repeatLength(_ index: Int, in staff: Staff) -> Int? {
        // The sign sits in one bar of its group, and `measureRepeatCount` is a bar's place in that group.
        let place = staff.measures[index].measureRepeatCount.map { max(1, $0) }
        let first = max(0, index - ((place ?? 1) - 1))
        let last = place == nil ? index : min(first + 3, staff.measures.count - 1)
        for bar in first ... last {
            for case let .measureRepeat(sign) in staff.measures[bar].voices.flatMap(\.elements) {
                return sign.numMeasures
            }
        }
        return nil
    }

    // MARK: - 8va

    /// Under an 8va line the stored pitch is the written one.
    private func ottavaShift(staffIndex: Int, at position: Position) -> Int {
        ottavas[staffIndex].last { $0.from <= position && position < $0.end }?.semitones ?? 0
    }

    private static func ottavaRanges(_ staff: Staff) -> [OttavaRange] {
        let durations = staff.measures.effectiveMeasureDurations()
        let meters = meters(staff)
        var ranges: [OttavaRange] = []
        for (measure, bar) in staff.measures.enumerated() {
            for voice in bar.voices {
                var offset = Fraction(numerator: 0, denominator: 1)
                for element in voice.elements {
                    switch element {
                    case let .spanner(spanner) where spanner.kind == .ottava:
                        guard let ottava = spanner.ottava else { break }
                        let shift = spanner.nextFractionsOffset ?? Fraction(numerator: 0, denominator: 1)
                        ranges.append(OttavaRange(
                            from: Position(measure: measure, offset: offset),
                            end: Position(measure: measure + spanner.nextMeasuresOffset, offset: offset + shift),
                            semitones: ottava.subtype.semitones
                        ))
                    case let .chord(chord):
                        let value = chord.duration.resolved(in: durations[measure]).asFraction
                        offset += inBarTime(value, meters[measure])
                    case let .locationShift(delta):
                        offset += delta
                    default:
                        break
                    }
                }
            }
        }
        return ranges
    }
}

extension PlayableScoreBuilder {
    /// Whether any staff has its own time signature.
    static func hasLocalMeter(_ score: Score) -> Bool {
        score.parts.flatMap(\.staves).contains { meters($0).contains { $0.squeeze != StaffMeter.whole } }
    }
}

private struct ListedGrace {
    let note: Note
    let moment: Fraction
    let id: GraceNoteID
}

private extension Chord {
    /// The grace notes with when each is listed: those before the chord at its start, those after it at its end.
    func listedGraces(parent: VoiceElementID, start: Fraction, end: Fraction) -> [ListedGrace] {
        let sides = [(GraceNoteID.Side.before, graceNotesBefore, start),
                     (GraceNoteID.Side.after, graceNotesAfter, end)]
        return sides.flatMap { side, chords, moment in
            chords.enumerated().flatMap { graceIndex, grace in
                grace.notes.enumerated().map { noteIndex, note in
                    ListedGrace(note: note, moment: moment, id: GraceNoteID(
                        parent: parent, side: side, graceIndex: graceIndex, noteIndexInGraceChord: noteIndex))
                }
            }
        }
    }
}

/// A staff's time signature, and how much of the bar's time one written moment on that staff takes. A staff can
/// have its own meter (18/16 beside 3/4): MuseScore writes the ratio as `stretchN`/`stretchD`, which the library
/// keeps but does not act on.
private struct StaffMeter {
    static let whole = Fraction(numerator: 1, denominator: 1)

    var signature = PianoTimeSignature(beats: 4, noteValue: 4)
    var squeeze = StaffMeter.whole

    init() {}

    init(_ written: TimeSignature) {
        signature = PianoTimeSignature(beats: written.numerator, noteValue: written.denominator)
        func stretch(_ name: String) -> Int? {
            written.preservedMarkup.first { $0.name == name }.flatMap { Int($0.text) }.flatMap { $0 > 0 ? $0 : nil }
        }
        if let numerator = stretch("stretchN"), let denominator = stretch("stretchD") {
            squeeze = Fraction(numerator: denominator, denominator: numerator)
        }
    }
}

private struct PendingNote {
    let pitch: UInt8
    let start: Double
    var hands: Set<PianoHand>
    let isJudged: Bool
    let barID: Int
    var printedIDs: [PrintedNoteID]
}

private struct Landing {
    let start: Moment
    let note: PendingNote
    let offset: Fraction
}

private struct Moment: Hashable {
    let barID: Int
    let offset: Fraction
    let pitch: UInt8
}

/// A place in the written score: a bar, and a fraction of a whole note into it.
private struct Position: Comparable {
    let measure: Int
    let offset: Fraction

    static func < (lhs: Position, rhs: Position) -> Bool {
        lhs.measure != rhs.measure
            ? lhs.measure < rhs.measure
            : lhs.offset.numerator * rhs.offset.denominator < rhs.offset.numerator * lhs.offset.denominator
    }
}

private struct OttavaRange {
    let from: Position
    let end: Position
    let semitones: Int
}
