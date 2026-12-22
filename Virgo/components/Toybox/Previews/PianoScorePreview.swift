// Virgo/components/Toybox/Previews/PianoScorePreview.swift
#if DEBUG
import PianoScore
import SwiftUI

/// DEBUG-only look at the PianoScore package, next to the Toybox gallery: one bundled MuseScore file, its sheet
/// and its notes with their times. Reachable only from Xcode previews and hosted tests.
struct PianoScorePreview: View {
    /// In `PreviewContent`, which archives leave out. One saved by MuseScore 4, one by MuseScore 3.
    static let samples = ["morning-study", "Reunion"]

    private static let noteListWidth: CGFloat = 220
    private static let spacing: CGFloat = 16

    @Environment(\.colorScheme) private var colorScheme
    let name: String

    static func sample(_ name: String) -> PianoScoreDocument? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "mscz"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? PianoScoreDocument(data: data, fileName: url.lastPathComponent)
    }

    var body: some View {
        if let document = Self.sample(name) {
            GeometryReader { geometry in
                HStack(alignment: .top, spacing: Self.spacing) {
                    sheet(of: document, width: geometry.size.width - Self.noteListWidth - 4 * Self.spacing)
                    notes(of: document.playable)
                        .frame(width: Self.noteListWidth)
                }
                .padding(Self.spacing)
            }
            .toyboxSurface()
        } else {
            Text("\(name).mscz is not in the bundle")
        }
    }

    private func sheet(of document: PianoScoreDocument, width: CGFloat) -> some View {
        ScrollView {
            VStack(alignment: .leading) {
                Text([document.title ?? name, document.composer].compactMap { $0 }.joined(separator: " · "))
                    .font(ToyboxType.cardTitle)
                ToyboxCard(padding: Self.spacing) {
                    PianoSheetView(sheet: document.sheet(width: max(200, width - 2 * Self.spacing)),
                                   ink: ToyboxTheme.resolve(colorScheme).ink)
                }
            }
            .padding(.bottom, Self.spacing)
        }
        .frame(width: max(200, width))
    }

    private func notes(of score: PlayableScore) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading) {
                ForEach(score.notes) { note in
                    Text(Self.line(for: note))
                        .font(ToyboxType.caption.monospacedDigit())
                }
            }
        }
    }

    /// Pitch, hand and time, such as `C♯4  R  2.61 s`.
    private static func line(for note: PlayableNote) -> String {
        let names = ["C", "C♯", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"]
        let pitch = "\(names[Int(note.pitch) % 12])\(Int(note.pitch) / 12 - 1)"
        let hands = note.hands.sorted { $0 == .right && $1 == .left }.map { $0 == .right ? "R" : "L" }
        let grace = note.isJudged ? "" : "  grace"
        return "\(pitch)  \(hands.joined(separator: "+"))  \(String(format: "%.2f", note.start)) s\(grace)"
    }
}

#Preview("Piano score, Light") {
    PianoScorePreview(name: "morning-study")
        .frame(width: 1200, height: 800)
        .preferredColorScheme(.light)
}

#Preview("Piano score, Dark, MuseScore 3 file") {
    PianoScorePreview(name: "Reunion")
        .frame(width: 1200, height: 800)
        .preferredColorScheme(.dark)
}
#endif
