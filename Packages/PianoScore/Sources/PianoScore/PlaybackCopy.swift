import SheetMusicCore

/// The score as it is played, which the written one is not: no D.C. or D.S. jumps, no time taken by fermatas and
/// breaths, and the changes below that make the library play repeats and endings as MuseScore does. The sheet is
/// drawn from the written score.
enum PlaybackCopy {
    static func of(_ score: Score) -> Score {
        var copy = score
        // The library reads bar lengths off the top part, and a damaged file can have one with no staff.
        copy.parts = IdentifiedArray(copy.parts.filter { !$0.staves.isEmpty })
        restoreTempos(&copy)
        for partIndex in copy.parts.indices {
            copy.parts.updateValue(at: partIndex) { part in
                for staffIndex in part.staves.indices {
                    part.staves.updateValue(at: staffIndex) { staff in
                        closeEndings(&staff)
                        for measure in staff.measures.indices {
                            staff.measures[measure].jumps = []
                            staff.measures[measure].markers = []
                            for voice in staff.measures[measure].voices.indices {
                                for element in staff.measures[measure].voices[voice].elements.indices {
                                    staff.measures[measure].voices[voice].elements.updateValue(at: element) {
                                        takeNoTime(&$0)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        return copy
    }

    private static func endings(_ bar: Measure) -> [Spanner] {
        bar.voices.flatMap(\.elements).compactMap { element in
            guard case let .spanner(spanner) = element, spanner.kind == .volta,
                  !spanner.voltaEndings.isEmpty else { return nil }
            return spanner
        }
    }

    /// After an ending that closes with a repeat sign, MuseScore goes back to the tempo from before the ending.
    /// A gradual change is not undone, as it is worked out after the marks. MuseScore 4.4 drops the return in a
    /// score with any gradual line; this keeps it.
    private static func restoreTempos(_ score: inout Score) {
        let bars = Array(score.parts[0].staves[0].measures)
        // The marks as written: those put back here do not belong to an ending.
        let written = Array(score.systemMeasures.values)
        func isMark(_ positioned: PositionedSystemElement) -> Bool {
            if case let .tempo(tempo) = positioned.element { tempo.playsBack } else { false }
        }
        // The tempo gone back to, by the bar it starts in: the next ending there goes back to it too.
        var putBack: [Int: Tempo] = [:]
        for (start, bar) in bars.enumerated() {
            for ending in endings(bar) {
                let next = start + max(1, ending.nextMeasuresOffset)
                guard next < min(bars.count, written.count), bars[next - 1].endRepeatCount != nil,
                      written[start ..< next].contains(where: { $0.elements.contains(where: isMark) })
                else { continue }
                let tempo = putBack[start] ?? {
                    let timed = PlayableScoreBuilder.writtenInBarTime(score)
                    let before = timed.resolvedTempoMap().point(inForceAtMeasure: start, tickInMeasure: -1)
                    return Tempo(beatsPerSecond: before?.beatsPerSecond ?? ResolvedTempoMap.defaultBeatsPerSecond,
                                 beatNote: before?.beatNote ?? .quarter, beatDots: before?.beatDots ?? 0)
                }()
                putBack[next] = tempo
                guard !written[next].elements.contains(where: { isMark($0) && $0.position == .start })
                else { continue }
                score.systemMeasures.updateValue(at: next) { measure in
                    let restored = PositionedSystemElement(position: .start, element: .tempo(tempo))
                    measure.elements = IdentifiedArray([restored] + Array(measure.elements))
                }
            }
        }
    }

    /// MuseScore leaves out exactly the bars under a closed ending, one with a hook at its end. The library also
    /// leaves out the bar after it, losing that bar or the repeat sign on it. An ending that every pass takes,
    /// put on that bar, ends the one before it in time. It exists only in this playing copy.
    private static func closeEndings(_ staff: inout Staff) {
        let bars = Array(staff.measures)
        let everyPass = Spanner(kind: .volta, rawType: "Volta", nextMeasuresOffset: 1, voltaEndings: Array(1 ... 64))
        for (index, bar) in bars.enumerated() {
            for ending in endings(bar) where (ending.lineProperties?.endHook ?? Spanner.LineHookType.none) != .none {
                let next = index + max(1, ending.nextMeasuresOffset)
                guard bars.indices.contains(next), endings(bars[next]).isEmpty, !bars[next].voices.isEmpty
                else { continue }
                // Added at the end, because a note is found again by its place in the voice.
                let elements = staff.measures[next].voices[0].elements
                staff.measures[next].voices[0].elements = IdentifiedArray(Array(elements) + [.spanner(everyPass)])
            }
        }
    }

    private static func takeNoTime(_ element: inout VoiceElement) {
        switch element {
        case var .fermata(fermata):
            fermata.timeStretch = 1
            element = .fermata(fermata)
        case var .breath(breath):
            breath.pause = 0
            element = .breath(breath)
        default:
            break
        }
    }
}
