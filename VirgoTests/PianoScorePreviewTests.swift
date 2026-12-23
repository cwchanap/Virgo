//
//  PianoScorePreviewTests.swift
//  VirgoTests
//
//  Draws the debug piano preview in Light and Dark. Pass `TEST_RUNNER_VIRGO_SCREENSHOT_DIR` to also write PNGs.
//

#if DEBUG && os(macOS)
import Foundation
import SwiftUI
import Testing
@testable import Virgo

@Suite("Piano score preview", .serialized)
@MainActor
struct PianoScorePreviewTests {
    private var screenshotDirectory: URL? {
        guard let path = ProcessInfo.processInfo.environment["VIRGO_SCREENSHOT_DIR"], !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    @Test("The preview draws each sample's sheet in the ink of the appearance",
          arguments: PianoScorePreview.samples, [ColorScheme.light, ColorScheme.dark])
    func draws(name: String, scheme: ColorScheme) throws {
        #expect(PianoScorePreview.sample(name) != nil)
        let file = "piano-\(name)-\(scheme == .dark ? "dark" : "light").png"
        let raster = try rasterizeHostedView(
            PianoScorePreview(name: name),
            size: CGSize(width: 1200, height: 900),
            colorScheme: scheme,
            outputURL: screenshotDirectory?.appendingPathComponent(file)
        )

        // Dark ink on the white Light card, light ink on the Dark one. Only the inside of the card is counted, so
        // the note list, the title and the card's outline do not pass for notes. The colour space of the screen
        // shifts the exact values, so this asks only which side of the card's colour the ink is on.
        let inked = (80 ..< 500).reduce(0) { total, y in
            total + (30 ..< 900).count { x in
                let pixel = raster.pixel(at: y * raster.width + x)
                let channels = [pixel.red, pixel.green, pixel.blue]
                return channels.allSatisfy { scheme == .dark ? $0 > 180 : $0 < 96 }
            }
        }
        #expect(inked > 500)
    }
}
#endif
