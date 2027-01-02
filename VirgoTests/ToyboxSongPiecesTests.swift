// VirgoTests/ToyboxSongPiecesTests.swift
import SwiftUI
import Testing
#if os(macOS)
import AppKit
#endif
@testable import Virgo

@Suite("Toybox song pieces")
struct ToyboxSongPiecesTests {
    // MARK: - ToyboxSongTint (pure, all platforms)

    /// Fixed literal SHA-256 first-byte vectors — hardcoded expected constants,
    /// never recomputed inside the test.
    @Test("SHA-256 vectors map fixed IDs to fixed candies")
    func fixedLiteralSHA256Vectors() {
        #expect(ToyboxSongTint.candy(for: nil) == .sun)
        #expect(ToyboxSongTint.candy(for: "") == .grape)
        #expect(ToyboxSongTint.candy(for: "song-001") == .mint)
        #expect(ToyboxSongTint.candy(for: "soukyuu_e_no_shouka") == .pink)
        #expect(ToyboxSongTint.candy(for: "thunder-beat") == .tomato)
        #expect(ToyboxSongTint.candy(for: "rock-anthem") == .sun)
        #expect(ToyboxSongTint.candy(for: "🥁-beat-140") == .sky)
        #expect(ToyboxSongTint.candy(for: "蒼穹への頌歌") == .tomato)
    }

    @Test("same catalog/imported key maps twice to the same candy")
    func stableAcrossCalls() {
        let id = "catalog-id-42"
        #expect(ToyboxSongTint.candy(for: id) == .mint)
        #expect(ToyboxSongTint.candy(for: id) == .mint)
    }

    @Test("palette order is the immutable foundations order")
    func paletteOrderIsImmutable() {
        #expect(ToyboxSongTint.palette == [.tomato, .mint, .sun, .sky, .pink, .grape])
        #expect(ToyboxSongTint.palette == ToyboxCandy.allCases)
    }

#if os(macOS)
    // MARK: - Hosted accessibility

    @MainActor
    @Test("hosted accessibility exposes preview, ring and pad labels")
    func hostedAccessibilityExposesLabels() {
        let viewport = CGSize(width: 900, height: 560)
        let dump = hostedAccessibilityLabels(of: Self.piecesCanvas(), viewport: viewport)
        let expected = [
            "Preview of Thunder Beat",
            "Stop preview of Electronic Pulse",
            "120 BPM",
            "Charts: Hard, Expert",
            "Easy, level 30",
            "Hard, level 70"
        ]
        for label in expected {
            #expect(
                dump.labels.contains(label),
                "missing accessibility label “\(label)”; tree exposed: \(dump.nodeKinds)"
            )
        }
    }

    /// Rings and pads carrying exactly the labels the test asserts.
    @MainActor
    private static func piecesCanvas() -> some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .center, spacing: 20) {
                ToyboxDrumRing(
                    bpm: 140,
                    tint: .tomato,
                    preview: ToyboxPreviewAction(
                        state: .idle,
                        accessibilityLabel: "Preview of Thunder Beat",
                        action: {}
                    )
                )
                ToyboxDrumRing(
                    bpm: 128,
                    tint: .sky,
                    preview: ToyboxPreviewAction(
                        state: .playing,
                        accessibilityLabel: "Stop preview of Electronic Pulse",
                        action: {}
                    )
                )
                ToyboxDrumRing(bpm: 120, tint: .sun, size: .compact)
            }
            ToyboxDifficultyPads(available: [.hard, .expert])
            ToyboxDifficultyPads(
                available: [.easy: 30, .hard: 70],
                onSelect: { _ in }
            )
        }
        .padding(24)
        .frame(width: 900, height: 560, alignment: .topLeading)
        .toyboxSurface()
    }

    // MARK: - Drum pictures

    @MainActor
    @Test("every drum has its own picture, on a light tile in Dark", arguments: [ColorScheme.light, .dark])
    func drumPictures(colorScheme: ColorScheme) throws {
        let theme = ToyboxTheme.resolve(colorScheme)
        let pictures = try DrumType.allCases.map { drum in
            try rasterizeHostedView(
                ToyboxDrumPicture(drum: drum, size: 60)
                    .frame(width: 80, height: 80)
                    .background(theme.card),
                size: CGSize(width: 80, height: 80),
                colorScheme: colorScheme
            )
        }
        for (index, picture) in pictures.enumerated() {
            let card = picture.pixel(at: 0)
            // Beside the picture, on the tile's left edge at half height.
            let scale = picture.width / 80
            let tile = picture.pixel(at: picture.height / 2 * picture.width + 13 * scale)
            #expect((channelDelta(tile, card) > 300) == (colorScheme == .dark))
            #expect(picture.count { channelDelta($0, tile) > 100 } > picture.pixelCount / 50)
            for other in pictures[..<index] {
                #expect(differingPixelFraction(picture, other) > 0.01)
            }
        }
    }

#if DEBUG
    // MARK: - Song pieces gallery (references the DEBUG-only gallery section)

    private static let gallerySize = CGSize(width: 1280, height: 1000)

    @MainActor
    @Test("song pieces gallery renders light and dark and writes labeled PNGs")
    func songPiecesGalleryRendersLightAndDarkWithPNGArtifacts() throws {
        let directory = Self.artifactDirectory()
        let lightURL = directory.appendingPathComponent("song-pieces-light.png")
        let darkURL = directory.appendingPathComponent("song-pieces-dark.png")
        let light = try Self.renderGallery(colorScheme: .light, outputURL: lightURL)
        let dark = try Self.renderGallery(colorScheme: .dark, outputURL: darkURL)

        // Nothing clips: all four 1px border edges are pure resolved ground
        // in BOTH schemes when content fits.
        for (bitmap, label) in [(light, "light"), (dark, "dark")] {
            let groundPixel = bitmap.pixel(at: 0)
            #expect(
                Self.borderPixels(of: bitmap).allSatisfy { channelDelta($0, groundPixel) <= 12 },
                "\(label) song pieces gallery content clipped at a canvas edge"
            )
        }

        let minimumInk = Int(Self.gallerySize.width * Self.gallerySize.height / 50)
        for (bitmap, label) in [(light, "light"), (dark, "dark")] {
            let background = bitmap.pixel(at: 0)
            let ink = bitmap.count { channelDelta($0, background) > 12 }
            #expect(ink > minimumInk, "\(label) render has no ink")
        }
        #expect(
            differingPixelFraction(light, dark) > 0.05,
            "song pieces gallery light and dark renders must differ"
        )

        for url in [lightURL, darkURL] {
            let data = try #require(try? Data(contentsOf: url), "missing PNG at \(url.path)")
            #expect(data.count > 8, "PNG at \(url.path) is empty")
        }
    }

    /// The gallery section with outer 20pt shadow clearance and an infinite
    /// ground-filled frame, so edge checks compare ground to ground.
    @MainActor
    private static func renderGallery(
        colorScheme: ColorScheme,
        outputURL: URL
    ) throws -> RasterBitmap {
        try rasterizeHostedView(
            ToyboxSongPiecesGallerySection()
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .toyboxSurface(),
            size: Self.gallerySize,
            colorScheme: colorScheme,
            outputURL: outputURL
        )
    }

    /// The four 1px canvas border edges: top and bottom rows, left and right columns.
    private static func borderPixels(of bitmap: RasterBitmap) -> [RasterPixel] {
        var pixels: [RasterPixel] = []
        let lastRowIndex = (bitmap.height - 1) * bitmap.width
        for x in 0..<bitmap.width {
            pixels.append(bitmap.pixel(at: x))
            pixels.append(bitmap.pixel(at: lastRowIndex + x))
        }
        for y in 0..<bitmap.height {
            pixels.append(bitmap.pixel(at: y * bitmap.width))
            pixels.append(bitmap.pixel(at: y * bitmap.width + bitmap.width - 1))
        }
        return pixels
    }

    /// Honors `TOYBOX_ARTIFACT_DIR` (xcodebuild forwards `TEST_RUNNER_`-prefixed
    /// env vars stripped of the prefix); falls back to a clean temp directory.
    private static func artifactDirectory() -> URL {
        if let custom = ProcessInfo.processInfo.environment["TOYBOX_ARTIFACT_DIR"], !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        return FileManager.default.temporaryDirectory
            .appendingPathComponent("toybox-artifacts", isDirectory: true)
    }
#endif // DEBUG
#endif // os(macOS)
}

#if os(macOS)
// MARK: - Pixel comparison helpers (file-private; shared shape with ToyboxActionsTests)

private func channelDelta(_ a: RasterPixel, _ b: RasterPixel) -> Int {
    abs(Int(a.red) - Int(b.red))
        + abs(Int(a.green) - Int(b.green))
        + abs(Int(a.blue) - Int(b.blue))
}

private func differingPixelFraction(_ a: RasterBitmap, _ b: RasterBitmap) -> Double {
    guard a.pixelCount == b.pixelCount, a.pixelCount > 0 else { return 1 }
    let differing = (0..<a.pixelCount).filter { channelDelta(a.pixel(at: $0), b.pixel(at: $0)) > 24 }.count
    return Double(differing) / Double(a.pixelCount)
}
#endif
