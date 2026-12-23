import Foundation
import Testing
import PianoScore

@Suite("Rules for notes, bars and tempo")
struct NoteRuleTests {
    private let treble = 72, bass = 48

    private func pitches(_ document: PianoScoreDocument) -> [UInt8] {
        document.playable.judgedNotes().map(\.pitch)
    }

    @Test("A tied note counts once, at its start")
    func tie() throws {
        let start = #"<Spanner type="Tie"><Tie/><next><location><fractions>1/4</fractions></location></next></Spanner>"#
        let end = #"<Spanner type="Tie"><prev><location><fractions>-1/4</fractions></location></prev></Spanner>"#
        let document = try piano([bar(
            "<Chord><durationType>quarter</durationType>\(notehead(treble, extra: start))</Chord>"
                + "<Chord><durationType>quarter</durationType>\(notehead(treble, extra: end))</Chord>"
                + chord(74, duration: "half")
        )])
        #expect(pitches(document) == [72, 74])
        #expect(document.playable.notes[0].start == 0)
    }

    @Test("A key shared by two voices is one note")
    func sharedByVoices() throws {
        let document = try piano(
            [bar(chord(treble, duration: "whole"), chord(treble, duration: "half") + rest("half"))],
            [bar(chord(bass, duration: "whole"))]
        )
        #expect(pitches(document) == [48, 72])
        let shared = try #require(document.playable.notes.last)
        #expect(shared.hands == [.right])
        #expect(shared.printedIDs.count == 2)
    }

    @Test("A key shared by both hands counts once for both and once for each")
    func sharedByHands() throws {
        let document = try piano([bar(chord(60, duration: "whole"))], [bar(chord(60, duration: "whole"))])
        let score = document.playable
        #expect(score.judgedNotes().count == 1)
        #expect(score.judgedNotes()[0].hands == [.right, .left])
        #expect(score.judgedNotes()[0].printedIDs.count == 2)
        #expect(score.judgedNotes(for: .right).count == 1)
        #expect(score.judgedNotes(for: .left).count == 1)
    }

    @Test("The same moment written as a triplet in one hand only is still one note")
    func tripletMoment() throws {
        // Right hand: two triplet-eighth rests' worth, then the key. Left hand: the same key at 1/6 of a whole note.
        let triplet = "<Tuplet><normalNotes>2</normalNotes><actualNotes>3</actualNotes>"
            + "<baseNote>eighth</baseNote></Tuplet>"
        let right = triplet + rest("eighth") + rest("eighth") + chord(60, duration: "eighth") + "<endTuplet/>"
            + rest("quarter") + rest("half")
        let left = "<location><fractions>1/6</fractions></location>" + chord(60)
        let document = try piano([bar(right)], [bar(left)])
        #expect(document.playable.judgedNotes().count == 1)
        #expect(document.playable.judgedNotes()[0].hands == [.right, .left])

        let apart = try piano([bar(rest("eighth") + chord(60, duration: "eighth"))],
                              [bar("<location><fractions>1/6</fractions></location>" + chord(60))])
        #expect(apart.playable.judgedNotes().count == 2)
    }

    @Test("A two-staff part with one empty hand keeps both staves")
    func emptyHand() throws {
        let document = try piano([bar(chord(treble, duration: "whole"))], [bar(wholeRest())])
        #expect(document.playable.hasTwoStaves)
        #expect(document.playable.judgedNotes()[0].hands == [.right])
        #expect(document.playable.judgedNotes(for: .left).isEmpty)
    }

    @Test("The length ends with the last bar, not the last note")
    func length() throws {
        let document = try piano([bar(chord(treble) + rest() + rest("half")), bar(wholeRest())])
        #expect(document.playable.length == 4)
    }

    @Test("A note printed on the other staff belongs to that staff's hand")
    func crossStaff() throws {
        let document = try piano(
            [bar(chord(60, duration: "half", extra: "<staffMove>1</staffMove>") + chord(treble, duration: "half"))],
            [bar(wholeRest())]
        )
        #expect(document.playable.judgedNotes().map(\.hands) == [[.left], [.right]])
    }

    @Test("A note under an 8va line sounds an octave up")
    func ottava() throws {
        let begin = #"<Spanner type="Ottava"><Ottava><subtype>8va</subtype></Ottava>"#
            + "<next><location><fractions>1/2</fractions></location></next></Spanner>"
        let end = #"<Spanner type="Ottava"><prev><location><fractions>-1/2</fractions></location></prev></Spanner>"#
        let document = try piano([bar(begin + chord(treble) + chord(treble) + end + chord(treble, duration: "half"))])
        #expect(pitches(document) == [84, 84, 72])
    }

    @Test("Grace notes are listed but not judged, and take no time")
    func graceNotes() throws {
        let before = "<Chord><durationType>eighth</durationType><acciaccatura/>\(notehead(71))</Chord>"
        let after = "<Chord><durationType>eighth</durationType><grace8after/>\(notehead(74))</Chord>"
        // MuseScore writes all of a chord's grace notes before it, the ones played after it too.
        let document = try piano([bar(before + after + chord(treble, duration: "half") + chord(76, duration: "half"))])
        let notes = document.playable.notes
        #expect(notes.map(\.pitch) == [71, 72, 74, 76])
        #expect(notes.map(\.isJudged) == [false, true, false, true])
        #expect(notes.map(\.start) == [0, 0, 1, 1])
    }

    @Test("A grace note on the key of the other hand stays its own entry, inside a repeat too")
    func graceAndSharedKey() throws {
        let grace = "<Chord><durationType>eighth</durationType><acciaccatura/>\(notehead(60))</Chord>"
        let document = try piano(
            [bar(grace + chord(treble, duration: "whole"), start: true, end: true)],
            [bar(chord(60, duration: "whole"))]
        )
        let score = document.playable
        #expect(score.bars.count == 2)
        for playedBar in score.bars {
            let onKey = score.notes.filter { $0.barID == playedBar.id && $0.pitch == 60 }
            #expect(onKey.map(\.isJudged).sorted { !$0 && $1 } == [false, true])
            #expect(onKey.first { $0.isJudged }?.hands == [.left])
        }
        #expect(score.judgedNotes(for: .right).map(\.pitch) == [72, 72])
        #expect(score.judgedNotes(for: .left).map(\.pitch) == [60, 60])
    }

    @Test("Each pass of a repeat is its own played note on the same printed note")
    func repeatIDs() throws {
        let score = try piano([bar(chord(treble, duration: "whole"), start: true, end: true)]).playable
        #expect(score.notes.map(\.id) == [0, 1])
        #expect(score.notes[0].printedIDs == score.notes[1].printedIDs)
        #expect(score.bars.map(\.id) == [0, 1])
        #expect(score.bars[0].printedID == score.bars[1].printedID)
        #expect(score.notes.map(\.barID) == [0, 1])
    }

    @Test("First and second endings play in order")
    func endings() throws {
        let document = try piano([
            bar(chord(60, duration: "whole"), start: true),
            bar(volta("1") + chord(62, duration: "whole"), end: true),
            bar(voltaEnd() + volta("2", closed: false) + chord(64, duration: "whole")),
            bar(voltaEnd() + chord(65, duration: "whole"))
        ])
        #expect(pitches(document) == [60, 62, 60, 64, 65])
    }

    @Test("A first ending that stops short of its repeat sign leaves out only its own bars")
    func shortEnding() throws {
        // The bar with the repeat sign is after the bracket, so the second pass plays it, as MuseScore does.
        let document = try piano([
            bar(chord(60, duration: "whole"), start: true),
            bar(volta("1") + chord(62, duration: "whole")),
            bar(voltaEnd() + chord(64, duration: "whole"), end: true),
            bar(volta("2", closed: false) + chord(65, duration: "whole")),
            bar(voltaEnd() + chord(67, duration: "whole"))
        ])
        #expect(pitches(document) == [60, 62, 64, 60, 64, 65, 67])
    }

    @Test("An ending that is never taken does not take the bar after it with it")
    func skippedEnding() throws {
        // Two passes, so ending 3 is never played. No repeat sign closes it.
        let document = try piano([
            bar(chord(60, duration: "whole")),
            bar(chord(62, duration: "whole"), start: true),
            bar(volta("1,2") + chord(64, duration: "whole"), end: true),
            bar(voltaEnd() + volta("3", over: 2) + chord(65, duration: "whole")),
            bar(chord(67, duration: "whole")),
            bar(voltaEnd(2) + chord(69, duration: "whole"))
        ])
        #expect(pitches(document) == [60, 62, 64, 62, 64, 69])
    }

    @Test("A D.C. in a first ending leaves only the second ending out")
    func daCapoInEnding() throws {
        let jump = "<Jump><text>D.C.</text><jumpTo>start</jumpTo><playUntil>end</playUntil></Jump>"
        let document = try piano([
            bar(chord(60, duration: "whole")),
            bar(volta("1") + chord(62, duration: "whole") + jump),
            bar(voltaEnd() + volta("2") + chord(64, duration: "whole")),
            bar(voltaEnd() + chord(65, duration: "whole"))
        ])
        #expect(pitches(document) == [60, 62, 65])
    }

    @Test("A D.C. is ignored")
    func daCapo() throws {
        let jump = "<Jump><text>D.C.</text><jumpTo>start</jumpTo><playUntil>end</playUntil></Jump>"
        let document = try piano([
            bar(chord(60, duration: "whole")),
            bar(chord(62, duration: "whole") + jump)
        ])
        #expect(pitches(document) == [60, 62])
        #expect(document.playable.length == 4)
    }

    @Test("A fermata and a breath add no time")
    func holds() throws {
        let fermata = "<Fermata><subtype>fermataAbove</subtype><timeStretch>3</timeStretch></Fermata>"
        let breath = "<Breath><symbol>breathMarkComma</symbol><pause>1</pause></Breath>"
        let document = try piano([
            bar(fermata + chord(60, duration: "half") + breath + chord(62, duration: "half")),
            bar(chord(64, duration: "whole"))
        ])
        #expect(document.playable.notes.map(\.start) == [0, 1, 2])
        #expect(document.playable.length == 4)
    }

    @Test("A short first bar keeps its length and has no number")
    func pickup() throws {
        let pickup = "<Measure len=\"1/4\"><irregular>1</irregular><voice>\(time(4, 4))\(chord(60))</voice></Measure>"
        let score = try piano([pickup, bar(chord(62, duration: "whole"))]).playable
        #expect(score.bars.map(\.number) == [nil, 1])
        #expect(score.bars.map(\.length) == [0.5, 2])
        // The pickup is the last beat of a bar of four.
        #expect(score.bars[0].beatTimes == [0])
        #expect(score.bars[1].beatTimes == [0.5, 1, 1.5, 2])
    }

    @Test("Beats follow the lower number of the time signature", arguments: [(3, 8), (2, 2), (6, 8), (4, 4)])
    func beats(numerator: Int, noteValue: Int) throws {
        let length = "\(numerator)/\(noteValue)"
        let score = try piano([bar(time(numerator, noteValue) + chord(60, duration: "quarter"))
            .replacingOccurrences(of: "<Measure>", with: "<Measure len=\"\(length)\">")]).playable
        let playedBar = score.bars[0]
        #expect(playedBar.timeSignature.beats == numerator)
        #expect(playedBar.timeSignature.noteValue == noteValue)
        #expect(playedBar.beatTimes.count == numerator)
    }

    @Test("A dotted quarter at 60 in 6/8 gives two-second bars")
    func compoundTempo() throws {
        let mark = tempo(1.5, text: "<sym>metNoteQuarterUp</sym><sym>space</sym><sym>metAugmentationDot</sym> = 60")
        let eighths = String(repeating: chord(60, duration: "eighth"), count: 6)
        let score = try piano([bar(time(6, 8) + mark + eighths), bar(eighths)]).playable
        #expect(abs(score.bars[1].start - 2) < 0.000001)
        #expect(abs(score.length - 4) < 0.000001)
        for (beat, time) in score.bars[0].beatTimes.enumerated() {
            #expect(abs(time - Double(beat) / 3) < 0.000001)
        }
        let change = try #require(score.tempoChanges.first)
        #expect(change.time == 0)
        #expect(change.quarterNotesPerMinute == 90)
        #expect(change.beatUnit == PianoBeatUnit(noteValue: 4, dots: 1))
        #expect(change.beatsPerMinute == 60)
    }

    @Test("A staff with its own time signature fills the same bar as the other staff", arguments: [true, false])
    func localTimeSignature(onTopStaff: Bool) throws {
        // 6/8 squeezed into a bar of 2/4: six eighths take as long as two quarters.
        let squeezed = "<TimeSig><sigN>6</sigN><sigD>8</sigD><stretchN>3</stretchN><stretchD>2</stretchD></TimeSig>"
        let eighths = String(repeating: chord(72, duration: "eighth"), count: 6)
        let quarters = chord(48) + chord(48)
        let local = [bar(squeezed + eighths), bar(eighths)]
        let plain = [bar(time(2, 4) + quarters), bar(quarters)]
        let score = try (onTopStaff ? piano(local, plain) : piano(plain, local)).playable
        #expect(score.bars.map(\.start) == [0, 1])
        #expect(score.length == 2)
        #expect(score.bars[0].timeSignature.beats == 2)
        #expect(score.bars[0].timeSignature.noteValue == 4)
        #expect(score.bars[0].beatTimes == [0, 0.5])
        let inFirstBar = score.notes.filter { $0.barID == 0 }
        let expected: [Double] = [0, 0, 1.0 / 6, 1.0 / 3, 0.5, 0.5, 2.0 / 3, 5.0 / 6]
        #expect(inFirstBar.count == expected.count)
        #expect(zip(inFirstBar, expected).allSatisfy { abs($0.start - $1) < 0.002 })
    }

    @Test("A score without a tempo mark plays at 120")
    func defaultTempo() throws {
        let score = try piano([bar(chord(60, duration: "whole"))]).playable
        #expect(score.length == 2)
        #expect(score.tempoChanges == [
            PianoTempoChange(time: 0, quarterNotesPerMinute: 120,
                             beatUnit: PianoBeatUnit(noteValue: 4, dots: 0), beatsPerMinute: 120)
        ])
    }

    @Test("A hidden note is left out, because the player cannot see it")
    func hiddenNote() throws {
        let hidden = "<Chord><durationType>whole</durationType>\(notehead(84, extra: "<visible>0</visible>"))</Chord>"
        let document = try piano([bar(chord(treble, duration: "whole"), hidden)])
        #expect(pitches(document) == [72])
    }

    @Test("A repeat-the-last-bar sign plays that bar again")
    func measureRepeat() throws {
        let sign = "<measureRepeatCount>1</measureRepeatCount><voice><MeasureRepeat><subtype>1</subtype>"
            + "<durationType>measure</durationType><duration>4/4</duration></MeasureRepeat></voice>"
        let score = try piano([
            bar(chord(60, duration: "half") + chord(62, duration: "half")),
            "<Measure>\(sign)</Measure>"
        ]).playable
        #expect(score.judgedNotes().map(\.pitch) == [60, 62, 60, 62])
        #expect(score.judgedNotes().map(\.start) == [0, 1, 2, 3])
        #expect(score.notes.map(\.barID) == [0, 0, 1, 1])
    }

    @Test("A repeated bar sounds at the pitch it has in the bar it repeats, also next to an 8va line")
    func measureRepeatUnderOttava() throws {
        let begin = #"<Spanner type="Ottava"><Ottava><subtype>8va</subtype></Ottava>"#
            + "<next><location><measures>1</measures></location></next></Spanner>"
        let end = #"<Spanner type="Ottava"><prev><location><measures>-1</measures></location></prev></Spanner>"#
        func sign(after spanner: String) -> String {
            "<Measure><measureRepeatCount>1</measureRepeatCount><voice>\(spanner)<MeasureRepeat><subtype>1</subtype>"
                + "<durationType>measure</durationType><duration>4/4</duration></MeasureRepeat></voice></Measure>"
        }
        let document = try piano([
            bar(begin + chord(72, duration: "whole")),
            sign(after: end),
            bar(chord(74, duration: "whole")),
            sign(after: begin),
            bar(end + chord(76, duration: "whole"))
        ])
        #expect(pitches(document) == [84, 84, 74, 74, 76])
    }

    @Test("A short first bar has no number also when a part above the piano is left out")
    func pickupUnderAnotherPart() throws {
        func bars(irregular: Bool) -> [String] {
            let mark = irregular ? "<irregular>1</irregular>" : ""
            return ["<Measure len=\"1/4\">\(mark)<voice>\(chord(60))</voice></Measure>",
                    bar(chord(62, duration: "whole"))]
        }
        // MuseScore writes "do not count" on the top staff of the score only.
        let data = mscx([
            TestPart(name: "Violin", instrument: "violin", staves: [bars(irregular: true)]),
            TestPart(staves: [bars(irregular: false), bars(irregular: false)])
        ])
        let score = try PianoScoreDocument(data: data, fileName: "test.mscx").playable
        #expect(score.bars.map(\.number) == [nil, 1])
    }
}

/// MuseScore's first ending is closed (a hook at its end) and its last is open.
private func volta(_ endings: String, over measures: Int = 1, closed: Bool = true) -> String {
    let hook = closed ? "<endHookType>1</endHookType>" : ""
    return #"<Spanner type="Volta"><Volta>\#(hook)<endings>\#(endings)</endings></Volta>"#
        + "<next><location><measures>\(measures)</measures></location></next></Spanner>"
}

private func voltaEnd(_ measures: Int = 1) -> String {
    #"<Spanner type="Volta"><prev><location><measures>-\#(measures)</measures></location></prev></Spanner>"#
}
