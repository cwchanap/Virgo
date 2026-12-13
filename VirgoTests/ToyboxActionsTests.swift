// VirgoTests/ToyboxActionsTests.swift
import SwiftUI
import Testing
@testable import Virgo

@Suite("Toybox actions — slab card and buttons")
struct ToyboxActionsTests {
    // MARK: - Touch target enforcement (all platforms)

    @Test("round icon diameter clamps to the 44pt touch target")
    func roundIconTouchTarget() {
        #expect(ToyboxRoundIconButtonStyle(diameter: 20).resolvedDiameter >= ToyboxMetrics.minTouchTarget)
    }

    @Test("outline button height clamps to the 44pt touch target")
    func outlineTouchTarget() {
        #expect(ToyboxOutlineButtonStyle(minHeight: 20).resolvedMinHeight >= ToyboxMetrics.minTouchTarget)
    }

#if os(macOS)
    // MARK: - Hosted press/disabled matrix (RenderRasterProbe is AppKit-backed)

    /// Fixed canvas per variant: the button sits top-leading, the candy marker
    /// is pinned at a fixed offset far right of every button footprint. Any
    /// parent-layout reflow between states moves the marker pixels.
    private static let pressCanvasSize = CGSize(width: 320, height: 88)
    /// Columns right of this bound contain only background + the pinned marker.
    private static let reflowSafeColumn = 200

    @MainActor
    @Test("press and disabled states differ from resting without sibling reflow")
    func buttonStatesDifferWithoutSiblingReflow() throws {
        try assertPressBehavior("ink pill") { press, disabled in
            AnyView(
                ToyboxInkPillButton("Play", systemImage: "play.fill", previewPressed: press) {}
                    .disabled(disabled)
            )
        }
        try assertPressBehavior("outline") { press, disabled in
            AnyView(
                ToyboxOutlineButton("Retry", systemImage: "arrow.clockwise", previewPressed: press) {}
                    .disabled(disabled)
            )
        }
        try assertPressBehavior("round icon") { press, disabled in
            AnyView(
                ToyboxRoundIconButton(
                    systemImage: "arrow.counterclockwise",
                    accessibilityLabel: "Restart",
                    previewPressed: press
                ) {}
                .disabled(disabled)
            )
        }
        try assertPressBehavior("destructive") { press, disabled in
            AnyView(
                ToyboxDestructiveButton("Delete song…", previewPressed: press) {}
                    .disabled(disabled)
            )
        }
    }

    @MainActor
    private func assertPressBehavior(
        _ name: String,
        make: @MainActor (_ press: Bool, _ disabled: Bool) -> AnyView
    ) throws {
        let resting = try rasterizePressCanvas(make(false, false))
        let pressed = try rasterizePressCanvas(make(true, false))
        let disabled = try rasterizePressCanvas(make(false, true))

        let buttonColumns = 0..<Self.reflowSafeColumn
        #expect(
            differingFraction(pressed, resting, columns: buttonColumns) > 0.005,
            "\(name): pressed render must differ from resting"
        )
        #expect(
            differingFraction(disabled, resting, columns: buttonColumns) > 0.005,
            "\(name): disabled render must differ from resting"
        )
        #expect(
            regionIdentical(pressed, resting, fromColumn: Self.reflowSafeColumn),
            "\(name): sibling marker pixels changed on press — parent layout reflowed"
        )
        #expect(
            regionIdentical(disabled, resting, fromColumn: Self.reflowSafeColumn),
            "\(name): sibling marker pixels changed when disabled — parent layout reflowed"
        )
    }

    @MainActor
    private func rasterizePressCanvas(_ button: some View) throws -> RasterBitmap {
        try rasterizeHostedView(
            pressCanvas(button: { button }),
            size: Self.pressCanvasSize,
            colorScheme: .light
        )
    }

    private func pressCanvas<Sample: View>(@ViewBuilder button: () -> Sample) -> some View {
        ZStack(alignment: .topLeading) {
            button()
                .padding(20)
            RoundedRectangle(cornerRadius: 4)
                .fill(ToyboxCandy.mint.color)
                .frame(width: 16, height: 16)
                .padding(.leading, 260)
                .padding(.top, 36)
        }
        .frame(
            width: Self.pressCanvasSize.width,
            height: Self.pressCanvasSize.height,
            alignment: .topLeading
        )
        .background(Color(hex: 0xFFFFFF))
    }

#if DEBUG
    // MARK: - Actions gallery (references the DEBUG-only gallery section)

    private static let gallerySize = CGSize(width: 1280, height: 1400)

    @MainActor
    @Test("actions gallery renders light and dark and writes labeled PNGs")
    func actionsGalleryRendersLightAndDarkWithPNGArtifacts() throws {
        let directory = Self.artifactDirectory()
        let lightURL = directory.appendingPathComponent("actions-light.png")
        let darkURL = directory.appendingPathComponent("actions-dark.png")

        // Expand to the full canvas so `.toyboxSurface()` paints ground over
        // every pixel — otherwise the centered section leaves transparent bands
        // and the edge-clipping check would compare transparent to transparent.
        let light = try rasterizeHostedView(
            ToyboxActionsGallerySection()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .toyboxSurface(),
            size: Self.gallerySize,
            colorScheme: .light,
            outputURL: lightURL
        )
        let dark = try rasterizeHostedView(
            ToyboxActionsGallerySection()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .toyboxSurface(),
            size: Self.gallerySize,
            colorScheme: .dark,
            outputURL: darkURL
        )

        // Nothing clips: the probe buffer is top-down, so the first and last
        // rows are pure ground when content fits the canvas.
        let groundPixel = light.pixel(at: 0)
        let edgeRowCount = 8 * light.width
        let edgeRows = (0..<edgeRowCount).map { light.pixel(at: $0) }
            + (light.pixelCount - edgeRowCount..<light.pixelCount).map { light.pixel(at: $0) }
        #expect(
            edgeRows.allSatisfy { channelDelta($0, groundPixel) <= 12 },
            "actions gallery content clipped at a canvas edge"
        )

        let minimumInk = Int(Self.gallerySize.width * Self.gallerySize.height / 50)
        for (bitmap, label) in [(light, "light"), (dark, "dark")] {
            let background = bitmap.pixel(at: 0)
            let ink = bitmap.count { channelDelta($0, background) > 12 }
            #expect(ink > minimumInk, "\(label) render has no ink")
        }
        #expect(differingPixelFraction(light, dark) > 0.05, "actions gallery light and dark renders must differ")

        for url in [lightURL, darkURL] {
            let data = try #require(try? Data(contentsOf: url), "missing PNG at \(url.path)")
            #expect(data.count > 8, "PNG at \(url.path) is empty")
        }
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

    // MARK: - Hosted accessibility

    @MainActor
    @Test("hosted accessibility tree exposes visible labels and the explicit icon label")
    func hostedAccessibilityExposesButtonLabels() {
        let viewport = CGSize(width: 560, height: 400)
        let canvas = VStack(alignment: .leading, spacing: 16) {
            ToyboxInkPillButton("Play", systemImage: "play.fill") {}
            ToyboxOutlineButton("Retry", systemImage: "arrow.clockwise") {}
            ToyboxRoundIconButton(systemImage: "arrow.counterclockwise", accessibilityLabel: "Restart") {}
            ToyboxDestructiveButton("Delete song…") {}
        }
        .padding(24)
        .frame(width: viewport.width, height: viewport.height, alignment: .topLeading)
        .toyboxSurface()

        let dump = hostedAccessibilityLabels(of: canvas, viewport: viewport)
        for label in ["Play", "Retry", "Restart", "Delete song…"] {
            #expect(
                dump.labels.contains(label),
                "missing accessibility label “\(label)”; tree exposed: \(dump.nodeKinds)"
            )
        }
    }
#endif // os(macOS)
}

#if os(macOS)
// MARK: - Pixel comparison helpers (file-private; shared shape with ToyboxDesignSystemTests)

private func channelDelta(_ a: RasterPixel, _ b: RasterPixel) -> Int {
    abs(Int(a.red) - Int(b.red))
        + abs(Int(a.green) - Int(b.green))
        + abs(Int(a.blue) - Int(b.blue))
}

/// Fraction of pixels differing (channel delta > 24) across `columns`.
private func differingFraction(_ a: RasterBitmap, _ b: RasterBitmap, columns: Range<Int>) -> Double {
    guard a.width == b.width, a.height == b.height, !columns.isEmpty else { return 1 }
    var differing = 0
    for y in 0..<a.height {
        for x in columns where channelDelta(a.pixel(at: y * a.width + x), b.pixel(at: y * b.width + x)) > 24 {
            differing += 1
        }
    }
    let total = a.height * columns.count
    return Double(differing) / Double(total)
}

/// Whole-pixel identity of the region right of `fromColumn` (2-channel-unit
/// tolerance for antialiasing jitter between two mounts of identical layout).
private func regionIdentical(_ a: RasterBitmap, _ b: RasterBitmap, fromColumn: Int) -> Bool {
    guard a.width == b.width, a.height == b.height else { return false }
    for y in 0..<a.height {
        for x in fromColumn..<a.width
        where channelDelta(a.pixel(at: y * a.width + x), b.pixel(at: y * b.width + x)) > 2 {
            return false
        }
    }
    return true
}

private func differingPixelFraction(_ a: RasterBitmap, _ b: RasterBitmap) -> Double {
    guard a.pixelCount == b.pixelCount, a.pixelCount > 0 else { return 1 }
    let differing = (0..<a.pixelCount).filter { channelDelta(a.pixel(at: $0), b.pixel(at: $0)) > 24 }.count
    return Double(differing) / Double(a.pixelCount)
}
#endif
