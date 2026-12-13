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

    /// Fixed canvas per variant: the button and the candy marker are siblings
    /// in a real `HStack(spacing: 16)`, so the marker's laid-out position
    /// depends on the button's measured size — any press-time change to the
    /// button's width or height shifts the marker's pixels.
    private static let pressCanvasSize = CGSize(width: 320, height: 88)
    private static let markerSide: CGFloat = 16

    @MainActor
    @Test("pill/outline/destructive buttons keep a 44pt minimum width for tiny labels")
    func buttonsEnforceMinimumTouchWidth() {
        for button in [
            AnyView(ToyboxInkPillButton("") {}),
            AnyView(ToyboxOutlineButton("") {}),
            AnyView(ToyboxDestructiveButton("", systemImage: nil) {})
        ] {
            let host = NSHostingView(rootView: button)
            host.layoutSubtreeIfNeeded()
            #expect(
                host.fittingSize.width >= ToyboxMetrics.minTouchTarget,
                "tiny-label button laid out at \(host.fittingSize.width)pt — under the 44pt touch width"
            )
        }
    }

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

        // The marker is the only mint ink; its resting bounding rect anchors
        // both the button columns and the must-not-change region. The 8pt pad
        // absorbs antialiasing so only a marker MOVE can trip the check.
        let marker = try #require(
            Self.markerBounds(of: resting),
            "\(name): marker swatch not found in resting render"
        )
        let markerRegion = marker.insetBy(dx: -8, dy: -8)
        let buttonColumns = 0..<Int(marker.minX)
        #expect(
            differingFraction(pressed, resting, columns: buttonColumns) > 0.005,
            "\(name): pressed render must differ from resting"
        )
        #expect(
            differingFraction(disabled, resting, columns: buttonColumns) > 0.005,
            "\(name): disabled render must differ from resting"
        )
        #expect(
            regionIdentical(pressed, resting, region: markerRegion),
            "\(name): sibling marker pixels changed on press — parent layout reflowed"
        )
        #expect(
            regionIdentical(disabled, resting, region: markerRegion),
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
        // Real sibling flow: the marker trails the button by exactly the 16pt
        // spacing and centers in the shared height, so reflow in EITHER axis
        // relocates the marker's pixels. The 16pt gap also keeps the resting
        // 4pt hard shadow clear of the asserted marker region.
        HStack(spacing: 16) {
            button()
            RoundedRectangle(cornerRadius: 4)
                .fill(ToyboxCandy.mint.color)
                .frame(width: Self.markerSide, height: Self.markerSide)
        }
        .frame(
            width: Self.pressCanvasSize.width,
            height: Self.pressCanvasSize.height,
            alignment: .center
        )
        .background(Color(hex: 0xFFFFFF))
    }

    /// Bounding rect of the mint marker swatch — the only mint ink in the canvas.
    private static func markerBounds(of bitmap: RasterBitmap) -> CGRect? {
        var minX = bitmap.width, minY = bitmap.height
        var maxX = -1, maxY = -1
        for y in 0..<bitmap.height {
            for x in 0..<bitmap.width where isMarkerMint(bitmap.pixel(at: y * bitmap.width + x)) {
                minX = min(minX, x)
                maxX = max(maxX, x)
                minY = min(minY, y)
                maxY = max(maxY, y)
            }
        }
        guard maxX >= 0 else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }

    /// Wide tolerance covers rasterization color drift; nothing else in the
    /// canvas comes near this hue.
    private static func isMarkerMint(_ pixel: RasterPixel) -> Bool {
        abs(Int(pixel.red) - 0x35) <= 40
            && abs(Int(pixel.green) - 0xD6) <= 40
            && abs(Int(pixel.blue) - 0xAE) <= 40
    }

#if DEBUG
    // MARK: - Actions gallery (references the DEBUG-only gallery section)

    // Height keeps the same content headroom the 1400pt canvas had before the
    // outer 20pt padding was added.
    private static let gallerySize = CGSize(width: 1280, height: 1440)

    @MainActor
    @Test("actions gallery renders light and dark and writes labeled PNGs")
    func actionsGalleryRendersLightAndDarkWithPNGArtifacts() throws {
        let directory = Self.artifactDirectory()
        let lightURL = directory.appendingPathComponent("actions-light.png")
        let darkURL = directory.appendingPathComponent("actions-dark.png")

        // The outer 20pt padding gives the slab hard shadows clearance on all
        // four sides; the infinite frame + `.toyboxSurface()` paints ground over
        // every pixel — otherwise the centered section leaves transparent bands
        // and the edge-clipping check would compare transparent to transparent.
        let light = try rasterizeHostedView(
            ToyboxActionsGallerySection()
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .toyboxSurface(),
            size: Self.gallerySize,
            colorScheme: .light,
            outputURL: lightURL
        )
        let dark = try rasterizeHostedView(
            ToyboxActionsGallerySection()
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .toyboxSurface(),
            size: Self.gallerySize,
            colorScheme: .dark,
            outputURL: darkURL
        )

        // Nothing clips: all four 1px border edges (top/bottom rows, left/right
        // columns) are pure resolved ground in BOTH schemes when content fits.
        for (bitmap, label) in [(light, "light"), (dark, "dark")] {
            let groundPixel = bitmap.pixel(at: 0)
            #expect(
                Self.borderPixels(of: bitmap).allSatisfy { channelDelta($0, groundPixel) <= 12 },
                "\(label) actions gallery content clipped at a canvas edge"
            )
        }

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

/// Whole-pixel identity of `region` (2-channel-unit tolerance for antialiasing
/// jitter between two mounts of identical layout).
private func regionIdentical(_ a: RasterBitmap, _ b: RasterBitmap, region: CGRect) -> Bool {
    guard a.width == b.width, a.height == b.height else { return false }
    let xRange = max(0, Int(region.minX))..<min(a.width, Int(region.maxX) + 1)
    let yRange = max(0, Int(region.minY))..<min(a.height, Int(region.maxY) + 1)
    for y in yRange {
        for x in xRange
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
