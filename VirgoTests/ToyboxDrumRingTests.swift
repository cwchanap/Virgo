// VirgoTests/ToyboxDrumRingTests.swift
import SwiftUI
import Testing
#if os(macOS)
import AppKit
#endif
@testable import Virgo

@Suite("Toybox drum ring")
struct ToyboxDrumRingTests {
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
    @Test("large ring idle, playing and disabled render distinct bitmaps")
    func largePreviewStatesRenderDistinctBitmaps() throws {
        let size = CGSize(width: 170, height: 170)
        func ring(state: ToyboxPreviewState) -> some View {
            ToyboxDrumRing(
                bpm: 140,
                tint: .tomato,
                size: .large,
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
        #expect(differingPixelFraction(idle, playing) > 0.005, "large idle and playing badges must differ")
        #expect(differingPixelFraction(idle, disabled) > 0.005, "large idle and disabled badges must differ")
        #expect(differingPixelFraction(playing, disabled) > 0.005, "large playing and disabled badges must differ")
    }

    @MainActor
    @Test("large plain ring paints 104 and its preview layout box is honestly 110")
    func largeRingGeometry() throws {
        let viewport = CGSize(width: 360, height: 180)
        let canvas = HStack(spacing: 40) {
            ToyboxDrumRing(bpm: 140, tint: .tomato, size: .large)
            ToyboxDrumRing(
                bpm: 140,
                tint: .sky,
                size: .large,
                preview: ToyboxPreviewAction(
                    state: .idle,
                    accessibilityLabel: "Preview of Large Ring",
                    action: {}
                )
            )
        }
        .frame(width: viewport.width, height: viewport.height)
        let frames = hostedAccessibilityFramesAndWindow(of: canvas, viewport: viewport).frames

        // The plain large ring exposes itself as one "140 BPM" element whose
        // frame is the ring's bounds — asserted as the raw spec numbers
        // (VIRGO-39 header: 104pt outer) so a drifting constant cannot
        // approve itself.
        let plain = try #require(frames.first { $0.label == "140 BPM" }, "no plain large ring element")
        #expect(abs(plain.frame.width - 104) <= 0.5, "got \(plain.frame.width)")
        #expect(abs(plain.frame.height - 104) <= 0.5, "got \(plain.frame.height)")

        // The preview Button is the honest hit region: ring outer + 6pt badge
        // overhang on both axes (110×110 for the large ring, again literal).
        let preview = try #require(frames.first { $0.label == "Preview of Large Ring" }, "no large preview button")
        #expect(abs(preview.frame.width - 110) <= 0.5, "got \(preview.frame.width)")
        #expect(abs(preview.frame.height - 110) <= 0.5, "got \(preview.frame.height)")
    }

    @MainActor
    @Test("compact preview ring's hit box is its own 56pt ring + 6pt overhang")
    func compactPreviewHitBoxMatchesItsRingDiameter() throws {
        let viewport = CGSize(width: 160, height: 120)
        let canvas = ToyboxDrumRing(
            bpm: 140,
            tint: .sky,
            size: .compact,
            preview: ToyboxPreviewAction(
                state: .idle,
                accessibilityLabel: "Preview of Small Ring",
                action: {}
            )
        )
        .frame(width: viewport.width, height: viewport.height)
        let frames = hostedAccessibilityFramesAndWindow(of: canvas, viewport: viewport).frames
        let button = try #require(frames.first { $0.label == "Preview of Small Ring" }, "no compact preview button")
        // 56pt ring + 6pt badge overhang = an honest 62×62 box (spec literals).
        #expect(abs(button.frame.width - 62) <= 0.5, "got \(button.frame.width)")
        #expect(abs(button.frame.height - 62) <= 0.5, "got \(button.frame.height)")
    }

    @MainActor
    @Test("large ring's playing badge paints a 38pt circle inside the real ring")
    func largeBadgePaintsThirtyEightPoints() throws {
        // The badge is accessibility-hidden and hit-test-inert, so its size is
        // measured in pixels: in the real 110×110 large preview box (mounted
        // at the canvas origin) the playing badge's dark ink — selectedFill +
        // outline on light ground — fills the bottom-trailing quadrant from
        // (72, 72). The BPM text sits above it, and the ring rim's own dark
        // outline is excluded by radius, so a dark-pixel bbox in that quadrant
        // isolates the badge.
        let size = CGSize(width: 120, height: 120)
        let bitmap = try rasterizeHostedView(
            ToyboxDrumRing(
                bpm: 140,
                tint: .tomato,
                size: .large,
                preview: ToyboxPreviewAction(state: .playing, accessibilityLabel: "Preview", action: {})
            )
            .frame(width: size.width, height: size.height, alignment: .topLeading),
            size: size,
            colorScheme: .light
        )
        let (width, height) = try largeBadgeInkBBox(bitmap)
        #expect(abs(Double(width) - 38) <= 1.5, "got \(width)")
        #expect(abs(Double(height) - 38) <= 1.5, "got \(height)")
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

    @MainActor
    @Test("preview button exposes its label as accessibility help")
    func previewButtonExposesLabelAsHelp() throws {
        let viewport = CGSize(width: 200, height: 200)
        let label = "Preview of Thunder Beat"
        let canvas = ToyboxDrumRing(
            bpm: 140,
            tint: .tomato,
            preview: ToyboxPreviewAction(state: .idle, accessibilityLabel: label, action: {})
        )
        .frame(width: viewport.width, height: viewport.height)
        let node = try #require(
            hostedAccessibilityNode(of: canvas, viewport: viewport, targetLabel: label),
            "no preview button"
        )
        #expect(node.help == label, "AXHelp \(node.help ?? "nil")")
    }

    // MARK: - Hosted hit regions (real posted-event dispatch)

    /// Mutable hit log shared with component action closures.
    private final class HitLog {
        var hits: [String] = []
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
#endif // os(macOS)
}

#if os(macOS)
// MARK: - Pixel comparison helpers (file-private)

/// Dark-ink bounding box (in points) of the bottom-trailing quadrant of a
/// rendered 110×110 large preview box mounted at the canvas origin — the
/// playing badge's `selectedFill` + outline on light ground. Opaque pixels
/// only (the canvas outside the box is unpainted, premultiplied black); the
/// 3pt outline band of the 104pt ring around center (52,52) is excluded by
/// radius. Throws when the quadrant holds no badge ink at all.
private func largeBadgeInkBBox(_ bitmap: RasterBitmap) throws -> (width: Int, height: Int) {
    var minX = Int.max, minY = Int.max
    var maxX = -1, maxY = -1
    for y in 70..<bitmap.height {
        for x in 70..<bitmap.width {
            let pixel = bitmap.pixel(at: y * bitmap.width + x)
            let isDark = pixel.alpha > 200
                && pixel.red < 100 && pixel.green < 100 && pixel.blue < 100
            let radius = ((Double(x - 52) * Double(x - 52)) + (Double(y - 52) * Double(y - 52))).squareRoot()
            guard isDark, !(48...54).contains(radius) else { continue }
            minX = min(minX, x); maxX = max(maxX, x)
            minY = min(minY, y); maxY = max(maxY, y)
        }
    }
    try #require(maxX >= minX, "no badge ink in the bottom-trailing quadrant")
    return (width: maxX - minX + 1, height: maxY - minY + 1)
}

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
#endif
