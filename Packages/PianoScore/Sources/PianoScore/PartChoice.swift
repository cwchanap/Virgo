import SheetMusicCore

/// Picks the part to play: a piano, else another keyboard, else the first part that is not drums.
enum PartChoice {
    private static let keyboards = ["keyboard", "organ", "harpsichord", "clavi", "celesta", "synth", "accordion"]

    /// The score with every other part removed.
    static func pianoOnly(_ score: Score) throws(PianoScoreError) -> Score {
        let parts = Array(score.parts)
        let pitched = parts.indices.filter { !parts[$0].instrument.useDrumset }
        guard let chosen = pitched.first(where: { isMarked(parts[$0], as: ["piano"]) })
            ?? pitched.first(where: { isMarked(parts[$0], as: keyboards) })
            ?? pitched.first
        else { throw parts.isEmpty ? .noNotes : .onlyDrums }

        // The library's own edit, because it moves the repeat signs and endings of a removed top part onto the
        // part that stays. From the last part to the first, so the indices still to go do not shift.
        let editor = ScoreEditor(score: score)
        for index in parts.indices.reversed() where index != chosen {
            do {
                try editor.apply(RemovePart(partIndex: index))
            } catch {
                throw .unreadable
            }
        }
        return editor.score
    }

    /// Whether the part's instrument or one of its names says it is one of `words`.
    private static func isMarked(_ part: Part, as words: [String]) -> Bool {
        [part.instrument.id, part.trackName, part.instrument.longName]
            .compactMap { $0?.lowercased() }
            .contains { name in words.contains { name.contains($0) } }
    }
}
