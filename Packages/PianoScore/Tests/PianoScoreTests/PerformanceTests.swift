import Foundation
import SwiftUI
import Testing
@testable import PianoScore

/// Timings of the longest score, against the trial's numbers on the same machine: 0.33 s to lay out and a median
/// of 3.2 ms to draw a row, both allowed half as much again. They depend on the machine, so they run only when
/// asked for: `PIANO_SCORE_TIMINGS=1 swift test -c release --filter PerformanceTests`.
@Suite("Timings", .enabled(if: ProcessInfo.processInfo.environment["PIANO_SCORE_TIMINGS"] != nil))
@MainActor
struct PerformanceTests {
    @Test("Laying out and drawing the Goldberg Variations")
    func goldberg() throws {
        let document = try committedScore("open-goldberg-variations.mscz")
        let clock = ContinuousClock()

        var laidOut: PianoSheet?
        let layout = clock.measure { laidOut = document.sheet(width: 1000) }
        let sheet = try #require(laidOut)

        let view = PianoSheetView(sheet: sheet, ink: .black)
        let times = sheet.systems.indices.map { index in
            let row = view.span(ofRow: index)
            let renderer = ImageRenderer(content: Canvas { context, _ in view.draw(row: index, in: context) }
                .frame(width: sheet.size.width, height: row.upperBound - row.lowerBound))
            return clock.measure { #expect(renderer.cgImage != nil) }
        }
        let median = times.sorted()[times.count / 2]

        print("layout \(layout), median row \(median) of \(times.count)")
        #expect(layout < .milliseconds(495))
        #expect(median < .microseconds(4800))
    }
}
