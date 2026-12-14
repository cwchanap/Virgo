// VirgoTests/ToyboxDesignSystemTests.swift
import SwiftUI
import Testing
@testable import Virgo

#if os(macOS)
import AppKit
#endif

@Suite("Toybox design system")
struct ToyboxDesignSystemTests {
    // MARK: - Theme hex values

    @Test("light theme hex values match the spec exactly")
    func lightThemeHexes() throws {
        let theme = ToyboxTheme.light
        try assertHex(theme.ground, 0xEFE9FF, role: "ground")
        try assertHex(theme.card, 0xFFFFFF, role: "card")
        try assertHex(theme.ink, 0x17131F, role: "ink")
        try assertHex(theme.mutedText, 0x4A4458, role: "mutedText")
        try assertHex(theme.outline, 0x17131F, role: "outline")
        try assertHex(theme.unavailableOutline, 0x7F7890, role: "unavailableOutline")
        try assertHex(theme.shadow, 0x17131F, role: "shadow")
        try assertHex(theme.selectedFill, 0x17131F, role: "selectedFill")
        try assertHex(theme.selectedText, 0xFFFFFF, role: "selectedText")
        try assertHex(theme.neutralChip, 0xE4DBFB, role: "neutralChip")
        try assertHex(theme.textOnCandy, 0x17131F, role: "textOnCandy")
        try assertHex(theme.progress, 0xB79CFF, role: "progress")
        try assertHex(theme.alert, 0xFF94CE, role: "alert")
    }

    @Test("dark theme hex values match the spec exactly")
    func darkThemeHexes() throws {
        let theme = ToyboxTheme.dark
        try assertHex(theme.ground, 0x1D182B, role: "ground")
        try assertHex(theme.card, 0x2C2542, role: "card")
        try assertHex(theme.ink, 0xF7F3FF, role: "ink")
        try assertHex(theme.mutedText, 0xCBC2E2, role: "mutedText")
        try assertHex(theme.outline, 0x7D72A3, role: "outline")
        try assertHex(theme.unavailableOutline, 0x7D72A3, role: "unavailableOutline")
        try assertHex(theme.shadow, 0x0B0911, role: "shadow")
        try assertHex(theme.selectedFill, 0xF7F3FF, role: "selectedFill")
        try assertHex(theme.selectedText, 0x17131F, role: "selectedText")
        try assertHex(theme.neutralChip, 0x3B3258, role: "neutralChip")
        try assertHex(theme.textOnCandy, 0x17131F, role: "textOnCandy")
        try assertHex(theme.progress, 0xB79CFF, role: "progress")
        try assertHex(theme.alert, 0xFF94CE, role: "alert")
    }

    @Test("resolve maps dark to dark and light (and unknown) to light")
    func themeResolution() {
        #expect(ToyboxTheme.resolve(.light) == .light)
        #expect(ToyboxTheme.resolve(.dark) == .dark)
        #expect(ToyboxTheme.light != ToyboxTheme.dark)
    }

    // MARK: - Candy palette

    @Test("candy order and hex values are immutable")
    func candyOrderAndHexes() {
        #expect(Array(ToyboxCandy.allCases) == [.tomato, .mint, .sun, .sky, .pink, .grape])
        #expect(ToyboxCandy.tomato.hex == 0xFF6B4A)
        #expect(ToyboxCandy.mint.hex == 0x35D6AE)
        #expect(ToyboxCandy.sun.hex == 0xFFD23F)
        #expect(ToyboxCandy.sky.hex == 0x6BB2FF)
        #expect(ToyboxCandy.pink.hex == 0xFF94CE)
        #expect(ToyboxCandy.grape.hex == 0xB79CFF)
    }

    @Test("candy display names")
    func candyDisplayNames() {
        #expect(ToyboxCandy.tomato.displayName == "Tomato")
        #expect(ToyboxCandy.mint.displayName == "Mint")
        #expect(ToyboxCandy.sun.displayName == "Sun")
        #expect(ToyboxCandy.sky.displayName == "Sky")
        #expect(ToyboxCandy.pink.displayName == "Pink")
        #expect(ToyboxCandy.grape.displayName == "Grape")
    }

    // MARK: - Judgment colors

    @Test("judgment candy and label mapping is exhaustive")
    func judgmentMapping() throws {
        #expect(TimingAccuracy.perfect.toyboxCandy == .mint)
        #expect(TimingAccuracy.great.toyboxCandy == .sky)
        #expect(TimingAccuracy.good.toyboxCandy == .sun)
        #expect(TimingAccuracy.miss.toyboxCandy == .tomato)
        let allCases: [TimingAccuracy] = [.perfect, .great, .good, .miss]
        try #require(allCases.count == 4)
        for accuracy in allCases {
            #expect(accuracy.toyboxColor == accuracy.toyboxCandy.color)
        }
        #expect(TimingAccuracy.perfect.toyboxLabel == "Perfect")
        #expect(TimingAccuracy.great.toyboxLabel == "Great")
        #expect(TimingAccuracy.good.toyboxLabel == "Good")
        #expect(TimingAccuracy.miss.toyboxLabel == "Miss")
    }

    // MARK: - Metrics & type constants

    @Test("metrics pin the foundations mockup constants")
    func metricsConstants() {
        #expect(ToyboxMetrics.outlineWidth == 3)
        #expect(ToyboxMetrics.sliderTrackOutlineWidth == 2.5)
        #expect(ToyboxMetrics.previewBadgeOutlineWidth == 2.5)
        #expect(ToyboxMetrics.dashedOutlineWidth == 2)
        #expect(ToyboxMetrics.cardRadius == 26)
        #expect(ToyboxMetrics.smallCardRadius == 22)
        #expect(ToyboxMetrics.pillRadius == 24)
        #expect(ToyboxMetrics.segmentedShellRadius == 28)
        #expect(ToyboxMetrics.segmentRadius == 22)
        #expect(ToyboxMetrics.chipRadius == 11)
        #expect(ToyboxMetrics.stickerRadius == 16)
        #expect(ToyboxMetrics.statTileRadius == 16)
        #expect(ToyboxMetrics.confirmCardRadius == 28)
        #expect(ToyboxMetrics.swatchRadius == 18)
        #expect(ToyboxMetrics.minTouchTarget == 44)
        #expect(ToyboxMetrics.pillHeight == 48)
        #expect(ToyboxMetrics.segmentHeight == 44)
        #expect(ToyboxMetrics.segmentedInset == 4)
        #expect(ToyboxMetrics.segmentedGap == 4)
        #expect(ToyboxMetrics.chipHeight == 32)
        #expect(ToyboxMetrics.statTileHeight == 60)
        #expect(ToyboxMetrics.virgoStickerHeight == 52)
        #expect(ToyboxMetrics.difficultyPadSize == 38)
        #expect(ToyboxMetrics.drumRingOuter == 84)
        #expect(ToyboxMetrics.drumRingInner == 53)
        #expect(ToyboxMetrics.drumRingCompactOuter == 56)
        #expect(ToyboxMetrics.drumRingCompactInner == 35)
        #expect(ToyboxMetrics.drumRingRowOuter == 48)
        #expect(ToyboxMetrics.drumRingRowInner == 30)
        #expect(ToyboxMetrics.confirmCardWidth == 440)
        #expect(ToyboxMetrics.cardShadow == 6)
        #expect(ToyboxMetrics.smallShadow == 4)
        #expect(ToyboxMetrics.sheetShadow == 10)
        #expect(ToyboxMetrics.confirmShadow == 8)
        #expect(ToyboxMetrics.knobShadow == 2)
        #expect(ToyboxMetrics.noShadow == 0)
        #expect(ToyboxMetrics.splitBreakpoint == 800)
        #expect(ToyboxMetrics.defaultListWidth == 392)
        #expect(ToyboxMetrics.defaultColumnSpacing == 26)
    }

    @Test("type weights and tracking constants match the spec")
    func typeConstants() {
        #expect(ToyboxFontWeight.medium.rawValue == 500)
        #expect(ToyboxFontWeight.bold.rawValue == 700)
        #expect(ToyboxFontWeight.extraBold.rawValue == 800)
        #expect(ToyboxFontWeight.black.rawValue == 900)
        #expect(ToyboxType.displayTracking == -0.88)
        #expect(ToyboxType.labelTracking == 0.84)
        #expect(ToyboxType.statLabelTracking == 0.70)
    }

    // MARK: - Helpers

    /// Extracts the sRGB `0xRRGGBB` hex a `Color` resolves to. Toybox colors are
    /// constructed in sRGB, so round-tripping through CGColor is lossless here.
    private func sRGBHex(_ color: Color) throws -> UInt32 {
        let cgColor = try #require(color.cgColor, "color must expose a CGColor")
        let sRGB = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let cg = cgColor.converted(to: sRGB, intent: .defaultIntent, options: nil) ?? cgColor
        let comps = try #require(cg.components, "color must expose RGB components")
        try #require(comps.count >= 3, "color must expose RGB components")
        func byte(_ index: Int) -> UInt32 {
            let clamped = min(max(comps[index], 0), 1)
            return UInt32((clamped * 255).rounded())
        }
        return (byte(0) << 16) | (byte(1) << 8) | byte(2)
    }

    private func assertHex(_ color: Color, _ expected: UInt32, role: String) throws {
        let actual = try sRGBHex(color)
        let actualText = String(actual, radix: 16)
        let expectedText = String(expected, radix: 16)
        #expect(actual == expected, "role \(role): #\(actualText) but expected #\(expectedText)")
    }

#if os(macOS)
    // MARK: - Hosted rendering (macOS only; RenderRasterProbe is AppKit-backed)

    private static let probeSize = CGSize(width: 320, height: 220)
    private static let gallerySize = CGSize(width: 1280, height: 1840)

    @MainActor
    @Test("native controls render per-view appearance, independent of runner mode")
    func hostedNativeControlAppearanceAgreement() throws {
        let lightRecord = AppearanceProbeRecord()
        let darkRecord = AppearanceProbeRecord()
        let appAppearanceBefore = NSApp.appearance

        let light = try rasterizeHostedView(
            nativeControlSample(probe: HostedAppearanceProbe(record: lightRecord)),
            size: Self.probeSize,
            colorScheme: .light
        )
        let dark = try rasterizeHostedView(
            nativeControlSample(probe: HostedAppearanceProbe(record: darkRecord)),
            size: Self.probeSize,
            colorScheme: .dark
        )

        // The sample's background is a FIXED neutral gray in both schemes, so the
        // bitmap difference can only come from the AppKit-backed controls themselves
        // switching .aqua -> .darkAqua inside rasterizeHostedView.
        #expect(differingPixelFraction(light, dark) > 0.05, "light and dark hosted renders must differ")

        // The probe sat INSIDE the hosted render and reported on the capture host
        // itself: SwiftUI's environment, the NSHostingView's explicit appearance,
        // its effective appearance, and the probe view's effective appearance must
        // all agree per-view, never per-app — so the bitmap difference above is
        // attributable to AppKit appearance propagation.
        assertProbeAgreement(lightRecord, scheme: .light, appearance: .aqua)
        assertProbeAgreement(darkRecord, scheme: .dark, appearance: .darkAqua)
        #expect(NSApp.appearance == appAppearanceBefore, "rasterizeHostedView must not mutate NSApp.appearance")
    }

    // The gallery section type is #if DEBUG-only in the app target; guard the
    // test so non-DEBUG test builds still compile.
    #if DEBUG
    @MainActor
    @Test("gallery section renders light and dark and writes labeled PNGs")
    func galleryRendersLightAndDarkWithPNGArtifacts() throws {
        let directory = Self.artifactDirectory()
        let lightURL = directory.appendingPathComponent("toybox-foundations-light.png")
        let darkURL = directory.appendingPathComponent("toybox-foundations-dark.png")

        func render(_ colorScheme: ColorScheme, outputURL: URL) throws -> RasterBitmap {
            try rasterizeHostedView(
                ToyboxFoundationsGallerySection()
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .toyboxSurface(),
                size: Self.gallerySize,
                colorScheme: colorScheme,
                outputURL: outputURL
            )
        }
        let light = try render(.light, outputURL: lightURL)
        let dark = try render(.dark, outputURL: darkURL)

        // Content must fit the canvas: ALL FOUR 1px border edges (top/bottom
        // rows, left/right columns) match the RESOLVED ground sRGB color in
        // BOTH schemes — never a transparent pixel and never a clipped slab.
        for (bitmap, scheme, label) in [(light, ColorScheme.light, "light"), (dark, .dark, "dark")] {
            let expectedGround = rasterPixel(hex: try sRGBHex(ToyboxTheme.resolve(scheme).ground))
            #expect(
                borderPixels(of: bitmap).allSatisfy { channelDelta($0, expectedGround) <= 12 },
                "\(label) foundations gallery content clipped at a canvas edge"
            )
        }

        let minimumInk = Int(Self.gallerySize.width * Self.gallerySize.height / 50)
        for (bitmap, label) in [(light, "light"), (dark, "dark")] {
            let background = bitmap.pixel(at: 0)
            let ink = inkCount(bitmap, background: background)
            #expect(ink > minimumInk, "\(label) render has no ink")
        }
        #expect(differingPixelFraction(light, dark) > 0.05, "gallery light and dark renders must differ")

        for url in [lightURL, darkURL] {
            let data = try #require(try? Data(contentsOf: url), "missing PNG at \(url.path)")
            try #require(data.count > 8, "PNG at \(url.path) is empty")
            let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
            #expect(Array(data.prefix(8)) == signature, "\(url.lastPathComponent) is not a PNG")
        }
    }

    #endif // DEBUG

    @MainActor
    @Test("nil colorScheme and outputURL preserve the original hosted behavior")
    func hostedProbeDefaultsUnchanged() throws {
        let size = CGSize(width: 48, height: 32)
        let rectangle = Rectangle().fill(Color(hex: 0xFF6B4A))
        let record = AppearanceProbeRecord()
        let hosted = try rasterizeHostedView(rectangle.background(HostedAppearanceProbe(record: record)), size: size)
        let plain = try rasterizeView(rectangle, size: size)
        let centerIndex = Int(size.height / 2) * Int(size.width) + Int(size.width / 2)
        #expect(closeTo(hosted.pixel(at: centerIndex), red: 255, green: 107, blue: 74))
        #expect(closeTo(plain.pixel(at: centerIndex), red: 255, green: 107, blue: 74))

        // With colorScheme: nil the capture host keeps NO explicit appearance —
        // exactly the original behavior, still inspected on the real host.
        #expect(record.rootIsHostingView, "probe must inspect the NSHostingView capture host itself")
        #expect(record.rootAppearanceName == nil, "colorScheme: nil must leave the capture host appearance unset")
    }

    @MainActor
    @Test("slab rests inside its frame and presses into the shadow footprint without reflow")
    func slabRestAndPressGeometry() throws {
        let white = RasterPixel(red: 255, green: 255, blue: 255, alpha: 255)
        let ink = RasterPixel(red: 23, green: 19, blue: 31, alpha: 255) // #17131F
        let candy = RasterPixel(red: 255, green: 107, blue: 74, alpha: 255) // #FF6B4A
        let resting = try rasterizeView(slabCanvas(isPressed: false), size: slabCanvasSize)
        let pressed = try rasterizeView(slabCanvas(isPressed: true), size: slabCanvasSize)

        // Centered 120×60 slab: layout origin (20, 20); the offset shadow extends
        // the resting footprint to (20, 20)-(146, 86).
        let restingFootprint = CGRect(x: 20, y: 20, width: 126, height: 66)
        #expect(
            outsideFootprintInk(resting, footprint: restingFootprint) == 0,
            "resting slab inflated past 120×60 + shadow; canvas must stay white outside"
        )
        for point in [(143, 40), (143, 60), (60, 83), (100, 83)] {
            expectPixel(resting, point.0, point.1, ink, "resting shadow ink on the offset edge")
        }
        expectPixel(resting, 60, 45, candy, "resting fill inside the resting origin")
        expectPixel(resting, 21, 40, ink, "resting inset outline on the top-left border")
        expectPixel(resting, 60, 21, ink, "resting inset outline on the top border")

        // Pressed: the slab shifts by (6, 6) into the shadow footprint
        // (26, 26)-(146, 86): shadow hidden, zero parent-layout reflow, and the
        // old top-left corner returns to white.
        let pressedFootprint = CGRect(x: 26, y: 26, width: 120, height: 60)
        #expect(
            outsideFootprintInk(pressed, footprint: pressedFootprint) == 0,
            "pressed slab ink escaped origin + size + shadowOffset"
        )
        expectPixel(pressed, 130, 45, candy, "pressed fill shifted into the shadow footprint")
        expectPixel(pressed, 144, 40, ink, "pressed outline lands on the resting shadow far edge")
        expectPixel(pressed, 60, 84, ink, "pressed outline lands on the resting shadow far edge")
        for point in [(21, 21), (60, 21)] {
            expectPixel(pressed, point.0, point.1, white, "old top-left slab area returns to white")
        }
    }

    // MARK: - Helpers

    /// AppKit-backed native SwiftUI controls on a FIXED neutral background
    /// (identical in both schemes) with the appearance probe embedded, so any
    /// light/dark bitmap difference comes from the controls themselves.
    private func nativeControlSample(probe: HostedAppearanceProbe) -> some View {
        VStack(spacing: 16) {
            Toggle("Metronome", isOn: .constant(true))
                .toggleStyle(.switch)
            TextField("Song title", text: .constant("Thunder Beat"))
            Picker("Style", selection: .constant(1)) {
                Text("Rock").tag(1)
                Text("Jazz").tag(2)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: 0xECECEC))
        .background(probe)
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

    private func channelDelta(_ a: RasterPixel, _ b: RasterPixel) -> Int {
        abs(Int(a.red) - Int(b.red))
            + abs(Int(a.green) - Int(b.green))
            + abs(Int(a.blue) - Int(b.blue))
    }

    private func differingPixelFraction(_ a: RasterBitmap, _ b: RasterBitmap) -> Double {
        guard a.pixelCount == b.pixelCount, a.pixelCount > 0 else { return 1 }
        var differing = 0
        for index in 0..<a.pixelCount where channelDelta(a.pixel(at: index), b.pixel(at: index)) > 24 {
            differing += 1
        }
        return Double(differing) / Double(a.pixelCount)
    }

    private func inkCount(_ bitmap: RasterBitmap, background: RasterPixel) -> Int {
        bitmap.count { pixel in channelDelta(pixel, background) > 12 }
    }

    private func closeTo(_ pixel: RasterPixel, red: UInt8, green: UInt8, blue: UInt8) -> Bool {
        channelDelta(pixel, RasterPixel(red: red, green: green, blue: blue, alpha: 255)) <= 6
    }

    #endif
}

#if os(macOS)
// MARK: - Hosted-render probe & pixel helpers (stateless; file-private by design)

/// Records what SwiftUI's environment and AppKit's appearances were inside a
/// hosted render — the probe writes during updateNSView/layout, the test reads
/// after rasterizing. Appearances are read from the actual capture host (the
/// outermost NSView, the NSHostingView the rasterizer snapshots), not the probe's
/// own subview, which could carry an appearance override of its own.
private final class AppearanceProbeRecord {
    var colorScheme: ColorScheme?
    var rootIsHostingView = false
    var rootAppearanceName: NSAppearance.Name?
    var rootBestMatch: NSAppearance.Name?
    var nsViewBestMatch: NSAppearance.Name?

    /// Walks `nsView.superview` up to the capture root and records the host's
    /// explicit + effective appearances alongside the probe view's own.
    func capture(from nsView: NSView) {
        var root: NSView = nsView
        while let parent = root.superview { root = parent }
        rootIsHostingView = String(describing: type(of: root)).contains("NSHostingView")
        rootAppearanceName = root.appearance?.name
        rootBestMatch = root.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua])
        nsViewBestMatch = nsView.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua])
    }
}

/// Test-only representable embedded in the hosted render itself: captures the
/// SwiftUI `colorScheme` environment AND the AppKit appearance the capture host
/// actually resolved. Recording re-runs on attach and on every layout pass so
/// the final read reflects the state at snapshot time, not first touch.
private struct HostedAppearanceProbe: NSViewRepresentable {
    let record: AppearanceProbeRecord

    func makeNSView(context: Context) -> NSView { ProbeView(record: record) }

    func updateNSView(_ nsView: NSView, context: Context) {
        record.colorScheme = context.environment.colorScheme
        record.capture(from: nsView)
    }

    private final class ProbeView: NSView {
        let record: AppearanceProbeRecord

        init(record: AppearanceProbeRecord) {
            self.record = record
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func viewDidMoveToSuperview() {
            super.viewDidMoveToSuperview()
            record.capture(from: self)
        }

        override func layout() {
            super.layout()
            record.capture(from: self)
        }
    }
}

/// The slab pixel-test subject: an explicit 120×60 slab centered in a fixed
/// white canvas.
private let slabCanvasSize = CGSize(width: 160, height: 100)

private func slabCanvas(isPressed: Bool) -> some View {
    Color.clear
        .frame(width: 120, height: 60)
        .toyboxSlab(
            fill: Color(hex: 0xFF6B4A),
            outlineColor: Color(hex: 0x17131F),
            outlineWidth: 3,
            cornerRadius: 12,
            shadowOffset: 6,
            isPressed: isPressed
        )
        .frame(width: slabCanvasSize.width, height: slabCanvasSize.height)
        .background(Color(hex: 0xFFFFFF))
}

/// Samples a pixel at visual top-left coordinates; the probe buffer is
/// top-down (row 0 is the visual top row).
private func visualPixel(_ bitmap: RasterBitmap, x: Int, y: Int) -> RasterPixel {
    bitmap.pixel(at: y * bitmap.width + x)
}

/// Counts non-white pixels whose visual coordinates fall outside `footprint`
/// (plus a 2px antialiasing margin) — 0 proves the render stayed contained.
private func outsideFootprintInk(_ bitmap: RasterBitmap, footprint: CGRect) -> Int {
    let margin = 2
    var count = 0
    for y in 0..<bitmap.height {
        for x in 0..<bitmap.width {
            let inside = x >= Int(footprint.minX) - margin && x <= Int(footprint.maxX) + margin
                && y >= Int(footprint.minY) - margin && y <= Int(footprint.maxY) + margin
            let pixel = bitmap.pixel(at: y * bitmap.width + x)
            let delta = abs(Int(pixel.red) - 255) + abs(Int(pixel.green) - 255) + abs(Int(pixel.blue) - 255)
            if !inside, delta > 6 {
                count += 1
            }
        }
    }
    return count
}

/// Asserts the visual-coordinate pixel matches `expected` within tolerance.
private func expectPixel(_ bitmap: RasterBitmap, _ x: Int, _ y: Int, _ expected: RasterPixel, _ label: String) {
    let pixel = visualPixel(bitmap, x: x, y: y)
    let delta = abs(Int(pixel.red) - Int(expected.red))
        + abs(Int(pixel.green) - Int(expected.green))
        + abs(Int(pixel.blue) - Int(expected.blue))
    #expect(delta <= 6, "\(label) at visual (\(x), \(y))")
}
/// Builds the expected probe pixel for a resolved sRGB hex value.
private func rasterPixel(hex: UInt32) -> RasterPixel {
    RasterPixel(
        red: UInt8((hex >> 16) & 0xFF),
        green: UInt8((hex >> 8) & 0xFF),
        blue: UInt8(hex & 0xFF),
        alpha: 255
    )
}

/// The four 1px canvas border edges: top and bottom rows, left and right columns.
private func borderPixels(of bitmap: RasterBitmap) -> [RasterPixel] {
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

/// Every appearance signal must agree on the capture host: SwiftUI's
/// environment, the NSHostingView's explicit + effective appearance, and the
/// probe view's own effective appearance.
private func assertProbeAgreement(
    _ record: AppearanceProbeRecord, scheme: ColorScheme, appearance: NSAppearance.Name
) {
    #expect(record.colorScheme == scheme)
    #expect(record.rootIsHostingView, "probe must inspect the NSHostingView capture host itself")
    #expect(record.rootAppearanceName == appearance, "capture host must carry the explicit appearance")
    #expect(record.rootBestMatch == appearance)
    #expect(record.nsViewBestMatch == appearance)
}
#endif
