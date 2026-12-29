// VirgoTests/ToyboxSheetTests.swift
//
// The shared Toybox sheet presentation (VIRGO-39): the floating/filled rule,
// the real sheet chrome's hosted geometry, the confirmation card's per-style
// chrome, and PNG artifacts of both styles.

import SwiftUI
import Testing
@testable import Virgo

@Suite("Toybox sheet presentation")
struct ToyboxSheetTests {
    // MARK: - Style rule (pure, all platforms)

    @Test("compact is filled regardless of the platform; regular follows the platform rule")
    func styleRuleFollowsSizeClassThenPlatform() {
        // Compact width (iPad split view) always fills — no clear-sheet test.
        #expect(ToyboxSheetStyle.resolve(horizontalSizeClass: .compact, platformDrawsClearSheet: true) == .filled)
        #expect(ToyboxSheetStyle.resolve(horizontalSizeClass: .compact, platformDrawsClearSheet: false) == .filled)

        // Regular width on a platform that draws a clear sheet floats.
        #expect(ToyboxSheetStyle.resolve(horizontalSizeClass: .regular, platformDrawsClearSheet: true) == .floating)
        #expect(ToyboxSheetStyle.resolve(horizontalSizeClass: nil, platformDrawsClearSheet: true) == .floating)

        // Regular width on a platform that paints a system panel fills instead.
        #expect(ToyboxSheetStyle.resolve(horizontalSizeClass: .regular, platformDrawsClearSheet: false) == .filled)
        #expect(ToyboxSheetStyle.resolve(horizontalSizeClass: nil, platformDrawsClearSheet: false) == .filled)
    }

    // MARK: - Confirmation card chrome per style

    @Test("the confirmation card keeps outline and shadow only in the floating style")
    func confirmationCardChromePerStyle() {
        func modifier() -> ToyboxConfirmationModifier {
            ToyboxConfirmationModifier(
                isPresented: .constant(false),
                title: "Delete song?",
                message: "This removes the song from your library.",
                confirmLabel: "Delete",
                cancelLabel: "Cancel",
                confirmSystemImage: "trash",
                isConfirmDisabled: false,
                onConfirm: {}
            )
        }

        #expect(modifier().confirmationCard(style: .floating).drawsOutlineAndShadow)
        #expect(!modifier().confirmationCard(style: .filled).drawsOutlineAndShadow)
        // The no-argument seam keeps the pre-shared-presentation chrome.
        #expect(modifier().confirmationCard().drawsOutlineAndShadow)
    }

    // MARK: - Platform rule pin (probe result, see task-1 report)

    @Test("no supported platform draws a clear sheet: filled at every width (iPad probed; macOS CI screenshots)")
    func platformRuleMatchesProbe() {
        // Real iPadOS 26.5 sheet probe on 2026-12-26: a system panel sat behind
        // the clear-background sheet (probe/sheet-ipad-floating-attempt.png).
        // macOS CI UI-test screenshots of 2026-12-29 (run 52416052929): an
        // opaque light-grey system panel surrounds the floating card on all
        // four sides. Neither platform draws a clear sheet, so every width
        // resolves filled on both.
        #expect(!ToyboxSheetStyle.platformDrawsClearSheet)
        #expect(ToyboxSheetStyle.current(horizontalSizeClass: nil) == .filled)
        #expect(ToyboxSheetStyle.current(horizontalSizeClass: .regular) == .filled)
        #expect(ToyboxSheetStyle.current(horizontalSizeClass: .compact) == .filled)
    }

#if os(macOS)
    // MARK: - Hosted chrome geometry (real ToyboxSheetChrome with a probe child)

    /// Distinct from every chrome colour, so "the margin shows what is behind
    /// the chrome" is a pixel check, not an assumption.
    private static let underlay = Color(red: 0.15, green: 0.75, blue: 0.35)

    private static let underlayPixel = RasterPixel(red: 38, green: 191, blue: 89, alpha: 255)
    private static let cardPixel = RasterPixel(red: 255, green: 255, blue: 255, alpha: 255)

    /// Renders the real chrome with an expanding, fixed-height probe child in
    /// `viewport`, measuring the child's frame via accessibility (converted to
    /// viewport coordinates, top-left origin) and rasterizing the whole canvas.
    @MainActor
    private func chromeProbe(
        style: ToyboxSheetStyle,
        isCompactWidth: Bool,
        viewport: CGSize,
        childHeight: CGFloat
    ) throws -> (bitmap: RasterBitmap, child: CGRect) {
        func canvas() -> some View {
            ToyboxSheetChrome(
                style: style,
                isCompactWidth: isCompactWidth,
                content: {
                    Rectangle()
                        .fill(Color.blue)
                        .frame(maxWidth: .infinity)
                        .frame(height: childHeight)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("probe child")
                }
            )
            .background(Self.underlay)
        }
        let measured = hostedAccessibilityFramesAndWindow(of: canvas(), viewport: viewport)
        let child = try #require(
            measured.frames.first { $0.label == "probe child" },
            "no probe child element in the hosted chrome"
        )
        // AX frames are screen coordinates, bottom-left origin.
        let window = measured.windowFrame
        let frame = CGRect(
            x: child.frame.minX - window.minX,
            y: window.maxY - child.frame.maxY,
            width: child.frame.width,
            height: child.frame.height
        )
        let bitmap = try rasterizeHostedView(canvas(), size: viewport, colorScheme: .light)
        return (bitmap, frame)
    }

    private func assertInset(_ child: CGRect, viewport: CGSize, expected: CGFloat) {
        #expect(abs(child.minX - expected) <= 0.5, "left inset \(child.minX)")
        #expect(abs(child.minY - expected) <= 0.5, "top inset \(child.minY)")
        #expect(abs(viewport.width - child.maxX - expected) <= 0.5, "right inset \(viewport.width - child.maxX)")
        #expect(abs(viewport.height - child.maxY - expected) <= 0.5, "bottom inset \(viewport.height - child.maxY)")
    }

    private func assertMargin(_ bitmap: RasterBitmap, viewport: CGSize, equals expected: RasterPixel) {
        let corners = [
            CGPoint(x: 5, y: 5),
            CGPoint(x: viewport.width - 6, y: viewport.height - 6),
            CGPoint(x: 5, y: viewport.height / 2)
        ]
        for point in corners {
            let pixel = bitmap.pixel(at: Int(point.y) * bitmap.width + Int(point.x))
            #expect(
                channelDelta(pixel, expected) <= 24,
                "margin at \(point) must show \(expected); got \(pixel)"
            )
        }
    }

    @MainActor
    @Test("floating chrome insets the child 26pt on every side with a clear margin")
    func floatingChromeInsetsAndClearMargin() throws {
        let viewport = CGSize(width: 700, height: 400)
        // Expanding child, 348 tall = 400 − 2×26: it fits, so every inset is
        // the chrome's padding itself and the child spans 700 − 52.
        let (bitmap, child) = try chromeProbe(
            style: .floating, isCompactWidth: false, viewport: viewport, childHeight: 348
        )
        assertInset(child, viewport: viewport, expected: 26)
        #expect(abs(child.width - 648) <= 0.5, "got \(child.width)")
        assertMargin(bitmap, viewport: viewport, equals: Self.underlayPixel)
    }

    @MainActor
    @Test("floating chrome caps a child wider than 680pt at 680pt")
    func floatingChromeCapsAt680() throws {
        let viewport = CGSize(width: 800, height: 400)
        let (_, child) = try chromeProbe(
            style: .floating, isCompactWidth: false, viewport: viewport, childHeight: 348
        )
        #expect(abs(child.width - 680) <= 0.5, "got \(child.width)")
        #expect(abs(child.minX - 60) <= 0.5, "cap centers the card: \(child.minX)")
    }

    @MainActor
    @Test("filled chrome at regular width: 26pt inset on every side and card colour across the bounds")
    func filledRegularChromeInsetsAndCard() throws {
        let viewport = CGSize(width: 700, height: 400)
        let (bitmap, child) = try chromeProbe(
            style: .filled, isCompactWidth: false, viewport: viewport, childHeight: 348
        )
        assertInset(child, viewport: viewport, expected: 26)
        #expect(abs(child.width - 648) <= 0.5, "got \(child.width)")
        assertMargin(bitmap, viewport: viewport, equals: Self.cardPixel)
    }

    @MainActor
    @Test("filled chrome at regular width also caps a child wider than 680pt at 680pt")
    func filledRegularChromeCapsAt680() throws {
        let viewport = CGSize(width: 800, height: 400)
        let (_, child) = try chromeProbe(
            style: .filled, isCompactWidth: false, viewport: viewport, childHeight: 348
        )
        #expect(abs(child.width - 680) <= 0.5, "got \(child.width)")
        #expect(abs(child.minX - 60) <= 0.5, "got \(child.minX)")
    }

    @MainActor
    @Test("filled chrome at compact width: 16pt inset on every side, spans the sheet, card colour")
    func filledCompactChromeGeometry() throws {
        // Wider than the 680pt floating cap plus 2×16: the child spanning
        // 800 − 32 = 768 proves the compact sheet really has NO 680pt cap.
        let viewport = CGSize(width: 800, height: 400)
        // Expanding child, 368 tall = 400 − 2×16.
        let (bitmap, child) = try chromeProbe(
            style: .filled, isCompactWidth: true, viewport: viewport, childHeight: 368
        )
        assertInset(child, viewport: viewport, expected: 16)
        #expect(abs(child.width - 768) <= 0.5, "compact child spans the sheet minus padding; got \(child.width)")
        assertMargin(bitmap, viewport: viewport, equals: Self.cardPixel)
    }

    // MARK: - Hosted artifacts (RenderRasterProbe is AppKit-backed)

    @MainActor
    @Test("each sheet style writes a PNG artifact when TOYBOX_ARTIFACT_DIR is set")
    func sheetStyleArtifacts() throws {
        let directory = Self.artifactDirectory()
        // Human artifacts only: hand-built backgrounds, and neither render
        // mounts the real sheet chrome — the hosted chrome tests above cover
        // that. These PNGs just show the confirm card per style for review.
        let floatingURL = directory.appendingPathComponent("sheet-style-floating.png")
        let filledURL = directory.appendingPathComponent("sheet-style-filled.png")
        _ = try rasterizeHostedView(
            confirmationCard(style: .floating)
                .padding(30)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .toyboxSurface(),
            size: Self.canvasSize,
            colorScheme: .light,
            outputURL: floatingURL
        )
        _ = try rasterizeHostedView(
            confirmationCard(style: .filled)
                .padding(30)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(ToyboxTheme.light.card),
            size: Self.canvasSize,
            colorScheme: .light,
            outputURL: filledURL
        )
        // The artifacts use different backdrops for review. The assertion uses
        // one shared backdrop so the margin colour alone cannot make it pass.
        let floatingChrome = try rasterizeHostedView(
            confirmationCard(style: .floating)
                .padding(30)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(ToyboxTheme.light.card),
            size: Self.canvasSize,
            colorScheme: .light
        )
        let filledChrome = try rasterizeHostedView(
            confirmationCard(style: .filled)
                .padding(30)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(ToyboxTheme.light.card),
            size: Self.canvasSize,
            colorScheme: .light
        )
        #expect(
            differingPixelFraction(floatingChrome, filledChrome) > 0.005,
            "the card's own slab chrome (outline/shadow) must differ per style"
        )
        for url in [floatingURL, filledURL] {
            let data = try #require(try? Data(contentsOf: url), "missing PNG at \(url.path)")
            #expect(data.count > 8, "PNG at \(url.path) is empty")
        }
    }

    @MainActor
    private func confirmationCard(style: ToyboxSheetStyle) -> some View {
        ToyboxConfirmationModifier(
            isPresented: .constant(false),
            title: "Delete song?",
            message: "This removes the song from your library.",
            confirmLabel: "Delete",
            cancelLabel: "Cancel",
            confirmSystemImage: "trash",
            isConfirmDisabled: false,
            onConfirm: {}
        )
        .confirmationCard(style: style)
    }

    private static let canvasSize = CGSize(width: 560, height: 320)

    /// Honors `TOYBOX_ARTIFACT_DIR` (xcodebuild forwards `TEST_RUNNER_`-prefixed
    /// env vars stripped of the prefix); falls back to a clean temp directory.
    private static func artifactDirectory() -> URL {
        if let custom = ProcessInfo.processInfo.environment["TOYBOX_ARTIFACT_DIR"], !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        return FileManager.default.temporaryDirectory
            .appendingPathComponent("toybox-artifacts", isDirectory: true)
    }
#endif
}

#if os(macOS)
// MARK: - Pixel comparison helpers (file-private, as in the neighbouring suites)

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
