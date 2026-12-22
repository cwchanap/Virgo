import Foundation
import Testing
import PianoScore

@Suite("Laying out the sheet")
struct SheetTests {
    static let realScores = ["morning-study.mscz", "Reunion.mscz", "Reunion-musescore4.mscz",
                             "open-goldberg-variations.mscz"]

    @Test("Every played note and bar has its place on the sheet, and no row is too wide",
          arguments: realScores, [CGFloat(600), 1100])
    func framesEverything(name: String, width: CGFloat) throws {
        let document = try committedScore(name)
        let sheet = document.sheet(width: width)
        let page = CGRect(origin: .zero, size: sheet.size)

        let missingNotes = document.playable.notes.flatMap(\.printedIDs).filter { sheet.noteFrames[$0] == nil }
        #expect(missingNotes.isEmpty)
        let missingBars = document.playable.bars.filter { sheet.barFrames[$0.printedID] == nil }
        #expect(missingBars.isEmpty)
        #expect(sheet.noteFrames.values.allSatisfy { page.contains($0.origin) })
        #expect(sheet.barFrames.values.allSatisfy { page.insetBy(dx: -0.5, dy: -0.5).contains($0) })
        #expect(sheet.systems.allSatisfy { $0.frame.maxX <= width + 0.5 })
        #expect(sheet.systems.allSatisfy { system in
            system.staffFrames.count == 2 && system.staffFrames.allSatisfy { system.frame.contains($0) }
        })
    }

    /// Four bars with a right hand note on each beat and a whole note in the left.
    private func fourBars() throws -> PianoScoreDocument {
        let right = (0 ..< 4).map { index in
            bar(chord(72 + index) + chord(72) + chord(72) + chord(72))
        }
        let left = (0 ..< 4).map { _ in bar(chord(72, duration: "whole")) }
        return try piano(right, left)
    }

    @Test("Each note is drawn in its bar, on its hand's staff", arguments: [CGFloat(320), 1200])
    func places(width: CGFloat) throws {
        let document = try fourBars()
        let sheet = document.sheet(width: width)

        for note in document.playable.notes {
            let bar = try #require(sheet.barFrames[document.playable.bars[note.barID].printedID])
            let system = try #require(sheet.systems.first { $0.frame.contains(CGPoint(x: bar.midX, y: bar.midY)) })
            for (printed, staff) in zip(note.printedIDs, note.hands.sorted { $0 == .right && $1 == .left }) {
                let frame = try #require(sheet.noteFrames[printed])
                #expect(bar.minX <= frame.midX && frame.midX <= bar.maxX)
                let lines = system.staffFrames[staff == .right ? 0 : 1]
                // C5 sits in the third space from the bottom of a treble staff, D5 on the line above it.
                if let below = [72: 10.5, 74: 7][note.pitch] {
                    #expect(abs(frame.midY - lines.minY - below) < 0.01)
                }
                #expect(frame.midY >= lines.minY && frame.midY <= lines.maxY)
                #expect(abs(lines.height - 28) < 0.01)
                #expect(abs(frame.height - 7) < 0.01)
            }
        }
    }

    @Test("A narrow sheet moves the last bar to another row")
    func rows() throws {
        let document = try fourBars()
        let last = try #require(document.playable.bars.last).printedID
        func row(width: CGFloat) throws -> Int {
            let sheet = document.sheet(width: width)
            let bar = try #require(sheet.barFrames[last])
            return try #require(sheet.systems.firstIndex { $0.frame.contains(CGPoint(x: bar.midX, y: bar.midY)) })
        }
        #expect(try row(width: 1200) == 0)
        #expect(try row(width: 320) > 0)
    }

    @Test("A key both hands play has a notehead on each staff")
    func sharedKey() throws {
        let document = try piano([bar(chord(72, duration: "whole"))], [bar(chord(72, duration: "whole"))])
        let note = try #require(document.playable.notes.first)
        #expect(note.printedIDs.count == 2)
        let frames = try note.printedIDs.map { try #require(document.sheet(width: 800).noteFrames[$0]) }
        #expect(frames[0].midY < frames[1].midY)
    }

    @Test("A row where one hand only rests keeps both staves")
    func emptyHand() throws {
        let document = try piano([bar(chord(72, duration: "whole"))], [bar(wholeRest())])
        #expect(document.sheet(width: 800).systems.allSatisfy { $0.staffFrames.count == 2 })
    }

    @Test("A repeated-bar sign keeps a place for its bar, and its notes stay where they are printed")
    func repeatedBar() throws {
        let sign = "<MeasureRepeat><subtype>1</subtype><durationType>measure</durationType>"
            + "<duration>4/4</duration></MeasureRepeat>"
        let document = try piano([
            bar(chord(72, duration: "whole")),
            "<Measure><measureRepeatCount>1</measureRepeatCount><voice>\(sign)</voice></Measure>"
        ])
        let sheet = document.sheet(width: 800)
        let bars = document.playable.bars
        let first = try #require(sheet.barFrames[bars[0].printedID])
        let second = try #require(sheet.barFrames[bars[1].printedID])
        #expect(second.minX >= first.maxX - 0.5)
        let printed = try #require(document.playable.notes[1].printedIDs.first)
        let frame = try #require(sheet.noteFrames[printed])
        #expect(frame.midX < first.maxX)
    }

    @Test("The sheet can be laid out away from the main thread")
    func offMainThread() async throws {
        let document = try fourBars()
        let sheet = await Task.detached { document.sheet(width: 800) }.value
        #expect(sheet.noteFrames.count == document.sheet(width: 800).noteFrames.count)
    }
}
