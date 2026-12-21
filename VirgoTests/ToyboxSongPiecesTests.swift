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

    // MARK: - Difficulty pads (pure, all platforms)

    @Test("canonical pad order is E M H EX by sortOrder")
    func canonicalPadOrder() {
        let ordered = Difficulty.allCases.sorted { $0.sortOrder < $1.sortOrder }
        #expect(ordered.map { $0.toyboxCode } == ["E", "M", "H", "EX"])
    }

    @Test("summary accessibility label covers empty, bare and leveled availability")
    func summaryAccessibilityLabels() {
        #expect(ToyboxDifficultyPads.summaryAccessibilityLabel(for: [:]) == "Charts: None")
        // Insertion order must not matter — labels render in sortOrder.
        #expect(
            ToyboxDifficultyPads.summaryAccessibilityLabel(for: [.expert: nil, .hard: nil])
                == "Charts: Hard, Expert"
        )
        #expect(
            ToyboxDifficultyPads.summaryAccessibilityLabel(for: [.easy: 30, .hard: 70])
                == "Charts: Easy 30, Hard 70"
        )
    }

#if os(macOS)
    // MARK: - Hosted renders (RenderRasterProbe is AppKit-backed)

    @MainActor
    @Test("drum ring idle, playing and disabled render distinct bitmaps")
    func previewStatesRenderDistinctBitmaps() throws {
        let size = CGSize(width: 140, height: 140)
        func ring(state: ToyboxPreviewState) -> some View {
            ToyboxDrumRing(
                bpm: 140,
                tint: .tomato,
                preview: ToyboxPreviewAction(
                    state: state,
                    accessibilityLabel: "Preview",
                    action: {}
                )
            )
            .padding(24) // badge overflow clearance
            .frame(width: size.width, height: size.height)
            .toyboxSurface()
        }
        let idle = try rasterizeHostedView(ring(state: .idle), size: size, colorScheme: .light)
        let playing = try rasterizeHostedView(ring(state: .playing), size: size, colorScheme: .light)
        let disabled = try rasterizeHostedView(ring(state: .disabled), size: size, colorScheme: .light)
        #expect(differingPixelFraction(idle, playing) > 0.005, "idle and playing badges must differ")
        #expect(differingPixelFraction(idle, disabled) > 0.005, "idle and disabled badges must differ")
        #expect(differingPixelFraction(playing, disabled) > 0.005, "playing and disabled badges must differ")
    }

    @MainActor
    @Test("decorative ring paints dot/62% white head, no BPM, and exposes no accessibility label")
    func decorativeRingPaintsDotAndExposesNoLabel() throws {
        let size = CGSize(width: 220, height: 220)
        func canvas() -> some View {
            ToyboxDrumRing(tint: .sky, decorativeDiameter: 160)
                .padding(24) // hard-shadow clearance
                .frame(width: size.width, height: size.height)
                .toyboxSurface()
        }
        let bitmap = try rasterizeHostedView(canvas(), size: size, colorScheme: .light)
        func pixel(_ x: Int, _ y: Int) -> RasterPixel {
            bitmap.pixel(at: y * bitmap.width + x)
        }
        // Ring is centered: (30, 30) origin, 160 diameter, center (110, 110).
        // Center: the 16% dark dot (#17131F textOnCandy in Light).
        #expect(
            channelDelta(pixel(110, 110), RasterPixel(red: 0x17, green: 0x13, blue: 0x1F, alpha: 255)) <= 24,
            "decorative ring center must be the dark dot, not BPM text"
        )
        // 40pt right of center: inside the 62% white head (radius 49.6), outside the dot.
        let headPixel = pixel(150, 110)
        #expect(
            headPixel.red >= 235 && headPixel.green >= 235 && headPixel.blue >= 235,
            "decorative ring sample inside the white head must be white; got \(headPixel)"
        )
        // 70pt right of center: candy rim band (head radius 49.6 < 70 < outer radius 80).
        #expect(
            channelDelta(pixel(180, 110), RasterPixel(red: 0x6B, green: 0xB2, blue: 0xFF, alpha: 255)) <= 40,
            "decorative ring sample on the rim must be sky candy"
        )

        // Decorative means no accessibility stop and no BPM label at all.
        let dump = hostedAccessibilityLabels(of: canvas(), viewport: size)
        #expect(
            dump.labels.isEmpty,
            "decorative ring must expose no accessibility labels; got \(dump.labels)"
        )
    }

    @MainActor
    @Test("disabled preview keeps the candy rim crisp — only the badge dims")
    func disabledPreviewKeepsRingRimCrisp() throws {
        let size = CGSize(width: 140, height: 140)
        func ring(state: ToyboxPreviewState) -> some View {
            ToyboxDrumRing(
                bpm: 140,
                tint: .tomato,
                preview: ToyboxPreviewAction(
                    state: state,
                    accessibilityLabel: "Preview",
                    action: {}
                )
            )
            .padding(24)
            .frame(width: size.width, height: size.height)
            .toyboxSurface()
        }
        let idle = try rasterizeHostedView(ring(state: .idle), size: size, colorScheme: .light)
        let disabled = try rasterizeHostedView(ring(state: .disabled), size: size, colorScheme: .light)
        // Ring spans (25, 25)-(109, 109) inside the 90pt preview layout box;
        // both samples sit on the tomato tint band (radius 36 from the ring
        // center at (67, 67), between the 53pt drum head and the outline).
        // The disabled state may dim ONLY the badge — rim stays full color.
        for point in [(31, 67), (103, 67)] {
            let index = Int(point.1) * idle.width + Int(point.0)
            #expect(isTomatoTint(idle.pixel(at: index)), "rim sample \(point) must be on the tint band")
            #expect(
                channelDelta(idle.pixel(at: index), disabled.pixel(at: index)) <= 6,
                "disabled state washed out the candy rim at \(point)"
            )
        }
    }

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

    @MainActor
    @Test("preview button keeps label and exposes BPM value in every preview state")
    func previewButtonExposesBPMValue() throws {
        let viewport = CGSize(width: 200, height: 200)
        // The ring and badge are accessibility-hidden, so the button value is
        // the only place the BPM survives — in idle, playing and disabled.
        for state in [ToyboxPreviewState.idle, .playing, .disabled] {
            let canvas = ToyboxDrumRing(
                bpm: 140,
                tint: .tomato,
                preview: ToyboxPreviewAction(
                    state: state,
                    accessibilityLabel: "Preview of Thunder Beat",
                    action: {}
                )
            )
            .frame(width: viewport.width, height: viewport.height)
            let node = try #require(
                hostedAccessibilityNode(
                    of: canvas,
                    viewport: viewport,
                    targetLabel: "Preview of Thunder Beat"
                ),
                "no preview button in \(state) state"
            )
            #expect(node.label == "Preview of Thunder Beat")
            #expect(
                node.value == "140 BPM",
                "preview button in \(state) must expose BPM; got \(node.value ?? "nil")"
            )
        }
    }

    // MARK: - Hosted hit regions (real posted-event dispatch)

    /// Mutable hit log shared with component action closures.
    private final class HitLog {
        var hits: [String] = []
    }

    @MainActor
    @Test("press at the pad's 44×44 corner margin invokes onSelect (outside the 38pt visual pad)")
    func padCornerMarginPressInvokesOnSelect() throws {
        let log = HitLog()
        let viewport = CGSize(width: 200, height: 60)
        // Only Easy present: its 44×44 button target spans x [0, 44] with the
        // 38×38 visual pad centered inside (x [3, 41]); no other pad renders.
        let canvas = ToyboxDifficultyPads(
            available: [.easy: nil],
            onSelect: { log.hits.append($0.rawValue) }
        )
        .frame(width: viewport.width, height: viewport.height, alignment: .topLeading)

        try withMountedWindow(of: canvas, viewport: viewport) { window in
            // Self-validation: the pad's center is on the visual pad.
            dispatchClick(at: NSPoint(x: 22, y: 38), in: window)
            #expect(log.hits == ["Easy"], "center click must select Easy; got \(log.hits)")

            // Corner margin: inside the 44×44 target, outside the visual pad.
            log.hits.removeAll()
            dispatchClick(at: NSPoint(x: 2, y: 58), in: window)
            #expect(log.hits == ["Easy"], "corner-margin click must still select Easy; got \(log.hits)")

            // The gap after the present pad and the location of a missing
            // chart stay inert — no pad renders there.
            log.hits.removeAll()
            dispatchClick(at: NSPoint(x: 47, y: 58), in: window)
            dispatchClick(at: NSPoint(x: 172, y: 38), in: window)
            #expect(log.hits.isEmpty, "non-pad clicks must not select; got \(log.hits)")
        }
    }

    @MainActor
    @Test("press at the ring's 84×84 corner invokes the preview action")
    func ringCornerPressInvokesPreviewAction() throws {
        let log = HitLog()
        let viewport = CGSize(width: 120, height: 120)
        let canvas = ToyboxDrumRing(
            bpm: 140,
            tint: .tomato,
            preview: ToyboxPreviewAction(
                state: .idle,
                accessibilityLabel: "Preview of Thunder Beat",
                action: { log.hits.append("preview") }
            )
        )
        .frame(width: viewport.width, height: viewport.height, alignment: .topLeading)

        try withMountedWindow(of: canvas, viewport: viewport) { window in
            // Self-validation: the drum-head center is on the ring.
            dispatchClick(at: NSPoint(x: 42, y: 78), in: window)
            #expect(log.hits == ["preview"], "drum-head click must fire preview; got \(log.hits)")

            // Corner: inside the 84×84 square, outside the circular artwork.
            log.hits.removeAll()
            dispatchClick(at: NSPoint(x: 2, y: 118), in: window)
            #expect(log.hits == ["preview"], "corner click must still fire preview; got \(log.hits)")

            // Badge overhang: past the 84×84 ring edge (through 90×90) but
            // inside the visible badge — view (87, 70), window-flipped y.
            log.hits.removeAll()
            dispatchClick(at: NSPoint(x: 87, y: 120 - 70), in: window)
            #expect(log.hits == ["preview"], "badge-overhang click must fire preview; got \(log.hits)")

            // Outside the 90×90 hit region nothing is tappable.
            log.hits.removeAll()
            dispatchClick(at: NSPoint(x: 100, y: 118), in: window)
            #expect(log.hits.isEmpty, "click outside the hit region must not fire; got \(log.hits)")
        }
    }

    @MainActor
    @Test("badge-center click reaches the preview button in idle and stays inert in disabled")
    func badgeCenterPressInvokesPreviewAction() throws {
        let log = HitLog()
        let viewport = CGSize(width: 120, height: 120)
        func canvas(state: ToyboxPreviewState) -> some View {
            ToyboxDrumRing(
                bpm: 140,
                tint: .tomato,
                preview: ToyboxPreviewAction(
                    state: state,
                    accessibilityLabel: "Preview of Thunder Beat",
                    action: { log.hits.append("preview") }
                )
            )
            .frame(width: viewport.width, height: viewport.height, alignment: .topLeading)
        }

        // The 31pt badge sits bottom-trailing of the 84×84 ring at offset
        // (6, 6): spans (59, 59)–(90, 90), so its center is (74.5, 74.5) in
        // view coordinates — window points are flipped (120 − view y).
        let badgeCenter = NSPoint(x: 74.5, y: 120 - 74.5)

        try withMountedWindow(of: canvas(state: .idle), viewport: viewport) { window in
            // The decorative badge must not swallow clicks aimed at the
            // Button underneath it.
            dispatchClick(at: badgeCenter, in: window)
            #expect(log.hits == ["preview"], "badge-center click must fire preview; got \(log.hits)")
        }

        log.hits.removeAll()
        try withMountedWindow(of: canvas(state: .disabled), viewport: viewport) { window in
            // The Button is natively disabled: the badge center stays inert.
            dispatchClick(at: badgeCenter, in: window)
            #expect(log.hits.isEmpty, "disabled preview must stay inert at the badge center; got \(log.hits)")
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

#if DEBUG
    // MARK: - Song pieces gallery (references the DEBUG-only gallery section)

    private static let gallerySize = CGSize(width: 1280, height: 800)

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
// MARK: - Difficulty pad presence and fills

extension ToyboxSongPiecesTests {
    @MainActor
    @Test("dictionary pads expose only present charts as buttons; set pads expose one summary label")
    func padPresenceExposesButtonsOrSummaryLabel() throws {
        let viewport = CGSize(width: 240, height: 80)
        let interactive = ToyboxDifficultyPads(
            available: [.hard: 8, .expert: 9],
            onSelect: { _ in }
        )
        .frame(width: viewport.width, height: viewport.height, alignment: .topLeading)

        let interactiveDump = hostedAccessibilityLabels(of: interactive, viewport: viewport)
        #expect(
            interactiveDump.labels.count == 2,
            "expected exactly two pad buttons; got \(interactiveDump.labels)"
        )
        #expect(
            Set(interactiveDump.labels) == ["Hard, level 8", "Expert, level 9"],
            "expected only the present charts' pad buttons; got \(interactiveDump.labels)"
        )
        for label in ["Hard, level 8", "Expert, level 9"] {
            let node = try #require(
                hostedAccessibilityNode(of: interactive, viewport: viewport, targetLabel: label),
                "missing pad button “\(label)”"
            )
            #expect(
                node.role == "AXButton",
                "\(label) must expose a button role; got \(node.role ?? "nil")"
            )
        }

        let summary = ToyboxDifficultyPads(available: [.hard, .expert])
            .frame(width: viewport.width, height: viewport.height, alignment: .topLeading)
        let summaryDump = hostedAccessibilityLabels(of: summary, viewport: viewport)
        #expect(
            summaryDump.labels == ["Charts: Hard, Expert"],
            "set initializer must expose one summary element; got \(summaryDump.labels)"
        )
    }

    @MainActor
    @Test("present pads fill with their level candy in light and dark")
    func padFillsUseLevelCandy() throws {
        let viewport = CGSize(width: 240, height: 80)
        let canvas = ToyboxDifficultyPads(available: [.easy, .medium, .hard, .expert])
            .padding(20)
            .frame(width: viewport.width, height: viewport.height, alignment: .topLeading)
            .toyboxSurface()
        let ordered: [Difficulty] = [.easy, .medium, .hard, .expert]

        for (scheme, schemeLabel) in [(ColorScheme.light, "light"), (ColorScheme.dark, "dark")] {
            let bitmap = try rasterizeHostedView(canvas, size: viewport, colorScheme: scheme)
            for (index, difficulty) in ordered.enumerated() {
                // 38pt pads, 6pt spacing, 20pt padding: centre at (39 + 44i, 39).
                // The 3×3pt patch sits 13pt above centre, clear of the letter
                // (its crossbar is at centre) and the 11pt corner arcs.
                let centerX = 20 + 19 + index * 44
                let centerY = 20 + 19
                expectCandyPatch(
                    bitmap,
                    centerX: centerX,
                    centerY: centerY - 13,
                    hex: difficulty.toyboxCandy.hex,
                    label: "\(schemeLabel) \(difficulty.toyboxCandy)"
                )
            }
        }
    }
}

// MARK: - Pixel comparison helpers (file-private; shared shape with ToyboxActionsTests)

private func channelDelta(_ a: RasterPixel, _ b: RasterPixel) -> Int {
    abs(Int(a.red) - Int(b.red))
        + abs(Int(a.green) - Int(b.green))
        + abs(Int(a.blue) - Int(b.blue))
}

/// Asserts the mean colour of a 3×3pt patch centred on `(centerX, centerY)`
/// matches `hex` within ±2 per channel.
private func expectCandyPatch(
    _ bitmap: RasterBitmap,
    centerX: Int,
    centerY: Int,
    hex: UInt32,
    label: String
) {
    var red = 0.0
    var green = 0.0
    var blue = 0.0
    for dy in -1...1 {
        for dx in -1...1 {
            let pixel = bitmap.pixel(at: (centerY + dy) * bitmap.width + (centerX + dx))
            red += Double(pixel.red)
            green += Double(pixel.green)
            blue += Double(pixel.blue)
        }
    }
    let expected = rasterPixel(hex: hex)
    let redDelta = abs(red / 9 - Double(expected.red))
    let greenDelta = abs(green / 9 - Double(expected.green))
    let blueDelta = abs(blue / 9 - Double(expected.blue))
    #expect(
        redDelta <= 2 && greenDelta <= 2 && blueDelta <= 2,
        "\(label): avg rgb(\(red / 9), \(green / 9), \(blue / 9)), expected #\(String(hex, radix: 16))"
    )
}

private func differingPixelFraction(_ a: RasterBitmap, _ b: RasterBitmap) -> Double {
    guard a.pixelCount == b.pixelCount, a.pixelCount > 0 else { return 1 }
    let differing = (0..<a.pixelCount).filter { channelDelta(a.pixel(at: $0), b.pixel(at: $0)) > 24 }.count
    return Double(differing) / Double(a.pixelCount)
}

/// Tomato candy rim (#FF6B4A) with rasterization tolerance.
private func isTomatoTint(_ pixel: RasterPixel) -> Bool {
    abs(Int(pixel.red) - 0xFF) <= 40
        && abs(Int(pixel.green) - 0x6B) <= 40
        && abs(Int(pixel.blue) - 0x4A) <= 40
}

#endif
