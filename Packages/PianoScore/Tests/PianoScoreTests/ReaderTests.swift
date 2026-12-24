import Foundation
import Testing
import PianoScore

@Suite("Reading a score")
struct ReaderTests {
    private func error(_ data: Data, _ fileName: String) -> PianoScoreError? {
        do {
            _ = try PianoScoreDocument(data: data, fileName: fileName)
            return nil
        } catch {
            return error
        }
    }

    @Test("Both MuseScore extensions load", arguments: ["morning-study.mscz", "morning-study.mscx"])
    func extensionsLoad(name: String) throws {
        let document = try committedScore(name)
        #expect(document.title == "Study in G")
        #expect(document.composer == nil)
        #expect(document.playable.judgedNotes().count == 141)
        #expect(document.playable.hasTwoStaves)
    }

    @Test("The composer comes from the file")
    func composer() throws {
        #expect(try committedScore("Reunion.mscz").composer == "Marc Sabatella")
    }

    @Test("The extension is matched without regard to case")
    func upperCaseExtension() throws {
        let data = mscx([TestPart(staves: [[bar(chord(60, duration: "whole"))]])])
        #expect(error(data, "Test.MSCX") == nil)
    }

    @Test("MusicXML and other files are refused as unsupported",
          arguments: ["a.musicxml", "a.xml", "a.mxl", "a.mid", "a", "mscz"])
    func unsupported(name: String) {
        #expect(error(Data("<score-partwise/>".utf8), name) == .unsupportedFormat)
    }

    @Test("A MuseScore 1 or 2 file is refused as a format to save again", arguments: ["1.14", "2.06"])
    func oldMuseScore(version: String) throws {
        let data = mscx([TestPart(staves: [[bar(chord(60, duration: "whole"))]])])
        let old = try #require(String(data: data, encoding: .utf8))
            .replacingOccurrences(of: #"<museScore version="4.40">"#, with: "<museScore version=\"\(version)\">")
        #expect(error(Data(old.utf8), "old.mscx") == .unsupportedFormat)
    }

    @Test("A damaged file cannot be read", arguments: ["a.mscz", "a.mscx"])
    func damaged(name: String) {
        #expect(error(Data("not a score".utf8), name) == .unreadable)
    }

    @Test("A truncated file cannot be read")
    func truncated() throws {
        let url = try #require(Bundle.module.url(forResource: "morning-study.mscz", withExtension: nil,
                                                 subdirectory: "Scores"))
        let data = try Data(contentsOf: url)
        #expect(error(data.prefix(data.count / 2), "a.mscz") == .unreadable)
    }

    @Test("A file without a positive time division cannot be read", arguments: [0, -480])
    func division(value: Int) throws {
        let data = mscx([TestPart(staves: [[bar(chord(60, duration: "whole"))]])])
        let broken = try #require(String(data: data, encoding: .utf8))
            .replacingOccurrences(of: "<Division>480</Division>", with: "<Division>\(value)</Division>")
        #expect(error(Data(broken.utf8), "a.mscx") == .unreadable)
    }

    @Test("A damaged score is refused or read, and never crashes", arguments: [
        // Staves with different numbers of bars.
        [TestPart(staves: [[bar(chord(60)), bar(chord(62))], [bar(chord(48))]])],
        [TestPart(staves: [[bar(chord(60))], [bar(chord(48)), bar(chord(50))]])],
        // A part without staves, and staves without bars.
        [TestPart(staves: [])],
        [TestPart(staves: [[], []])],
        // A part without staves above the piano.
        [TestPart(name: "Violin", instrument: "violin", staves: []), TestPart(staves: [[bar(chord(60))]])],
        // A time signature of nothing on a part that is left out.
        [TestPart(name: "Flute", instrument: "flute", staves: [[bar(time(4, 0) + chord(72))]]),
         TestPart(staves: [[bar(chord(60))]])],
        // Numbers no real file has.
        [TestPart(staves: [[bar(time(4, 0) + chord(60)), bar(time(0, 4) + chord(62))]])],
        [TestPart(staves: [[bar(chord(60)), "<Measure><measureRepeatCount>-5</measureRepeatCount>"
            + "<voice>\(rest())</voice></Measure>"]])],
        [TestPart(staves: [[bar(chord(60, extra: "<staffMove>9</staffMove>")), bar(chord(62))]])]
    ])
    func impossible(parts: [TestPart]) {
        let document = try? PianoScoreDocument(data: mscx(parts), fileName: "a.mscx")
        _ = document?.sheet(width: 600)
    }

    @Test("A score with only drums is refused")
    func drumsOnly() {
        let drums = TestPart(name: "Drumset", instrument: "drumset", drums: true,
                             staves: [[bar(chord(38, duration: "whole"))]])
        #expect(error(mscx([drums]), "a.mscx") == .onlyDrums)
    }

    @Test("A score without notes is refused")
    func noNotes() {
        let silent = TestPart(staves: [[bar(wholeRest())], [bar(wholeRest())]])
        #expect(error(mscx([silent]), "a.mscx") == .noNotes)
    }

    @Test("A part with one staff has no hands")
    func oneStaff() throws {
        let document = try piano([bar(chord(60), chord(62))])
        #expect(!document.playable.hasTwoStaves)
        #expect(document.playable.judgedNotes().map(\.hands) == [[], []])
        #expect(document.playable.judgedNotes(for: .right).isEmpty)
        #expect(document.playable.judgedNotes(for: .left).isEmpty)
    }

    private func part(_ name: String, _ instrument: String, pitch: Int) -> TestPart {
        TestPart(name: name, instrument: instrument, staves: [[bar(chord(pitch, duration: "whole"))]])
    }

    private func chosenPitches(_ parts: [TestPart]) throws -> [UInt8] {
        try PianoScoreDocument(data: mscx(parts), fileName: "a.mscx").playable.notes.map(\.pitch)
    }

    @Test("A piano is taken before an organ, by instrument or by name")
    func pianoBeforeOrgan() throws {
        #expect(try chosenPitches([part("Organ", "organ", pitch: 60), part("Piano", "piano", pitch: 62)]) == [62])
        #expect(try chosenPitches([part("Organ", "organ", pitch: 60), part("Grand Piano", "x", pitch: 62)]) == [62])
        #expect(try chosenPitches([part("Organ", "organ", pitch: 60), part("Keys", "keyboard.piano", pitch: 62)])
            == [62])
    }

    @Test("A part without a staff above the piano does not stop it being read")
    func partWithoutStaff() throws {
        let empty = TestPart(name: "Violin", instrument: "violin", staves: [])
        #expect(try chosenPitches([empty, part("Piano", "piano", pitch: 62)]) == [62])
    }

    @Test("A renamed piano is still found by the name of its instrument")
    func renamedPiano() throws {
        var renamed = part("Accompaniment", "", pitch: 62)
        renamed.instrumentName = "Piano"
        #expect(try chosenPitches([part("Organ", "organ", pitch: 60), renamed]) == [62])
    }

    @Test("Another keyboard is taken before a part that is not one")
    func keyboardBeforeOthers() throws {
        #expect(try chosenPitches([part("Flute", "flute", pitch: 60), part("Organ", "organ", pitch: 62)]) == [62])
        #expect(try chosenPitches([part("A", "", pitch: 60), part("B", "harpsichord", pitch: 62)]) == [62])
    }

    @Test("With only unmarked parts the first one that is not drums is taken")
    func firstNotDrums() throws {
        var drums = part("Kit", "drumset", pitch: 38)
        drums.drums = true
        #expect(try chosenPitches([drums, part("A", "", pitch: 60), part("B", "", pitch: 62)]) == [60])
    }

    @Test("A gradual change on a part that is left out still slows the piano",
          arguments: [false, true], [false, true])
    func ritardandoOnRemovedPart(localMeter: Bool, emptyTopPart: Bool) throws {
        let slowing = #"<Spanner type="GradualTempoChange"><GradualTempoChange>"#
            + "<tempoChangeType>rallentando</tempoChangeType><tempoChangeFactor>0.5</tempoChangeFactor>"
            + "</GradualTempoChange><next><location><measures>1</measures></location></next></Spanner>"
        let slowed = #"<Spanner type="GradualTempoChange">"#
            + "<prev><location><measures>-1</measures></location></prev></Spanner>"
        // From the third beat of the first bar to the third beat of the second, where the piano starts nothing.
        // With a local time signature each of the violin's quarters fills two beats.
        let meter = localMeter
            ? "<TimeSig><sigN>2</sigN><sigD>4</sigD><stretchN>1</stretchN><stretchD>2</stretchD></TimeSig>"
            : time(4, 4)
        let half = chord(84, duration: localMeter ? "quarter" : "half")
        let strings = TestPart(name: "Violin", instrument: "violin", staves: [[
            bar(meter + half + slowing + half), bar(half + slowed + half), bar(half + half)
        ]])
        let held = chord(48, duration: "whole")
        let keys = TestPart(staves: [[bar(time(4, 4) + held), bar(held), bar(held)]])
        // A damaged file can also have a part with no staff above them all.
        let empty = TestPart(name: "Choir", instrument: "choir", staves: [])
        let parts = (emptyTopPart ? [empty] : []) + [strings, keys]
        let lengths = try PianoScoreDocument(data: mscx(parts), fileName: "a.mscx")
            .playable.bars.map(\.length)
        // The bar lengths of the violin's part played alone.
        #expect(lengths.count == 3)
        #expect(zip(lengths, [2.11, 3.54, 4]).allSatisfy { abs($0 - $1) < 0.01 })
    }

    @Test("A piano after a violin keeps the repeats and endings")
    func laterPartKeepsRepeats() throws {
        let volta = #"<Spanner type="Volta"><Volta><endings>1</endings></Volta>"#
            + "<next><location><measures>1</measures></location></next></Spanner>"
        let voltaEnd = #"<Spanner type="Volta"><prev><location><measures>-1</measures></location></prev></Spanner>"#
        // Only the top part carries the repeat signs and the ending, as MuseScore writes them.
        let violin = TestPart(name: "Violin", instrument: "violin", staves: [[
            bar(time(4, 4) + chord(72, duration: "whole")),
            bar(chord(72, duration: "whole"), start: true),
            bar(volta + chord(72, duration: "whole"), end: true),
            bar(voltaEnd + chord(72, duration: "whole"))
        ]])
        let pianoPart = TestPart(staves: [[60, 62, 64, 65].enumerated().map { index, pitch in
            bar((index == 0 ? time(4, 4) : "") + chord(pitch, duration: "whole"))
        }])
        let document = try PianoScoreDocument(data: mscx([violin, pianoPart]), fileName: "a.mscx")
        #expect(document.playable.notes.map(\.pitch) == [60, 62, 64, 62, 65])
        #expect(document.playable.bars.map(\.number) == [1, 2, 3, 2, 4])
    }
}
