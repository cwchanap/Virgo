// VirgoTests/ToyboxSheetTests.swift
//
// The shared Toybox sheet presentation (VIRGO-39): the filled chrome's hosted
// geometry and a PNG artifact of the confirm content in that chrome.

import SwiftUI
import Testing
@testable import Virgo

@Suite("Toybox sheet presentation")
struct ToyboxSheetTests {
#if os(macOS)
    // MARK: - Hosted chrome geometry (real ToyboxSheetChrome with a probe child)

    /// Distinct from every chrome colour, so "the margin shows the filled
    /// chrome" is a pixel check, not an assumption.
    private static let underlay = Color(red: 0.15, green: 0.75, blue: 0.35)

    private static let cardPixel = RasterPixel(red: 255, green: 255, blue: 255, alpha: 255)

    /// Renders the real chrome with an expanding, fixed-height probe child in
    /// `viewport`, measuring the child's frame via accessibility (converted to
    /// viewport coordinates, top-left origin) and rasterizing the whole canvas.
    @MainActor
    private func chromeProbe(
        isCompactWidth: Bool,
        viewport: CGSize,
        childHeight: CGFloat
    ) throws -> (bitmap: RasterBitmap, child: CGRect) {
        func canvas() -> some View {
            ToyboxSheetChrome(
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

    private func assertMarginIsCard(_ bitmap: RasterBitmap, viewport: CGSize) {
        let corners = [
            CGPoint(x: 5, y: 5),
            CGPoint(x: viewport.width - 6, y: viewport.height - 6),
            CGPoint(x: 5, y: viewport.height / 2)
        ]
        for point in corners {
            let pixel = bitmap.pixel(at: Int(point.y) * bitmap.width + Int(point.x))
            #expect(
                channelDelta(pixel, Self.cardPixel) <= 24,
                "margin at \(point) must be filled card colour; got \(pixel)"
            )
        }
    }

    @MainActor
    @Test("regular chrome insets the child 26pt on every side and fills the margin")
    func regularChromeInsetsAndFilledMargin() throws {
        let viewport = CGSize(width: 700, height: 400)
        // Expanding child, 348 tall = 400 − 2×26: it fits, so every inset is
        // the chrome's padding itself and the child spans 700 − 52.
        let (bitmap, child) = try chromeProbe(isCompactWidth: false, viewport: viewport, childHeight: 348)
        assertInset(child, viewport: viewport, expected: 26)
        #expect(abs(child.width - 648) <= 0.5, "got \(child.width)")
        assertMarginIsCard(bitmap, viewport: viewport)
    }

    @MainActor
    @Test("regular chrome caps a child wider than 680pt at 680pt")
    func regularChromeCapsAt680() throws {
        let viewport = CGSize(width: 800, height: 400)
        let (_, child) = try chromeProbe(isCompactWidth: false, viewport: viewport, childHeight: 348)
        #expect(abs(child.width - 680) <= 0.5, "got \(child.width)")
        #expect(abs(child.minX - 60) <= 0.5, "cap centers the content: \(child.minX)")
    }

    @MainActor
    @Test("compact chrome: 16pt inset on every side, spans the sheet, card colour")
    func compactChromeGeometry() throws {
        // Wider than the 680pt regular cap plus 2×16: the child spanning
        // 800 − 32 = 768 proves the compact sheet really has NO 680pt cap.
        let viewport = CGSize(width: 800, height: 400)
        // Expanding child, 368 tall = 400 − 2×16.
        let (bitmap, child) = try chromeProbe(isCompactWidth: true, viewport: viewport, childHeight: 368)
        assertInset(child, viewport: viewport, expected: 16)
        #expect(abs(child.width - 768) <= 0.5, "compact child spans the sheet minus padding; got \(child.width)")
        assertMarginIsCard(bitmap, viewport: viewport)
    }

    // MARK: - Hosted artifact (RenderRasterProbe is AppKit-backed)

    @MainActor
    @Test("the filled confirm sheet writes a PNG artifact when TOYBOX_ARTIFACT_DIR is set")
    func filledSheetArtifact() throws {
        let directory = Self.artifactDirectory()
        let url = directory.appendingPathComponent("sheet-filled.png")
        _ = try rasterizeHostedView(
            confirmationCard()
                .padding(30)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(ToyboxTheme.light.card),
            size: CGSize(width: 560, height: 320),
            colorScheme: .light,
            outputURL: url
        )
        let data = try #require(try? Data(contentsOf: url), "missing PNG at \(url.path)")
        #expect(data.count > 8, "PNG at \(url.path) is empty")
    }

    @MainActor
    private func confirmationCard() -> some View {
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
        .confirmationCard()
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
#endif
}

#if os(macOS)
// MARK: - Pixel comparison helper (file-private, as in the neighbouring suites)

private func channelDelta(_ a: RasterPixel, _ b: RasterPixel) -> Int {
    abs(Int(a.red) - Int(b.red))
        + abs(Int(a.green) - Int(b.green))
        + abs(Int(a.blue) - Int(b.blue))
}
#endif
