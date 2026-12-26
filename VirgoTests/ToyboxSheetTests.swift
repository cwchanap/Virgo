// VirgoTests/ToyboxSheetTests.swift
//
// The shared Toybox sheet presentation (VIRGO-39): the floating/filled rule,
// the confirmation card's per-style chrome, and PNG artifacts of both styles.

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

#if os(macOS)
    // MARK: - Platform rule pin (probe result, see task-1 report)

    @Test("both platforms draw clear sheets: floating is the regular-width style")
    func platformRuleMatchesProbe() {
        // iPadOS 26.5 was probed 2026-12-26: the floating confirm kept its
        // outline and whole hard shadow over the dimmed app, no system panel.
        // macOS keeps floating by the same rule — its probe run is blocked by
        // a wedged GUI session on the dev host (no newly launched app can
        // open a window; task-1 report), so no macOS screenshot exists yet.
        #expect(ToyboxSheetStyle.platformDrawsClearSheet)
        #expect(ToyboxSheetStyle.current(horizontalSizeClass: nil) == .floating)
        #expect(ToyboxSheetStyle.current(horizontalSizeClass: .regular) == .floating)
        #expect(ToyboxSheetStyle.current(horizontalSizeClass: .compact) == .filled)
    }

    // MARK: - Hosted artifacts (RenderRasterProbe is AppKit-backed)

    @MainActor
    @Test("each sheet style writes a PNG artifact when TOYBOX_ARTIFACT_DIR is set")
    func sheetStyleArtifacts() throws {
        let directory = Self.artifactDirectory()
        func card(style: ToyboxSheetStyle) -> some View {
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
        // Floating shows the card on the ground with outline + hard shadow;
        // filled simulates the sheet filled with the card colour, so the
        // card's slab chrome is gone.
        let floating = try rasterizeHostedView(
            card(style: .floating)
                .padding(30)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .toyboxSurface(),
            size: Self.canvasSize,
            colorScheme: .light,
            outputURL: directory.appendingPathComponent("sheet-style-floating.png")
        )
        let filled = try rasterizeHostedView(
            card(style: .filled)
                .padding(30)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(ToyboxTheme.light.card),
            size: Self.canvasSize,
            colorScheme: .light,
            outputURL: directory.appendingPathComponent("sheet-style-filled.png")
        )
        #expect(
            differingPixelFraction(floating, filled) > 0.005,
            "floating and filled cards must render differently (outline/shadow chrome)"
        )
        for url in [
            directory.appendingPathComponent("sheet-style-floating.png"),
            directory.appendingPathComponent("sheet-style-filled.png")
        ] {
            let data = try #require(try? Data(contentsOf: url), "missing PNG at \(url.path)")
            #expect(data.count > 8, "PNG at \(url.path) is empty")
        }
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
