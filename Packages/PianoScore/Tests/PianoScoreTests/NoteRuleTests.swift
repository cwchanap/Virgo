import Foundation
import Testing
import PianoScore

@Suite("Rules for notes, bars and tempo")
struct NoteRuleTests {
    private let treble = 72, bass = 48

    private func pitches(_ document: PianoScoreDocument) -> [UInt8] {
        document.playable.judgedNotes().map(\.pitch)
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

    @Test("A top staff whose own time signature stretches its notes does not shorten the bar")
    func stretchedTimeSignature() throws {
        // A local 2/4 on a staff of a 4/4 score: each of its quarters takes two of the bar's.
        let stretched = "<TimeSig><sigN>2</sigN><sigD>4</sigD><stretchN>1</stretchN><stretchD>2</stretchD></TimeSig>"
        let two = chord(72) + chord(74)
        let four = String(repeating: chord(48), count: 4)
        let score = try piano(
            [bar(stretched + two), bar(two)],
            [bar(time(4, 4) + four), bar(four)]
        ).playable
        #expect(score.bars.map(\.start) == [0, 2])
        #expect(score.length == 4)
        #expect(score.notes.filter { $0.barID == 0 }.map(\.start) == [0, 0, 0.5, 1, 1, 1.5])
    }

    @Test("A tempo mark on a stretched top staff takes effect where it sits in the bar")
    func stretchedTempo() throws {
        let stretched = "<TimeSig><sigN>2</sigN><sigD>4</sigD><stretchN>1</stretchN><stretchD>2</stretchD></TimeSig>"
        let score = try piano(
            [bar(stretched + chord(72) + tempo(1, text: "Slower") + chord(74))],
            [bar(time(4, 4) + String(repeating: chord(48), count: 4))]
        ).playable
        // The mark is before the second of the two top notes: halfway through the bar.
        #expect(score.notes.map(\.start) == [0, 0, 0.5, 1, 1, 2])
        #expect(score.tempoChanges.map(\.time) == [0, 1])
        #expect(score.length == 3)

        // A mark written on another part's staff is in that staff's own time.
        let violin = TestPart(name: "Violin", instrument: "violin", staves: [[
            bar(time(4, 4) + chord(72, duration: "half") + tempo(1, text: "Slower") + chord(72, duration: "half"))
        ]])
        let pianoPart = TestPart(staves: [[bar(stretched + chord(72) + chord(74))]])
        let second = try PianoScoreDocument(data: mscx([violin, pianoPart]), fileName: "a.mscx").playable
        #expect(second.tempoChanges.map(\.time) == [0, 1])
    }

    @Test("An off-beat tempo mark on a stretched staff keeps its place in the bar",
          arguments: ["a.mscx", "a.mscz"], ["<Tempo>", "<Tempo >"])
    func offbeatStretchedTempo(fileName: String, openingTag: String) throws {
        let stretched = "<TimeSig><sigN>2</sigN><sigD>4</sigD><stretchN>1</stretchN><stretchD>2</stretchD></TimeSig>"
        // As MuseScore saves a mark between two notes: a jog back and forth around it, in bar time.
        func jog(_ fraction: String) -> String { "<location><fractions>\(fraction)</fractions></location>" }
        let violin = TestPart(name: "Violin", instrument: "violin", staves: [[
            bar(stretched + chord(84) + jog("-1/4") + tempo(1, text: "Slower") + jog("1/4") + chord(84))
        ]])
        let keys = TestPart(staves: [[bar(time(4, 4) + String(repeating: chord(48), count: 4))]])
        // A hand-edited file can space the tag, which XML allows.
        let written = String(bytes: mscx([violin, keys]), encoding: .utf8) ?? ""
        let xml = Data(written.replacingOccurrences(of: "<Tempo>", with: openingTag).utf8)
        let data = fileName.hasSuffix("z") ? try mscz(xml) : xml
        let score = try PianoScoreDocument(data: data, fileName: fileName).playable
        // The mark is at the second of the four piano quarters.
        #expect(score.notes.map(\.start) == [0, 0.5, 1.5, 2.5])
        #expect(score.length == 3.5)
    }

    @Test("The bar keeps the score's time signature when the piano's only staff has its own")
    func localMeterAlone() throws {
        let local = "<TimeSig><sigN>6</sigN><sigD>8</sigD><stretchN>3</stretchN><stretchD>2</stretchD></TimeSig>"
        let violin = TestPart(name: "Violin", instrument: "violin", staves: [[
            bar(time(2, 4) + chord(84, duration: "half"))
        ]])
        let keys = TestPart(staves: [[bar(local + String(repeating: chord(60, duration: "eighth"), count: 6))]])
        let first = try PianoScoreDocument(data: mscx([violin, keys]), fileName: "a.mscx").playable.bars[0]
        #expect(first.timeSignature.beats == 2 && first.timeSignature.noteValue == 4)
        #expect(first.beatTimes == [0, 0.5])
    }

    @Test("A gradual change is timed in bar time also on a score with a local time signature")
    func stretchedRitardando() throws {
        let stretched = "<TimeSig><sigN>2</sigN><sigD>4</sigD><stretchN>1</stretchN><stretchD>2</stretchD></TimeSig>"
        let slowing = #"<Spanner type="GradualTempoChange"><GradualTempoChange>"#
            + "<tempoChangeType>rallentando</tempoChangeType><tempoChangeFactor>0.5</tempoChangeFactor>"
            + "</GradualTempoChange><next><location><measures>1</measures></location></next></Spanner>"
        let slowed = #"<Spanner type="GradualTempoChange">"#
            + "<prev><location><measures>-1</measures></location></prev></Spanner>"
        let quarters = String(repeating: chord(48), count: 4)
        func starts(_ top: [String], _ bottom: [String]) throws -> [Double] {
            let score = try piano(top, bottom).playable
            return score.notes.map(\.start) + [score.length]
        }
        // The same music twice: the top staff in 4/4, and in 2/4 with each note filling twice its written time.
        let plainTop = chord(72, duration: "half")
        let localTop = chord(72)

        // The line written on the staff in 4/4.
        let below = [bar(time(4, 4) + slowing + quarters), bar(slowed + quarters), bar(quarters)]
        #expect(try starts([bar(stretched + localTop + localTop), bar(localTop + localTop),
                            bar(localTop + localTop)], below)
                == starts([bar(time(4, 4) + plainTop + plainTop), bar(plainTop + plainTop),
                           bar(plainTop + plainTop)], below))

        // The line written on the local staff itself, half way into the bar.
        let under = [bar(time(4, 4) + quarters), bar(quarters), bar(quarters)]
        #expect(try starts([bar(stretched + localTop + slowing + localTop), bar(localTop + slowed + localTop),
                            bar(localTop + localTop)], under)
                == starts([bar(time(4, 4) + plainTop + slowing + plainTop), bar(plainTop + slowed + plainTop),
                           bar(plainTop + plainTop)], under))
    }

    @Test("Gaps, short bars and 8va lines on a staff with its own time signature are counted in the bar's time")
    func localTimeSignaturePositions() throws {
        let squeezed = "<TimeSig><sigN>6</sigN><sigD>8</sigD><stretchN>3</stretchN><stretchD>2</stretchD></TimeSig>"
        let begin = #"<Spanner type="Ottava"><Ottava><subtype>8va</subtype></Ottava>"#
            + "<next><location><fractions>1/4</fractions></location></next></Spanner>"
        let end = #"<Spanner type="Ottava"><prev><location><fractions>-1/4</fractions></location></prev></Spanner>"#
        let three = String(repeating: chord(72, duration: "eighth"), count: 3)
        let gap = "<location><fractions>1/4</fractions></location>" + chord(60, duration: "eighth")
        let score = try piano([
            bar(squeezed + begin + three + end + three, gap),
            "<Measure len=\"1/4\"><voice>\(three)</voice></Measure>",
            bar(three + three)
        ], [
            bar(time(2, 4) + chord(48) + chord(48)),
            "<Measure len=\"1/4\"><voice>\(chord(48))</voice></Measure>",
            bar(chord(48) + chord(48))
        ]).playable
        #expect(score.bars.map(\.start) == [0, 1, 1.5])
        #expect(score.length == 2.5)
        #expect(score.notes.filter { $0.barID == 0 && $0.pitch > 70 }.map(\.pitch) == [84, 84, 84, 72, 72, 72])
        #expect(score.notes.first { $0.pitch == 60 }?.start == 0.5)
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
