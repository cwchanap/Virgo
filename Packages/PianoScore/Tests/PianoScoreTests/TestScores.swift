import Foundation
import Testing
import PianoScore
import SheetMusicZip

/// Loads one of the committed scores in `Scores/`.
func committedScore(_ name: String) throws -> PianoScoreDocument {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Scores"))
    return try PianoScoreDocument(data: try Data(contentsOf: url), fileName: name)
}

// MARK: - Small hand-written MuseScore 4 scores, one rule each

struct TestPart: Sendable {
    var name = "Piano"
    var instrument = "piano"
    var drums = false
    /// The instrument's own track name, which a part rename leaves alone.
    var instrumentName: String?
    /// For each staff, the XML of its bars.
    var staves: [[String]]
}

func mscx(_ parts: [TestPart]) -> Data {
    var xml = #"<?xml version="1.0" encoding="UTF-8"?>"#
    xml += #"<museScore version="4.40"><Score><Division>480</Division>"#
    var staffID = 0
    for part in parts {
        xml += "<Part>"
        for _ in part.staves {
            staffID += 1
            xml += #"<Staff id="\#(staffID)"><StaffType group="pitched"><name>stdNormal</name></StaffType></Staff>"#
        }
        xml += "<trackName>\(part.name)</trackName>"
        xml += #"<Instrument id="\#(part.instrument)"><longName>\#(part.name)</longName>"#
        if let name = part.instrumentName { xml += "<trackName>\(name)</trackName>" }
        if part.drums { xml += "<useDrumset>1</useDrumset>" }
        xml += "</Instrument></Part>"
    }
    staffID = 0
    for bars in parts.flatMap(\.staves) {
        staffID += 1
        xml += #"<Staff id="\#(staffID)">\#(bars.joined())</Staff>"#
    }
    xml += "</Score></museScore>"
    return Data(xml.utf8)
}

/// The score as a compressed MuseScore file.
func mscz(_ mscx: Data) throws -> Data {
    var zip = ZipWriter()
    try zip.add(path: "score.mscx", data: mscx)
    return zip.finish()
}

/// A score with one piano part.
func piano(_ staves: [String]...) throws -> PianoScoreDocument {
    try PianoScoreDocument(data: mscx([TestPart(staves: staves)]), fileName: "test.mscx")
}

func bar(_ voices: String..., start: Bool = false, end: Bool = false, attributes: String = "") -> String {
    var xml = "<Measure\(attributes)>"
    if start { xml += "<startRepeat/>" }
    if end { xml += "<endRepeat>2</endRepeat>" }
    xml += voices.map { "<voice>\($0)</voice>" }.joined()
    return xml + "</Measure>"
}

private let tonalPitchClasses = [14, 21, 16, 23, 18, 13, 20, 15, 22, 17, 24, 19]

func notehead(_ pitch: Int, extra: String = "") -> String {
    "<Note>\(extra)<pitch>\(pitch)</pitch><tpc>\(tonalPitchClasses[pitch % 12])</tpc></Note>"
}

func chord(_ pitches: Int..., duration: String = "quarter", extra: String = "") -> String {
    "<Chord><durationType>\(duration)</durationType>\(extra)\(pitches.map { notehead($0) }.joined())</Chord>"
}

func rest(_ duration: String = "quarter") -> String {
    "<Rest><durationType>\(duration)</durationType></Rest>"
}

func wholeRest(_ duration: String = "4/4") -> String {
    "<Rest><durationType>measure</durationType><duration>\(duration)</duration></Rest>"
}

func time(_ beats: Int, _ noteValue: Int) -> String {
    "<TimeSig><sigN>\(beats)</sigN><sigD>\(noteValue)</sigD></TimeSig>"
}

/// `quartersPerSecond` is what MuseScore stores; `text` is what it prints. A mark from MuseScore's palette
/// follows the tempo (`followText`), which is how its printed beat note is known.
func tempo(_ quartersPerSecond: Double, text: String) -> String {
    "<Tempo><tempo>\(quartersPerSecond)</tempo><followText>1</followText><text>\(text)</text></Tempo>"
}
