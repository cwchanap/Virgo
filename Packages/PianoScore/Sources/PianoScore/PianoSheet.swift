import Foundation
import SheetMusicCore
import SheetMusicLayout
import SheetMusicLayoutApple
import SheetMusicUI

/// A score laid out for one width. Every position is in the sheet's own coordinates, from its top left.
public struct PianoSheet: Sendable {
    /// One row of music.
    public struct System: Sendable {
        public let frame: CGRect
        /// The five lines of each staff, top staff first.
        public let staffFrames: [CGRect]
        /// The height that parts the two hands: between the noteheads of the top staff and those below it.
        let split: CGFloat
    }

    public let size: CGSize
    public let systems: [System]
    /// The notehead of every printed note and grace note.
    public let noteFrames: [PrintedNoteID: CGRect]
    public let barFrames: [PrintedBarID: CGRect]
    let document: LayoutDocument
    /// How far the library's layout sits below the top of the sheet.
    let margin: CGFloat
}

extension PianoScoreDocument {
    /// Lays the sheet out for a width in points. It changes nothing, so it can run off the main thread.
    public func sheet(width: CGFloat) -> PianoSheet {
        PianoSheet(score: score, width: width)
    }
}

extension PianoSheet {
    private static let staffSize: CGFloat = 28

    init(score: Score, width: CGFloat) {
        _ = SheetMusicLayoutApple.install
        var options = ScoreViewOptions()
        options.staffSize = Self.staffSize
        options.includeTitleFrame = false
        // The file's own line breaks are for its own page width.
        options.breakPolicy = .ignoreAll
        options.measureNumbers = .everyMeasure
        options.hidesEmptyStaves = false
        let document = LayoutEngine.layout(score: Self.withMusicSymbols(score), options: options,
                                           availableWidth: width)

        let space = document.metrics.sp
        // The library's height leaves out the stems that reach past the first and last rows.
        let margin = 4 * space
        var systems: [System] = []
        var noteFrames: [PrintedNoteID: CGRect] = [:]
        var barFrames: [PrintedBarID: CGRect] = [:]
        for system in document.systems {
            let corner = CGPoint(x: system.origin.x, y: system.origin.y + margin)
            let staffFrames = system.staffOrigins.map { origin in
                CGRect(x: corner.x + origin.x, y: corner.y + origin.y,
                       width: system.size.width - origin.x, height: 4 * space)
            }
            var heads: [PrintedNoteID: CGRect] = [:]
            var split: CGFloat = 0
            if let top = staffFrames.first, let bottom = staffFrames.last {
                for measure in system.measures {
                    let base = CGPoint(x: corner.x + measure.origin.x, y: corner.y + measure.origin.y)
                    barFrames[PrintedBarID(index: measure.measureIndex)] = CGRect(
                        x: base.x, y: top.minY, width: measure.width, height: bottom.maxY - top.minY)
                    for element in measure.elements {
                        Self.addNoteheads(of: element, at: base, space: space, into: &heads)
                    }
                }
                let upper = heads.filter { Self.staff(drawing: $0.key, in: score) <= 0 }.map(\.value.maxY)
                let lower = heads.filter { Self.staff(drawing: $0.key, in: score) > 0 }.map(\.value.minY)
                // The left hand starts at the second staff, which may have no notehead of its own here.
                let leftTop = staffFrames[min(1, staffFrames.count - 1)].minY
                split = (upper.reduce(top.maxY, max) + lower.reduce(leftTop, min)) / 2
            }
            noteFrames.merge(heads) { $1 }
            systems.append(System(frame: CGRect(origin: corner, size: system.size),
                                  staffFrames: staffFrames, split: split))
        }
        self.init(size: CGSize(width: document.size.width, height: document.size.height + 2 * margin),
                  systems: systems, noteFrames: noteFrames, barFrames: barFrames, document: document, margin: margin)
    }

    /// The staff a note is drawn on. For a note that crosses over, it is not the one it is written in.
    private static func staff(drawing note: PrintedNoteID, in score: Score) -> Int {
        switch note.source {
        case let .note(id):
            let element = VoiceElementID(staff: id.staff, measureIndex: id.measureIndex, voiceIndex: id.voiceIndex,
                                         elementIndex: id.elementIndex)
            guard case let .chord(chord) = score[element] else { return id.staff.staffIndexInPart }
            return id.staff.staffIndexInPart + chord.staffMove
        case let .grace(id):
            // A grace note stays on its own staff, also before a chord that crosses over.
            return id.parent.staff.staffIndexInPart
        }
    }

    private static func addNoteheads(
        of element: LayoutElement, at base: CGPoint, space: CGFloat, into frames: inout [PrintedNoteID: CGRect]
    ) {
        func frame(_ origin: CGPoint, _ magnification: CGFloat) -> CGRect {
            let size = CGSize(width: 1.18 * space * magnification, height: space * magnification)
            return CGRect(x: base.x + origin.x - size.width / 2, y: base.y + origin.y - size.height / 2,
                          width: size.width, height: size.height)
        }
        switch element {
        case let .chord(notes, _, _, _, _, _, _, _, _, _, magnification):
            for note in notes {
                frames[PrintedNoteID(source: .note(note.noteID))] = frame(note.origin, magnification)
            }
        case let .graceChord(notes, _, _, _, _, _, magnification, _):
            for note in notes {
                guard let id = note.graceNoteID else { continue }
                frames[PrintedNoteID(source: .grace(id))] = frame(note.origin, magnification)
            }
        default:
            break
        }
    }

    /// MuseScore 2 and 3 can write the note of a tempo mark as a bare music-font character, which the text font
    /// cannot draw. Such a mark is set in the music font, as MuseScore 4 writes it.
    private static func withMusicSymbols(_ score: Score) -> Score {
        var copy = score
        for measure in copy.systemMeasures.indices {
            copy.systemMeasures.updateValue(at: measure) { systemMeasure in
                for index in systemMeasure.elements.indices {
                    systemMeasure.elements.updateValue(at: index) { positioned in
                        guard case var .tempo(tempo) = positioned.element, let text = tempo.text,
                              text.unicodeScalars.contains(where: { (0xE000 ... 0xF8FF).contains($0.value) }),
                              isPlain(tempo.preservedTextMarkup)
                        else { return }
                        tempo.preservedTextMarkup = PreservedTextMarkup(
                            content: [.element(.init(name: "font", attributes: ["face": "ScoreText"])),
                                      .characters(text)],
                            derivedText: text)
                        positioned.element = .tempo(tempo)
                    }
                }
            }
        }
        return copy
    }

    private static func isPlain(_ markup: PreservedTextMarkup?) -> Bool {
        markup?.content.allSatisfy { if case .characters = $0 { true } else { false } } ?? true
    }
}
