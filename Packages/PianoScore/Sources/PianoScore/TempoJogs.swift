import Foundation
import SheetMusicCore
import SheetMusicMSCX
import SheetMusicZip

/// The library places a tempo mark by adding the written values before it to the `<location>` jogs, which are in the
/// bar's time. On a staff with a local time signature the two differ, and a jog back and forth around a mark leaves
/// no trace in its model. So the file is read once more, for timing only, with each mark carrying its jog.
enum TempoJogs {
    private static let tag = "pianoScoreJog"

    /// The score with every tempo mark's jog written into it, or `nil` where no mark has one.
    static func read(_ data: Data, fileName: String) throws -> Score? {
        let mscx = try mainEntry(data, fileName: fileName)
        let reader = Reader()
        let parser = XMLParser(data: mscx)
        parser.delegate = reader
        parser.parse()
        let xml = String(bytes: mscx, encoding: .utf8) ?? ""
        // The tag as written: XML allows a space or attributes in it.
        let opening = /<Tempo(\s[^>]*)?>/
        guard reader.jogs.contains(where: { $0.numerator != 0 }), xml.ranges(of: opening).count == reader.jogs.count
        else { return nil }
        var jogs = reader.jogs.makeIterator()
        let marked = xml.replacing(opening) { match in
            let jog = jogs.next() ?? Fraction(numerator: 0, denominator: 1)
            return "\(match.0)<\(tag)>\(jog.numerator)/\(jog.denominator)</\(tag)>"
        }
        return try MSCXParser.parse(Data(marked.utf8))
    }

    /// The jog written into a mark by `read`.
    static func jog(of element: SystemElement) -> Fraction {
        guard case let .tempo(tempo) = element,
              let text = tempo.preservedMarkup.first(where: { $0.name == tag })?.text
        else { return Fraction(numerator: 0, denominator: 1) }
        return fraction(text)
    }

    private static func fraction(_ text: String) -> Fraction {
        let parts = text.split(separator: "/").compactMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        guard parts.count == 2, parts[1] > 0 else { return Fraction(numerator: 0, denominator: 1) }
        return Fraction(numerator: parts[0], denominator: parts[1])
    }

    /// The score's XML, picked from a compressed file as the library picks it.
    private static func mainEntry(_ data: Data, fileName: String) throws -> Data {
        guard (fileName as NSString).pathExtension.lowercased() == "mscz" else { return data }
        let archive = try ZipReader(data: data)
        let others = archive.entries.keys.filter { !$0.contains("/") && $0.lowercased().hasSuffix(".mscx") }
        return try archive.read(path: archive.contains(path: "score.mscx") ? "score.mscx" : others.min() ?? "")
    }

    /// For each `<Tempo>` of the file, in file order, how far its voice had jogged when it was written.
    private final class Reader: NSObject, XMLParserDelegate {
        private(set) var jogs: [Fraction] = []
        private var jog = Fraction(numerator: 0, denominator: 1)
        private var path: [String] = []
        private var text = ""

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                    qualifiedName: String?, attributes: [String: String]) {
            if name == "voice" { jog = Fraction(numerator: 0, denominator: 1) }
            if name == "Tempo" { jogs.append(jog) }
            path.append(name)
            text = ""
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            text += string
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            path.removeLast()
            // The ends of a line are locations too, but only a voice's own jog moves its place.
            if name == "fractions", path.suffix(2) == ["voice", "location"] { jog += TempoJogs.fraction(text) }
        }
    }
}
