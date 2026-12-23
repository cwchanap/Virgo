import Foundation
import Testing
import PianoScore

@Suite("Rules for tied notes")
struct TieRuleTests {
    private func pitches(_ document: PianoScoreDocument) -> [UInt8] {
        document.playable.judgedNotes().map(\.pitch)
    }

    @Test("A tied note counts once, at its start")
    func tie() throws {
        let start = #"<Spanner type="Tie"><Tie/><next><location><fractions>1/4</fractions></location></next></Spanner>"#
        let end = #"<Spanner type="Tie"><prev><location><fractions>-1/4</fractions></location></prev></Spanner>"#
        let document = try piano([bar(
            "<Chord><durationType>quarter</durationType>\(notehead(72, extra: start))</Chord>"
                + "<Chord><durationType>quarter</durationType>\(notehead(72, extra: end))</Chord>"
                + chord(74, duration: "half")
        )])
        #expect(pitches(document) == [72, 74])
        #expect(document.playable.notes[0].start == 0)
    }

    @Test("A tie from a grace note or a hidden note leaves the note it lands on to be judged")
    func tieFromUnjudged() throws {
        let start = #"<Spanner type="Tie"><Tie/><next><location></location></next></Spanner>"#
        let end = #"<Spanner type="Tie"><prev><location></location></prev></Spanner>"#
        let later = #"<Spanner type="Tie"><Tie/><next><location><fractions>1/4</fractions></location></next></Spanner>"#
        let earlier = #"<Spanner type="Tie"><prev><location><fractions>-1/4</fractions></location></prev></Spanner>"#
        let grace = "<Chord><durationType>eighth</durationType><acciaccatura/>\(notehead(60, extra: start))</Chord>"
        let rolled = "<Chord><durationType>half</durationType>\(notehead(60, extra: end))\(notehead(64))</Chord>"
        let hidden = notehead(67, extra: "<visible>0</visible>" + later)
        let document = try piano([bar(
            grace + rolled + "<Chord><durationType>quarter</durationType>\(hidden)</Chord>"
                + "<Chord><durationType>quarter</durationType>\(notehead(67, extra: earlier))</Chord>"
        )])
        let judged = document.playable.judgedNotes()
        #expect(judged.map(\.pitch) == [60, 64, 67])
        #expect(judged.map(\.start) == [0, 0, 1.5])
    }

    @Test("A roll of tied grace notes leaves every note of the chord to be judged")
    func tiedRoll() throws {
        let start = #"<Spanner type="Tie"><Tie/><next><location></location></next></Spanner>"#
        let end = #"<Spanner type="Tie"><prev><location></location></prev></Spanner>"#
        let keys = [60, 64, 67]
        let roll = keys.map {
            "<Chord><durationType>eighth</durationType><acciaccatura/>\(notehead($0, extra: start))</Chord>"
        }.joined()
        let held = keys.map { notehead($0, extra: end) }.joined()
        let document = try piano([bar(roll + "<Chord><durationType>whole</durationType>\(held)</Chord>")])
        #expect(pitches(document) == [60, 64, 67])
    }

    @Test("A tie from a hidden note never turns a held key into a new press")
    func hiddenTie() throws {
        let hidden = "<visible>0</visible>"
        let start = #"<Spanner type="Tie"><Tie/><next><location><measures>1</measures></location></next></Spanner>"#
        let end = #"<Spanner type="Tie"><prev><location><measures>-1</measures></location></prev></Spanner>"#
        func whole(_ extra: String) -> String {
            "<Chord><durationType>whole</durationType>\(notehead(60, extra: extra))</Chord>"
        }
        let held = [
            // A hidden second notehead on a shown one, in either voice order.
            try piano([bar(whole(""), whole(hidden + start)), bar(wholeRest(), whole(end))]),
            try piano([bar(whole(hidden + start), whole("")), bar(whole(end), wholeRest())]),
            // A hidden voice that copies a shown one.
            try piano([bar(whole(start), whole(hidden + start)), bar(whole(end), whole(hidden + end))]),
            // A hidden left-hand note under a tied right-hand one.
            try piano([bar(whole(start)), bar(whole(end))],
                      [bar(whole(hidden + start)), bar(whole(hidden + end))])
        ]
        for document in held {
            #expect(document.playable.judgedNotes().map(\.start) == [0])
        }

        // The same within one bar, where the shown voice is read after the tie.
        let later = #"<Spanner type="Tie"><Tie/><next><location><fractions>1/4</fractions></location></next></Spanner>"#
        let earlier = #"<Spanner type="Tie"><prev><location><fractions>-1/4</fractions></location></prev></Spanner>"#
        func quarter(_ extra: String) -> String {
            "<Chord><durationType>quarter</durationType>\(notehead(60, extra: extra))</Chord>"
        }
        let oneBar = try piano([bar(quarter(hidden + later) + quarter(earlier) + rest("half"), chord(60))])
        #expect(oneBar.playable.judgedNotes().map(\.start) == [0])

        // A tie of the left hand's own does not take the note held for the right hand.
        let left = quarter(later) + quarter(earlier) + rest("half")
        let apart = try piano([bar(whole(hidden + start)), bar(whole(end))], [bar(left), bar(wholeRest())])
        #expect(apart.playable.judgedNotes().map(\.start) == [0, 2])
        #expect(apart.playable.judgedNotes().map(\.hands) == [[.left], [.right]])
    }

    @Test("A tied note is struck again when a repeat reaches it with the key up")
    func tieAfterJump() throws {
        let start = #"<Spanner type="Tie"><Tie/><next><location><measures>1</measures>"#
            + "<fractions>-1/2</fractions></location></next></Spanner>"
        let end = #"<Spanner type="Tie"><prev><location><measures>-1</measures>"#
            + "<fractions>1/2</fractions></location></prev></Spanner>"
        func half(_ pitch: Int, _ tie: String = "") -> String {
            "<Chord><durationType>half</durationType>\(notehead(pitch, extra: tie))</Chord>"
        }
        let intoBar = bar(half(62) + half(60, start))
        // The repeated bar starts on a C tied from the bar before it, and ends on a D.
        let open = try piano([intoBar, bar(half(60, end) + half(62), start: true, end: true)])
        #expect(pitches(open) == [62, 60, 62, 60, 62])
        // Here the section also ends on a tied C, so the key is still down after the jump back.
        let held = try piano([
            intoBar,
            bar(half(60, end) + half(62), start: true),
            bar(half(62) + half(60, start), end: true),
            bar(half(60, end) + half(62))
        ])
        #expect(pitches(held) == [62, 60, 62, 62, 60, 62, 62, 60, 62])
        // A repeat-the-bar sign plays the tied bar again after it, not after the bar the tie came from.
        let sign = "<measureRepeatCount>1</measureRepeatCount><voice><MeasureRepeat><subtype>1</subtype>"
            + "<durationType>measure</durationType><duration>4/4</duration></MeasureRepeat></voice>"
        let again = try piano([intoBar, bar(half(60, end) + half(62)), "<Measure>\(sign)</Measure>"])
        #expect(pitches(again) == [62, 60, 62, 60, 62])
    }

    @Test("Hidden ties that follow each other leave one press, in either voice order")
    func hiddenTiesInTurn() throws {
        let later = #"<Spanner type="Tie"><Tie/><next><location><fractions>1/4</fractions></location></next></Spanner>"#
        let earlier = #"<Spanner type="Tie"><prev><location><fractions>-1/4</fractions></location></prev></Spanner>"#
        func quarter(_ extra: String) -> String {
            "<Chord><durationType>quarter</durationType>\(notehead(60, extra: extra))</Chord>"
        }
        // A hidden note tied to a shown one, from the first beat in one voice and from the second in the other.
        let first = quarter("<visible>0</visible>" + later) + quarter(earlier) + rest("half")
        let second = rest() + quarter("<visible>0</visible>" + later) + quarter(earlier) + rest()
        for document in [try piano([bar(first, second)]), try piano([bar(second, first)])] {
            #expect(document.playable.judgedNotes().map(\.start) == [0.5])
        }
    }

    @Test("A hidden tie that is never followed leaves nothing behind for a later tie")
    func unfollowedHiddenTie() throws {
        // The hidden note's tie goes into the other voice. Two bars on, an ordinary tie on that key follows.
        let intoSecond = #"<Spanner type="Tie"><Tie/><next><location><measures>1</measures><voices>1</voices>"#
            + "</location></next></Spanner>"
        let fromFirst = #"<Spanner type="Tie"><prev><location><measures>-1</measures><voices>-1</voices>"#
            + "</location></prev></Spanner>"
        let start = #"<Spanner type="Tie"><Tie/><next><location><measures>1</measures></location></next></Spanner>"#
        let end = #"<Spanner type="Tie"><prev><location><measures>-1</measures></location></prev></Spanner>"#
        func whole(_ extra: String) -> String {
            "<Chord><durationType>whole</durationType>\(notehead(60, extra: extra))</Chord>"
        }
        let document = try piano([
            bar(whole("<visible>0</visible>" + intoSecond), wholeRest()),
            bar(wholeRest(), whole(fromFirst)),
            bar(whole(start)),
            bar(whole(end))
        ])
        #expect(document.playable.judgedNotes().map(\.start) == [4])
    }

    @Test("A tie that does not cross its barline holds nothing at a later jump")
    func tieLeftBehind() throws {
        func half(_ pitch: Int, _ tie: String = "") -> String {
            "<Chord><durationType>half</durationType>\(notehead(pitch, extra: tie))</Chord>"
        }
        func whole(_ pitch: Int, _ tie: String = "") -> String {
            "<Chord><durationType>whole</durationType>\(notehead(pitch, extra: tie))</Chord>"
        }
        func to(_ location: String) -> String {
            #"<Spanner type="Tie"><Tie/><next><location>\#(location)</location></next></Spanner>"#
        }
        func from(_ location: String) -> String {
            #"<Spanner type="Tie"><prev><location>\#(location)</location></prev></Spanner>"#
        }
        let start = to("<measures>1</measures><fractions>-1/2</fractions>")
        let end = from("<measures>-1</measures><fractions>1/2</fractions>")
        let intoBar = bar(half(62) + half(60, start))
        let repeated = bar(half(60, end) + half(62), start: true)

        // Left by an earlier bar: its tie goes into the second voice of the bar after.
        let earlier = try piano([
            intoBar, repeated,
            bar(whole(60, to("<measures>1</measures><voices>1</voices>"))),
            bar(whole(62), whole(60, from("<measures>-1</measures><voices>-1</voices>")), end: true)
        ])
        #expect(pitches(earlier) == [62, 60, 62, 60, 62, 60, 62, 60, 62])

        // Left inside the bar that ends the section: its tie goes into the second voice of the same bar.
        let within = try piano([
            intoBar, repeated,
            bar(half(60, to("<voices>1</voices><fractions>1/2</fractions>")) + rest("half"),
                rest("half") + half(60, from("<voices>-1</voices><fractions>-1/2</fractions>")), end: true)
        ])
        #expect(pitches(within) == [62, 60, 62, 60, 60, 62, 60])
    }

    @Test("A hidden tie into another voice leaves nothing behind for a tie back two bars on")
    func hiddenTieLeftBehind() throws {
        let toSecond = #"<Spanner type="Tie"><Tie/><next><location><measures>1</measures><voices>1</voices>"#
            + "</location></next></Spanner>"
        let fromFirst = #"<Spanner type="Tie"><prev><location><measures>-1</measures><voices>-1</voices>"#
            + "</location></prev></Spanner>"
        let toFirst = #"<Spanner type="Tie"><Tie/><next><location><measures>1</measures><voices>-1</voices>"#
            + "</location></next></Spanner>"
        let fromSecond = #"<Spanner type="Tie"><prev><location><measures>-1</measures><voices>1</voices>"#
            + "</location></prev></Spanner>"
        func whole(_ extra: String) -> String {
            "<Chord><durationType>whole</durationType>\(notehead(60, extra: extra))</Chord>"
        }
        let document = try piano([
            bar(whole("<visible>0</visible>" + toSecond), wholeRest()),
            bar(wholeRest(), whole(fromFirst)),
            bar(wholeRest(), whole(toFirst)),
            bar(whole(fromSecond))
        ])
        // The key pressed in the third bar is still down in the fourth.
        #expect(document.playable.judgedNotes().map(\.start) == [4])
    }
}
