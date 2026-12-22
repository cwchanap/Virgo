import SwiftUI
import Testing
import PianoScore

@Test("The public module reads, plays and draws a score through ordinary import")
@MainActor
func packageImports() throws {
    let data = mscx([TestPart(staves: [[bar(chord(60))], [bar(chord(48))]])])
    let document = try PianoScoreDocument(data: data, fileName: "Boundary.MSCX")
    #expect(document.title == nil)
    #expect(document.composer == nil)

    let score: PlayableScore = document.playable
    let note: PlayableNote = try #require(score.judgedNotes(for: .right).first)
    let playedBar: PlayedBar = try #require(score.bars.first)
    let signature: PianoTimeSignature = playedBar.timeSignature
    let change: PianoTempoChange = try #require(score.tempoChanges.first)
    let unit: PianoBeatUnit = change.beatUnit
    #expect(note.hands == [PianoHand.right])
    #expect(signature.beats == 4)
    #expect(unit.noteValue == 4)

    let sheet: PianoSheet = document.sheet(width: 500)
    let system: PianoSheet.System = try #require(sheet.systems.first)
    #expect(system.staffFrames.count == 2)
    #expect(sheet.noteFrames[try #require(note.printedIDs.first)] != nil)
    #expect(sheet.barFrames[playedBar.printedID] != nil)
    _ = PianoSheetView(sheet: sheet, ink: .black, dimmedHand: .left)

    #expect(PianoScoreError.unreadable != .noNotes)
}
