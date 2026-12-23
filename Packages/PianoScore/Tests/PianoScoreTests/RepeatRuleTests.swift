import Foundation
import Testing
import PianoScore

@Suite("Rules for repeats and endings")
struct RepeatRuleTests {
    @Test("Each pass of a repeat is its own played note on the same printed note")
    func repeatIDs() throws {
        let score = try piano([bar(chord(72, duration: "whole"), start: true, end: true)]).playable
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

    @Test("After an ending closed by a repeat sign the tempo is the one from before it", arguments: [false, true])
    func tempoAfterEnding(emptyTopPart: Bool) throws {
        let keys = TestPart(staves: [[
            bar(mark(2) + chord(60, duration: "whole"), start: true),
            bar(volta("1") + mark(1) + chord(62, duration: "whole"), end: true),
            bar(voltaEnd() + volta("2", closed: false) + chord(64, duration: "whole")),
            bar(voltaEnd() + chord(65, duration: "whole"))
        ]])
        // A damaged file can have a part with no staff above the piano.
        let empty = TestPart(name: "Choir", instrument: "choir", staves: [])
        let parts = (emptyTopPart ? [empty] : []) + [keys]
        let document = try PianoScoreDocument(data: mscx(parts), fileName: "a.mscx")
        #expect(document.playable.bars.map(\.start) == [0, 2, 6, 8, 10])
        #expect(document.playable.tempoChanges.map(\.beatsPerMinute) == [120, 60, 120, 120])
    }

    @Test("Each later ending also goes back, whether or not it marks a tempo of its own", arguments: [true, false])
    func tempoAfterLaterEnding(secondMarked: Bool) throws {
        let second = secondMarked ? mark(1.5) : ""
        let document = try piano([
            bar(mark(2) + chord(60, duration: "whole"), start: true),
            bar(volta("1") + mark(1) + chord(62, duration: "whole"), end: true),
            bar(voltaEnd() + volta("2") + second + chord(63, duration: "whole"), end: true),
            bar(voltaEnd() + volta("3", closed: false) + chord(64, duration: "whole")),
            bar(voltaEnd() + chord(65, duration: "whole"))
        ])
        // The third ending and the bar after it are at the first tempo again.
        #expect(document.playable.bars.suffix(2).allSatisfy { abs($0.length - 2) < 0.001 })
    }

    @Test("A local time signature does not change the tempo an ending goes back to")
    func tempoAfterEndingOnLocalMeter() throws {
        let stretched = "<TimeSig><sigN>2</sigN><sigD>4</sigD><stretchN>1</stretchN><stretchD>2</stretchD></TimeSig>"
        // A slowing that ends half way into the second bar.
        let slowing = #"<Spanner type="GradualTempoChange"><GradualTempoChange>"#
            + "<tempoChangeType>rallentando</tempoChangeType><tempoChangeFactor>0.5</tempoChangeFactor>"
            + "</GradualTempoChange><next><location><measures>1</measures><fractions>1/2</fractions></location>"
            + "</next></Spanner>"
        let slowed = #"<Spanner type="GradualTempoChange"><prev><location><measures>-1</measures>"#
            + "<fractions>-1/2</fractions></location></prev></Spanner>"
        let quarters = String(repeating: chord(48), count: 4)
        let lower = [
            bar(time(4, 4) + slowing + quarters),
            bar(chord(48) + chord(48) + slowed + chord(48) + chord(48)),
            bar(quarters), bar(quarters), bar(quarters)
        ]
        func lengths(_ meter: String, _ half: String) throws -> [Double] {
            try piano([
                bar(meter + half + half, start: true),
                bar(half + half),
                bar(volta("1") + mark(1) + half + half, end: true),
                bar(voltaEnd() + volta("2", closed: false) + half + half),
                bar(voltaEnd() + half + half)
            ], lower).playable.bars.map(\.length)
        }
        #expect(try lengths(stretched, chord(72)) == lengths(time(4, 4), chord(72, duration: "half")))
    }

    @Test("An ending without a repeat sign keeps its tempo")
    func tempoAfterOpenEnding() throws {
        let document = try piano([
            bar(mark(2) + chord(60, duration: "whole"), start: true),
            bar(volta("1") + mark(1) + chord(62, duration: "whole")),
            bar(voltaEnd() + chord(63, duration: "whole"), end: true),
            bar(volta("2", closed: false) + chord(64, duration: "whole")),
            bar(voltaEnd() + chord(65, duration: "whole"))
        ])
        #expect(document.playable.bars.map(\.start) == [0, 2, 6, 10, 12, 16, 20])
    }

    @Test("A gradual slowing in an ending lasts after it, as MuseScore plays it")
    func ritardandoInEnding() throws {
        let slowing = #"<Spanner type="GradualTempoChange"><GradualTempoChange>"#
            + "<tempoChangeType>rallentando</tempoChangeType><tempoChangeFactor>0.5</tempoChangeFactor>"
            + "</GradualTempoChange><next><location><measures>1</measures></location></next></Spanner>"
        let slowed = #"<Spanner type="GradualTempoChange">"#
            + "<prev><location><measures>-1</measures></location></prev></Spanner>"
        let quarters = String(repeating: chord(60), count: 4)
        let document = try piano([
            bar(mark(2) + quarters, start: true),
            bar(volta("1") + slowing + quarters, end: true),
            bar(voltaEnd() + slowed + volta("2", closed: false) + quarters),
            bar(voltaEnd() + quarters)
        ])
        let bars = document.playable.bars
        #expect(abs(bars[3].length - 4) < 0.001)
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
}

private func pitches(_ document: PianoScoreDocument) -> [UInt8] {
    document.playable.judgedNotes().map(\.pitch)
}

private func mark(_ quartersPerSecond: Double) -> String {
    tempo(quartersPerSecond, text: "<sym>metNoteQuarterUp</sym> = \(Int(quartersPerSecond * 60))")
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
