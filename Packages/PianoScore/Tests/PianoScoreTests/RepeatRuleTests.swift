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

/// MuseScore's first ending is closed (a hook at its end) and its last is open.
private func volta(_ endings: String, over measures: Int = 1, closed: Bool = true) -> String {
    let hook = closed ? "<endHookType>1</endHookType>" : ""
    return #"<Spanner type="Volta"><Volta>\#(hook)<endings>\#(endings)</endings></Volta>"#
        + "<next><location><measures>\(measures)</measures></location></next></Spanner>"
}

private func voltaEnd(_ measures: Int = 1) -> String {
    #"<Spanner type="Volta"><prev><location><measures>-\#(measures)</measures></location></prev></Spanner>"#
}
