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
            "Hard, level 70",
            "Expert, unavailable"
        ]
        for label in expected {
            #expect(
                dump.labels.contains(label),
                "missing accessibility label “\(label)”; tree exposed: \(dump.nodeKinds)"
            )
        }
    }

    // MARK: - Hosted hit regions (real NSApp.sendEvent dispatch)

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
        // 38×38 visual pad centered inside (x [3, 41]); M/H/EX stay disabled.
        let canvas = ToyboxDifficultyPads(
            available: [.easy: nil],
            tint: .grape,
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

            // The gap between targets, and the disabled missing pads, stay inert.
            log.hits.removeAll()
            dispatchClick(at: NSPoint(x: 47, y: 58), in: window)
            dispatchClick(at: NSPoint(x: 172, y: 38), in: window)
            #expect(log.hits.isEmpty, "gap/missing-pad clicks must not select; got \(log.hits)")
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
            ToyboxDifficultyPads(available: [.hard, .expert], tint: .mint)
            ToyboxDifficultyPads(
                available: [.easy: 30, .hard: 70],
                tint: .grape,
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

/// Tomato candy rim (#FF6B4A) with rasterization tolerance.
private func isTomatoTint(_ pixel: RasterPixel) -> Bool {
    abs(Int(pixel.red) - 0xFF) <= 40
        && abs(Int(pixel.green) - 0x6B) <= 40
        && abs(Int(pixel.blue) - 0x4A) <= 40
}

// MARK: - Real-event hit-region helpers (file-private)

/// Mounts `content` in an offscreen borderless window and runs `body` with it.
/// An accessibility press would bypass the geometry entirely, so the hit-region
/// proofs dispatch actual mouse events instead.
@MainActor
private func withMountedWindow<Content: View>(
    of content: Content,
    viewport: CGSize,
    _ body: (NSWindow) throws -> Void
) throws {
    let hostingView = NSHostingView(rootView: AnyView(content))
    hostingView.frame = CGRect(origin: .zero, size: viewport)
    let window = NSWindow(
        contentRect: CGRect(origin: .zero, size: viewport),
        styleMask: [.borderless],
        backing: .buffered,
        defer: false
    )
    window.contentView = hostingView
    window.orderBack(nil)
    defer { window.orderOut(nil) }
    hostingView.layoutSubtreeIfNeeded()
    hostingView.displayIfNeeded()
    RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    try body(window)
}

/// Dispatches a real mouse down+up at the WINDOW point (`NSEvent.mouseEvent`
/// takes window coordinates directly — no screen conversion) and pumps the
/// run loop so SwiftUI's button handling settles before assertions.
@MainActor
private func dispatchClick(at windowPoint: NSPoint, in window: NSWindow) {
    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        guard let event = NSEvent.mouseEvent(
            with: type,
            location: windowPoint,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: type == .leftMouseUp ? 0 : 1
        ) else {
            Issue.record("failed to synthesize \(type.rawValue) at \(windowPoint)")
            continue
        }
        NSApp.sendEvent(event)
    }
    RunLoop.current.run(until: Date().addingTimeInterval(0.2))
}
#endif
