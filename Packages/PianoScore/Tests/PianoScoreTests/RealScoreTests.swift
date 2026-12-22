import Foundation
import Testing
import PianoScore

@Suite("The ticket's scores")
struct RealScoreTests {
    private func counts(_ score: PlayableScore) -> [Int] {
        [score.judgedNotes().count, score.judgedNotes(for: .right).count, score.judgedNotes(for: .left).count]
    }

    @Test("morning-study plays its repeat and slows down both times", arguments: ["morning-study.mscz",
                                                                               "morning-study.mscx"])
    func morningStudy(name: String) throws {
        let score = try committedScore(name).playable
        #expect(counts(score) == [141, 57, 84])
        #expect(score.bars.compactMap(\.number) == [1, 2, 3, 4, 5, 6, 7, 8, 5, 6, 7, 8])
        #expect(score.tempoChanges.map { ($0.quarterNotesPerMinute * 100).rounded() / 100 } == [92, 72, 92, 72])
        let secondPass = score.bars.suffix(4)
        #expect(abs(secondPass[secondPass.startIndex].start - 22.319) < 0.001)
        #expect(abs(secondPass[secondPass.startIndex + 2].start - 27.536) < 0.001)
        #expect(abs(score.length - 34.203) < 0.001)
        // The second time through, bar 5 is at 92 again, not at the 72 that bar 7 left behind.
        #expect(score.tempoChanges[2].time == secondPass[secondPass.startIndex].start)
    }

    @Test("Reunion gives the same notes from the MuseScore 3 and MuseScore 4 files")
    func reunion() throws {
        let old = try committedScore("Reunion.mscz").playable
        let new = try committedScore("Reunion-musescore4.mscz").playable
        #expect(counts(old) == [343, 207, 136])
        #expect(counts(new) == [343, 207, 136])
        let oldNotes = old.judgedNotes(), newNotes = new.judgedNotes()
        #expect(oldNotes.map(\.pitch) == newNotes.map(\.pitch))
        #expect(oldNotes.map(\.hands) == newNotes.map(\.hands))
        #expect(oldNotes.map(\.start) == newNotes.map(\.start))
        // A short first bar has no number, and the bar after it is number 1.
        #expect(old.bars[0].number == nil)
        #expect(old.bars[1].number == 1)
        #expect(old.bars[0].length < old.bars[1].length)
    }

    @Test("The Goldberg score plays its repeats")
    func goldberg() throws {
        let score = try committedScore("open-goldberg-variations.mscz").playable
        // The number of bars MuseScore itself plays.
        #expect(score.bars.count == 2014)
        #expect(Set(score.bars.map(\.timeSignature)).count > 3)
        #expect(score.notes.contains { !$0.isJudged })
        #expect(score.notes.map(\.start) == score.notes.map(\.start).sorted())
    }
}
