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
        guard isWellFormed(parts[chosen]), parts.allSatisfy(hasRealTimeSignatures) else { throw .unreadable }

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
        var kept = editor.score
        // MuseScore writes "do not count this bar" on the top staff of the score only, and `RemovePart` drops it.
        let uncounted = parts[0].staves.first?.measures.map(\.irregular) ?? []
        kept.parts.updateValue(at: 0) { part in
            part.staves.updateValue(at: 0) { staff in
                for (index, value) in zip(staff.measures.indices, uncounted) {
                    staff.measures[index].irregular = value
                }
            }
        }
        return kept
    }

    /// What no MuseScore file has but a damaged one can: staves with different numbers of bars, which are read
    /// bar by bar together.
    private static func isWellFormed(_ part: Part) -> Bool {
        Set(part.staves.map(\.measures.count)).count == 1
    }

    /// A damaged file can also have a time signature of nothing. The library cannot work with one, even on a part
    /// that is about to be left out.
    private static func hasRealTimeSignatures(_ part: Part) -> Bool {
        part.staves.flatMap(\.measures).flatMap(\.voices).flatMap(\.elements).allSatisfy { element in
            guard case let .timeSignature(signature) = element else { return true }
            return signature.numerator > 0 && signature.denominator > 0
        }
    }

    /// Whether the part's instrument or one of its names says it is one of `words`.
    private static func isMarked(_ part: Part, as words: [String]) -> Bool {
        [part.instrument.id, part.trackName, part.instrument.longName, part.instrument.trackName]
            .compactMap { $0?.lowercased() }
            .contains { name in words.contains { name.contains($0) } }
    }
}
