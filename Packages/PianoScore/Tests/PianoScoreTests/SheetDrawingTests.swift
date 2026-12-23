import CoreGraphics
import SwiftUI
import Testing
import PianoScore

/// The pixels of a drawn sheet, one point each.
private struct Raster {
    let width: Int
    let height: Int
    /// RGBA, premultiplied, top row first.
    let bytes: [UInt8]

    @MainActor
    init(_ sheet: PianoSheet, ink: Color, dimmedHand: PianoHand? = nil) throws {
        let renderer = ImageRenderer(content: PianoSheetView(sheet: sheet, ink: ink, dimmedHand: dimmedHand))
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        width = image.width
        height = image.height
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(
                      data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                      bytesPerRow: image.width * 4, space: space,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        try #require(drawn)
        bytes = pixels
    }

    /// Whether the two look the same. The renderer can differ by one step in a few bytes from run to run.
    func matches(_ other: Raster) -> Bool {
        width == other.width && height == other.height
            && zip(bytes, other.bytes).allSatisfy { abs(Int($0) - Int($1)) <= 2 }
    }

    func alpha(_ x: Int, _ y: Int) -> UInt8 { bytes[(y * width + x) * 4 + 3] }

    /// The strongest alpha inside a rectangle of the sheet.
    func maxAlpha(in rect: CGRect) -> UInt8 {
        var strongest: UInt8 = 0
        for y in max(0, Int(rect.minY)) ..< min(height, Int(rect.maxY.rounded(.up))) {
            for x in max(0, Int(rect.minX)) ..< min(width, Int(rect.maxX.rounded(.up))) {
                strongest = max(strongest, alpha(x, y))
            }
        }
        return strongest
    }

    /// The colour of the clearly inked pixels, with the alpha taken out.
    func inkColours() -> [SIMD3<Double>] {
        stride(from: 0, to: bytes.count, by: 4).compactMap { index in
            let alpha = Double(bytes[index + 3])
            guard alpha > 128 else { return nil }
            return SIMD3(Double(bytes[index]), Double(bytes[index + 1]), Double(bytes[index + 2])) / alpha
        }
    }
}

private let inkDark = Color(.sRGB, red: 0xF7 / 255, green: 0xF3 / 255, blue: 0xFF / 255)

@Suite("Drawing the sheet")
@MainActor
struct SheetDrawingTests {
    /// A two-staff score with a slur, a tie, a red note and a red tempo mark.
    private func colourful() throws -> PianoScoreDocument {
        let red = #"<color r="255" g="0" b="0" a="255"/>"#
        let mark = "<Tempo><tempo>2</tempo>\(red)<text>Allegro</text></Tempo>"
        let notes = mark + "<Chord><durationType>half</durationType>\(red)\(notehead(72, extra: red))</Chord>"
            + chord(74, duration: "half")
        return try piano([bar(notes), bar(chord(72, duration: "whole"))],
                         [bar(chord(48, duration: "whole")), bar(chord(48, duration: "whole"))])
    }

    @Test("The sheet is drawn in the ink it is given, and in nothing else")
    func ink() throws {
        let document = try colourful()
        let raster = try Raster(document.sheet(width: 600), ink: inkDark)
        let colours = raster.inkColours()
        #expect(colours.count > 500)
        #expect(colours.allSatisfy { abs($0.x - 0.969) < 0.05 && abs($0.y - 0.953) < 0.05 && $0.z > 0.95 })
        // The page itself is not painted.
        #expect(raster.alpha(0, 0) == 0)
    }

    @Test("Each notehead is drawn where the sheet says it is")
    func noteheads() throws {
        let document = try committedScore("morning-study.mscz")
        let sheet = document.sheet(width: 800)
        let raster = try Raster(sheet, ink: inkDark)
        let empty = sheet.noteFrames.values.filter { raster.maxAlpha(in: $0) < 200 }
        #expect(empty.isEmpty)
    }

    @Test("A dimmed hand is fainter and the other is not", arguments: PianoHand.allCases)
    func dimming(hand: PianoHand) throws {
        let document = try colourful()
        let sheet = document.sheet(width: 600)
        let plain = try Raster(sheet, ink: inkDark)
        let dimmed = try Raster(sheet, ink: inkDark, dimmedHand: hand)

        for note in document.playable.notes {
            for printed in note.printedIDs {
                let frame = try #require(sheet.noteFrames[printed])
                if note.hands == [hand] {
                    #expect(dimmed.maxAlpha(in: frame) < 110)
                    #expect(dimmed.maxAlpha(in: frame) > 40)
                } else {
                    #expect(abs(Int(dimmed.maxAlpha(in: frame)) - Int(plain.maxAlpha(in: frame))) <= 2)
                }
            }
        }
    }

    @Test("A note far towards the other staff is dimmed with its own hand",
          arguments: [(PianoHand.right, 40, 72), (PianoHand.left, 72, 100)])
    func farDimming(hand: PianoHand, upper: Int, lower: Int) throws {
        let document = try piano([bar(chord(upper, duration: "whole"))], [bar(chord(lower, duration: "whole"))])
        let sheet = document.sheet(width: 500)
        let dimmed = try Raster(sheet, ink: inkDark, dimmedHand: hand)

        for note in document.playable.notes {
            let frame = try #require(sheet.noteFrames[note.printedIDs[0]])
            #expect((dimmed.maxAlpha(in: frame) < 110) == (note.hands == [hand]))
        }
    }

    @Test("A grace note before a chord that crosses over stays with its own staff's hand")
    func graceBeforeCrossStaff() throws {
        let grace = "<Chord><durationType>eighth</durationType><acciaccatura/>\(notehead(72))</Chord>"
        let moved = chord(72, duration: "half", extra: "<staffMove>1</staffMove>")
        let document = try piano([bar(grace + moved + chord(65, duration: "half"))], [bar(wholeRest())])
        let notes = document.playable.notes
        #expect(notes.map(\.hands) == [[.right], [.left], [.right]])

        let sheet = document.sheet(width: 500)
        let dimmed = try Raster(sheet, ink: inkDark, dimmedHand: .left)
        for note in notes {
            let frame = try #require(sheet.noteFrames[note.printedIDs[0]])
            #expect((dimmed.maxAlpha(in: frame) < 110) == (note.hands == [.left]))
        }
    }

    @Test("On a three-staff part a middle staff that only rests is dimmed with the left hand")
    func restingMiddleStaff() throws {
        let sheet = try piano([bar(chord(72, duration: "whole"))], [bar(wholeRest())],
                              [bar(chord(72, duration: "whole"))]).sheet(width: 500)
        let dimmed = try Raster(sheet, ink: inkDark, dimmedHand: .left)
        #expect(dimmed.maxAlpha(in: sheet.systems[0].staffFrames[1]) < 110)
    }

    @Test("Stems reaching far above the first row and below the last stay on the sheet")
    func farStems() throws {
        func stemmed(_ pitch: Int, _ direction: String) -> String {
            let stem = "<StemDirection>\(direction)</StemDirection>"
            return String(repeating: "<Chord><durationType>quarter</durationType>\(stem)\(notehead(pitch))</Chord>",
                          count: 4)
        }
        let sheet = try piano([bar(stemmed(95, "up"))], [bar(stemmed(24, "down"))]).sheet(width: 500)
        let image = try Raster(sheet, ink: inkDark)
        let width = sheet.size.width
        #expect(image.maxAlpha(in: CGRect(x: 0, y: 0, width: width, height: 1)) == 0)
        #expect(image.maxAlpha(in: CGRect(x: 0, y: sheet.size.height - 1, width: width, height: 1)) == 0)
    }

    @Test("A one-staff part has no hand to dim")
    func oneStaff() throws {
        let sheet = try piano([bar(chord(72, duration: "whole"))]).sheet(width: 400)
        let plain = try Raster(sheet, ink: inkDark)
        let dimmed = try Raster(sheet, ink: inkDark, dimmedHand: .right)
        #expect(plain.matches(dimmed))
    }

    @Test("A note symbol written as a bare music-font character draws as the symbol")
    func bareSymbol() throws {
        func score(_ text: String) throws -> Raster {
            let document = try piano([bar(tempo(2, text: text) + chord(72, duration: "whole"))])
            return try Raster(document.sheet(width: 500), ink: inkDark)
        }
        let symbol = try score("<sym>metNoteQuarterUp</sym> = 120")
        let bare = try score("\u{ECA5} = 120")
        #expect(bare.matches(symbol))
    }
}
