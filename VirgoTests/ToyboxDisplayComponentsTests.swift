// VirgoTests/ToyboxDisplayComponentsTests.swift
import SwiftUI
import Testing
@testable import Virgo

@Suite("Toybox display components")
struct ToyboxDisplayComponentsTests {
    // MARK: - ToyboxProgressMath (pure, all platforms)

    @Test("clamped pins NaN, negatives and overflow into [0, 1]")
    func clampedBounds() {
        #expect(ToyboxProgressMath.clamped(-0.5) == 0)
        #expect(ToyboxProgressMath.clamped(0) == 0)
        #expect(ToyboxProgressMath.clamped(0.456) == 0.456)
        #expect(ToyboxProgressMath.clamped(1.0) == 1)
        #expect(ToyboxProgressMath.clamped(1.5) == 1)
        #expect(ToyboxProgressMath.clamped(Double.nan) == 0)
        #expect(ToyboxProgressMath.clamped(-Double.infinity) == 0)
        #expect(ToyboxProgressMath.clamped(Double.infinity) == 1)
    }

    @Test("percentage rounds the clamped value to whole percent")
    func percentageRoundsClampedValue() {
        #expect(ToyboxProgressMath.percentage(-0.5) == 0)
        #expect(ToyboxProgressMath.percentage(0) == 0)
        #expect(ToyboxProgressMath.percentage(0.456) == 46)
        #expect(ToyboxProgressMath.percentage(1.0) == 100)
        #expect(ToyboxProgressMath.percentage(1.5) == 100)
        #expect(ToyboxProgressMath.percentage(Double.nan) == 0)
    }

    // MARK: - Judgment badge inputs (pure, all platforms)

    @Test("all four judgments map to distinct colors with non-empty labels")
    func judgmentColorsAndLabels() {
        let accuracies: [TimingAccuracy] = [.perfect, .great, .good, .miss]
        #expect(Set(accuracies.map { $0.toyboxColor }).count == 4, "judgment fills must be distinct")
        for accuracy in accuracies {
            #expect(!accuracy.toyboxLabel.isEmpty)
        }
    }

#if os(macOS)
    // MARK: - Hosted renders (RenderRasterProbe is AppKit-backed)

    @MainActor
    @Test("progress bar at 0, 0.5 and 1.0 renders distinct bitmaps")
    func progressBarFillsGrow() throws {
        let size = CGSize(width: 320, height: 60)
        func bar(value: Double) -> some View {
            ToyboxProgressBar(value: value, label: "Song progress")
                .padding(8)
                .frame(width: size.width, height: size.height)
                .toyboxSurface()
        }
        let empty = try rasterizeHostedView(bar(value: 0.0), size: size, colorScheme: .light)
        let mid = try rasterizeHostedView(bar(value: 0.5), size: size, colorScheme: .light)
        let full = try rasterizeHostedView(bar(value: 1.0), size: size, colorScheme: .light)
        #expect(differingPixelFraction(empty, mid) > 0.02, "grape bar must grow from 0 to 0.5")
        #expect(differingPixelFraction(mid, full) > 0.02, "grape bar must grow from 0.5 to 1.0")
        #expect(differingPixelFraction(empty, full) > 0.02, "empty and full bars must differ")
    }

    @MainActor
    @Test("low progress fill stays inside the rounded track corners")
    func lowProgressFillStaysInsideRoundedTrack() throws {
        // 8pt padding on a 320x60 canvas: the regular track spans (8, 19)–(311, 40),
        // so canvas pixel (0, 0) is known ground and each track corner sits exactly
        // on a rounded corner (radius 11) of the bar.
        let size = CGSize(width: 320, height: 60)
        let bitmap = try rasterizeHostedView(
            ToyboxProgressBar(value: 0.03, label: "Song progress")
                .padding(8)
                .frame(width: size.width, height: size.height)
                .toyboxSurface(),
            size: size,
            colorScheme: .light
        )
        let ground = bitmap.pixel(at: 0)
        #expect(
            bitmap.count(where: isProgressFill) > 0,
            "grape fill must be visible inside the track at 0.03"
        )
        // ZERO grape/non-background ink at the track frame's outer corners.
        let corners = [
            CGPoint(x: 8, y: 19), CGPoint(x: 311, y: 19),
            CGPoint(x: 8, y: 40), CGPoint(x: 311, y: 40)
        ]
        for corner in corners {
            let index = Int(corner.y) * bitmap.width + Int(corner.x)
            #expect(
                channelDelta(bitmap.pixel(at: index), ground) <= 12,
                "progress ink bled outside the rounded corner at \(corner)"
            )
        }
    }

    @MainActor
    @Test("half fill keeps a straight vertical trailing edge, not a rounded pill")
    func halfFillTrailingEdgeStaysStraightThroughTheInterior() throws {
        // Bar spans the whole 200x22 canvas: the 50% fill ends at x = 100 and
        // the 3pt outline covers y 0–3 / 19–21, so y = 4 and y = 17 are the
        // interior rows right inside the outline. A clipped rectangle keeps a
        // straight trailing edge from y = 4 to y = 17; a separately rounded
        // pill (cornerRadius 11) curves away from x = 98 at those rows and
        // leaves white card there.
        let size = CGSize(width: 200, height: 22)
        let bitmap = try rasterizeHostedView(
            ToyboxProgressBar(value: 0.5, label: "Song progress").toyboxSurface(),
            size: size,
            colorScheme: .light
        )
        func pixel(_ x: Int, _ y: Int) -> RasterPixel {
            bitmap.pixel(at: y * bitmap.width + x)
        }
        // 2px inside the fill edge: grape across the full interior height.
        for point in [(98, 4), (98, 11), (98, 17)] {
            #expect(
                isProgressFill(pixel(point.0, point.1)),
                "fill must be grape at \(point) — the trailing edge must be straight, not pill-rounded"
            )
        }
        // 2px past the fill edge: white card track or the ink divider, not grape.
        #expect(
            !isProgressFill(pixel(102, 11)),
            "card track just past the fill edge must not be grape"
        )
    }

    @MainActor
    @Test("half fill draws the ink divider at the boundary — grape left, card right")
    func halfFillDividerSitsAtTheBoundary() throws {
        // 200×22 bar at 0.5: the fill ends at x = 100 and the 3pt outline
        // divider occupies x [100, 103) straight top-to-bottom inside the
        // track (y 4–17 are interior rows clear of the outline).
        let size = CGSize(width: 200, height: 22)
        let bitmap = try rasterizeHostedView(
            ToyboxProgressBar(value: 0.5, label: "Song progress").toyboxSurface(),
            size: size,
            colorScheme: .light
        )
        func pixel(_ x: Int, _ y: Int) -> RasterPixel {
            bitmap.pixel(at: y * bitmap.width + x)
        }
        for y in [4, 11, 17] {
            #expect(
                isProgressFill(pixel(98, y)),
                "grape fill on the left of the divider at (98, \(y))"
            )
            #expect(
                isOutlineInk(pixel(101, y)),
                "theme.outline ink divider at the 50% boundary at (101, \(y))"
            )
            #expect(
                isCardTrack(pixel(106, y)),
                "white card track to the right of the divider at (106, \(y))"
            )
        }
    }

    @MainActor
    @Test("full and empty bars draw no interior divider")
    func fullAndEmptyBarsHaveNoDivider() throws {
        let size = CGSize(width: 200, height: 22)
        for value in [0.0, 1.0] {
            let bitmap = try rasterizeHostedView(
                ToyboxProgressBar(value: value, label: "Song progress").toyboxSurface(),
                size: size,
                colorScheme: .light
            )
            // x = 100 (where a half fill's divider would sit) must never be
            // outline ink when the value is pinned at 0 or 1.
            for y in [4, 11, 17] {
                #expect(
                    !isOutlineInk(bitmap.pixel(at: y * bitmap.width + 100)),
                    "value \(value) must not draw a divider at (100, \(y))"
                )
            }
        }
    }

    @MainActor
    @Test("a custom fill replaces grape, and a small value still shows the smallest fill")
    func customFillAndMinimumFill() throws {
        let size = CGSize(width: 200, height: 22)
        func bar(_ value: Double, minimumFill: CGFloat) throws -> RasterBitmap {
            try rasterizeHostedView(
                ToyboxProgressBar(
                    value: value,
                    label: "Miss",
                    fill: ToyboxCandy.tomato.color,
                    minimumFill: minimumFill
                ).toyboxSurface(),
                size: size,
                colorScheme: .light
            )
        }
        func isFill(_ bitmap: RasterBitmap, x: Int) -> Bool {
            matchesHex(bitmap.pixel(at: 11 * bitmap.width + x), hex: ToyboxCandy.tomato.hex)
        }
        let small = try bar(0.001, minimumFill: 12)
        #expect(isFill(small, x: 10), "0.1% must still fill the 12pt minimum")
        #expect(isCardTrack(small.pixel(at: 11 * small.width + 20)), "the minimum must stay 12pt")
        #expect(!isFill(try bar(0, minimumFill: 12), x: 10), "zero must show no fill")
        #expect(!isFill(try bar(0.001, minimumFill: 0), x: 10), "the default keeps the exact width")
        #expect(isFill(try bar(0.5, minimumFill: 12), x: 98), "a wider fill keeps its exact width")
    }

    @MainActor
    @Test("the large stat tile fills its space, the regular one keeps its height")
    func largeStatTileFillsItsSpace() throws {
        let size = CGSize(width: 300, height: 180)
        func bottomPixelIsTile(_ tileSize: ToyboxStatTileSize) throws -> Bool {
            let bitmap = try rasterizeHostedView(
                ToyboxStatTile(label: "Max combo", value: "212×", surface: .neutral, size: tileSize)
                    .frame(width: size.width, height: size.height)
                    .toyboxSurface(),
                size: size,
                colorScheme: .light
            )
            return matchesHex(bitmap.pixel(at: 170 * bitmap.width + 150), hex: ToyboxThemeHex.light.neutralChip)
        }
        #expect(try bottomPixelIsTile(.large))
        #expect(try !bottomPixelIsTile(.regular))
    }

    @MainActor
    @Test("active combo and combo break stickers render distinct bitmaps")
    func comboStickerStatesRenderDistinctBitmaps() throws {
        let size = CGSize(width: 340, height: 130)
        func canvas(_ sticker: some View) -> some View {
            sticker
                .padding(24) // shadow + tilt clearance
                .frame(width: size.width, height: size.height)
                .toyboxSurface()
        }
        let active = try rasterizeHostedView(
            canvas(ToyboxSticker.combo(count: 32)),
            size: size,
            colorScheme: .light
        )
        let broken = try rasterizeHostedView(
            canvas(ToyboxSticker.combo(count: 0, isBroken: true)),
            size: size,
            colorScheme: .light
        )
        #expect(differingPixelFraction(active, broken) > 0.02, "combo break must render differently")
    }

    @MainActor
    @Test("hero VIRGO sticker is the 200pt wordmark, renders distinct from regular, keeps its label")
    func heroStickerDistinctLargerAndLabeled() throws {
        // Default-vs-hero layout: regular height is the 52pt sticker, hero is 200pt.
        let regularHost = NSHostingView(rootView: AnyView(ToyboxSticker.virgo()))
        regularHost.layoutSubtreeIfNeeded()
        let heroHost = NSHostingView(rootView: AnyView(ToyboxSticker.virgoHero()))
        heroHost.layoutSubtreeIfNeeded()
        #expect(heroHost.fittingSize.height >= 200, "hero sticker laid out at \(heroHost.fittingSize.height)pt")
        #expect(
            heroHost.fittingSize.height > regularHost.fittingSize.height * 2,
            "hero sticker must dwarf the regular \(regularHost.fittingSize.height)pt sticker"
        )

        let size = CGSize(width: 900, height: 340)
        func canvas(_ sticker: some View) -> some View {
            sticker
                .padding(24)
                .frame(width: size.width, height: size.height)
                .toyboxSurface()
        }
        let regular = try rasterizeHostedView(
            canvas(ToyboxSticker.virgo()), size: size, colorScheme: .light
        )
        let hero = try rasterizeHostedView(
            canvas(ToyboxSticker.virgoHero()), size: size, colorScheme: .light
        )
        #expect(differingPixelFraction(hero, regular) > 0.02, "hero sticker must render differently")

        // The hero keeps the same spoken wordmark label as the other variants.
        let dump = hostedAccessibilityLabels(
            of: ToyboxSticker.virgoHero()
                .padding(24)
                .frame(width: size.width, height: size.height)
                .toyboxSurface(),
            viewport: size
        )
        #expect(
            dump.labels.contains("VIRGO"),
            "hero sticker must expose the VIRGO label; tree exposed: \(dump.nodeKinds)"
        )
    }

    @MainActor
    @Test("hero sticker sizes in layout: fits 320pt-wide split at board scale")
    func heroStickerLayoutScalesToNarrowWidth() {
        // Narrow fit: at the 320pt board scale (320/1280 = 0.25) the sticker's
        // LAYOUT size — not just its drawing — must fit the column. The old
        // scaleEffect wrapper failed this: fittingSize stayed at the unscaled
        // ~600×200 layout box. (Dynamic Type growth past the 200pt minimum is
        // probed on UIKit in ToyboxTypeAccessibilityTests — macOS ScaledMetric
        // ignores the environment override in test hosts.)
        let narrowHost = NSHostingView(rootView: AnyView(ToyboxSticker.virgoHero(scale: 0.25)))
        narrowHost.layoutSubtreeIfNeeded()
        #expect(
            narrowHost.fittingSize.width <= 320,
            "scaled hero must lay out within 320pt; got \(narrowHost.fittingSize.width)pt wide"
        )
        #expect(
            narrowHost.fittingSize.height < 100,
            "scaled hero height must shrink with layout (200×0.25); got \(narrowHost.fittingSize.height)pt"
        )
        #expect(
            narrowHost.fittingSize.height >= 40,
            "scaled hero must still be a visible wordmark slab; got \(narrowHost.fittingSize.height)pt"
        )
    }

    // MARK: - Confetti (deterministic, decorative)

    @MainActor
    @Test("confetti is decorative: exposes no accessibility labels")
    func confettiExposesNoAccessibilityLabels() {
        let size = CGSize(width: 400, height: 240)
        let dump = hostedAccessibilityLabels(
            of: ToyboxConfetti()
                .frame(width: size.width, height: size.height)
                .toyboxSurface(),
            viewport: size
        )
        #expect(
            dump.labels.isEmpty,
            "confetti must expose no accessibility labels; got \(dump.labels)"
        )
    }

    @MainActor
    @Test("confetti renders all six candies and the mode outline in Light and Dark")
    func confettiRendersCandiesAndOutline() throws {
        let size = CGSize(width: 400, height: 240)
        for (scheme, outlineHex) in [
            (ColorScheme.light, ToyboxThemeHex.light.outline),
            (ColorScheme.dark, ToyboxThemeHex.dark.outline)
        ] {
            let bitmap = try rasterizeHostedView(
                ToyboxConfetti().toyboxSurface(),
                size: size,
                colorScheme: scheme
            )
            for candy in ToyboxCandy.allCases {
                #expect(
                    bitmap.count { matchesHex($0, hex: candy.hex) } > 0,
                    "\(scheme) confetti is missing \(candy.displayName) fill"
                )
            }
            #expect(
                bitmap.count { matchesHex($0, hex: outlineHex) } > 0,
                "\(scheme) confetti is missing the mode outline"
            )
        }
    }

    @MainActor
    @Test("confetti keeps to the outer edges, clear of centred content")
    func confettiKeepsTheMiddleClear() throws {
        // 700pt is the narrowest width the first run shows it at, behind a 460pt picture.
        let size = CGSize(width: 700, height: 400)
        let bitmap = try rasterizeHostedView(
            ToyboxConfetti().toyboxSurface(), size: size, colorScheme: .light
        )
        let scale = bitmap.width / Int(size.width)
        var painted = 0
        for y in stride(from: 0, to: bitmap.height, by: 2) {
            for x in stride(from: 120 * scale, to: 580 * scale, by: 2) {
                let pixel = bitmap.pixel(at: y * bitmap.width + x)
                if ToyboxCandy.allCases.contains(where: { matchesHex(pixel, hex: $0.hex) }) {
                    painted += 1
                }
            }
        }
        #expect(painted == 0, "confetti paints \(painted) sampled pixels behind centred content")
    }

#if DEBUG
    // MARK: - Display gallery (references the DEBUG-only gallery section)

    private static let gallerySize = CGSize(width: 1280, height: 1520)

    @MainActor
    @Test("display gallery renders light and dark and writes labeled PNGs")
    func displayGalleryRendersLightAndDarkWithPNGArtifacts() throws {
        let directory = Self.artifactDirectory()
        let lightURL = directory.appendingPathComponent("display-light.png")
        let darkURL = directory.appendingPathComponent("display-dark.png")
        let light = try Self.renderGallery(colorScheme: .light, outputURL: lightURL)
        let dark = try Self.renderGallery(colorScheme: .dark, outputURL: darkURL)

        let minimumInk = Int(Double(Self.gallerySize.width * Self.gallerySize.height) / 50)
        for (bitmap, label) in [(light, "light"), (dark, "dark")] {
            let groundPixel = bitmap.pixel(at: 0)
            // Nothing clips: all four 1px border edges are pure resolved
            // ground in BOTH schemes (outer padding clears tilted stickers).
            #expect(
                Self.borderPixels(of: bitmap).allSatisfy { channelDelta($0, groundPixel) <= 12 },
                "\(label) display gallery content clipped at a canvas edge"
            )
            let ink = bitmap.count { channelDelta($0, groundPixel) > 12 }
            #expect(ink > minimumInk, "\(label) render has no ink")
        }
        #expect(
            differingPixelFraction(light, dark) > 0.05,
            "display gallery light and dark renders must differ"
        )

        for url in [lightURL, darkURL] {
            let data = try #require(try? Data(contentsOf: url), "missing PNG at \(url.path)")
            #expect(data.count > 8, "PNG at \(url.path) is empty")
        }
    }

    /// The gallery section with outer 24pt shadow/tilt clearance and an
    /// infinite ground-filled frame, so edge checks compare ground to ground.
    @MainActor
    private static func renderGallery(
        colorScheme: ColorScheme,
        outputURL: URL
    ) throws -> RasterBitmap {
        try rasterizeHostedView(
            ToyboxDisplayGallerySection()
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .toyboxSurface(),
            size: gallerySize,
            colorScheme: colorScheme,
            outputURL: outputURL
        )
    }

    // MARK: - Hosted accessibility

    @MainActor
    @Test("hosted accessibility exposes sticker, badge, tile, bar and header labels")
    func hostedAccessibilityExposesDisplayLabels() {
        let viewport = Self.gallerySize
        let dump = hostedAccessibilityLabels(
            of: ToyboxDisplayGallerySection().padding(24).toyboxSurface(),
            viewport: viewport
        )
        let expected = [
            "VIRGO",
            "NEW HIGH SCORE!",
            "Best score 128,450",
            "32× Combo",
            "0× Combo break",
            "Score, 48,250",
            "Accuracy, 94%",
            "Timing, 88%",
            "Max combo, 212×",
            "Best combo, 304×",
            "Miss",
            "Song progress",
            "Pick a beat"
        ]
        for label in expected {
            #expect(
                dump.labels.contains(label),
                "missing accessibility label “\(label)”; tree exposed: \(dump.nodeKinds)"
            )
        }
        // Judgment badges combine label + detail; the judgment word leads.
        for judgment in ["Perfect", "Great", "Good", "Miss"] {
            #expect(
                dump.labels.contains { $0.hasPrefix(judgment) },
                "missing judgment label “\(judgment)”; tree exposed: \(dump.nodeKinds)"
            )
        }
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
// MARK: - Pixel comparison helpers (file-private; shared shape with ToyboxSongPiecesTests)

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

/// Grape progress fill (#B79CFF) with rasterization tolerance.
private func isProgressFill(_ pixel: RasterPixel) -> Bool {
    abs(Int(pixel.red) - 0xB7) <= 40
        && abs(Int(pixel.green) - 0x9C) <= 40
        && abs(Int(pixel.blue) - 0xFF) <= 40
}

/// Light-theme outline ink (#17131F) with rasterization tolerance.
private func isOutlineInk(_ pixel: RasterPixel) -> Bool {
    abs(Int(pixel.red) - 0x17) <= 40
        && abs(Int(pixel.green) - 0x13) <= 40
        && abs(Int(pixel.blue) - 0x1F) <= 40
}

/// Light-theme card track (#FFFFFF) with rasterization tolerance.
private func isCardTrack(_ pixel: RasterPixel) -> Bool {
    pixel.red >= 235 && pixel.green >= 235 && pixel.blue >= 235
}

/// Exact sRGB match with ±2 per-channel tolerance for rasterization rounding.
private func matchesHex(_ pixel: RasterPixel, hex: UInt32, tolerance: Int = 2) -> Bool {
    abs(Int(pixel.red) - Int((hex >> 16) & 0xFF)) <= tolerance
        && abs(Int(pixel.green) - Int((hex >> 8) & 0xFF)) <= tolerance
        && abs(Int(pixel.blue) - Int(hex & 0xFF)) <= tolerance
}
#endif
