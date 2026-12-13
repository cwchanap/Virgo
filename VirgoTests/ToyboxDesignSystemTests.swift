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
    private static let gallerySize = CGSize(width: 1280, height: 1760)

    @MainActor
    @Test("native controls render per-view appearance, independent of runner mode")
    func hostedNativeControlAppearanceAgreement() throws {
        let sample = nativeControlSample
        let light = try rasterizeHostedView(sample, size: Self.probeSize, colorScheme: .light)
        let dark = try rasterizeHostedView(sample, size: Self.probeSize, colorScheme: .dark)
        #expect(differingPixelFraction(light, dark) > 0.05, "light and dark hosted renders must differ")

        // Mirror the probe's hosting setup so effectiveAppearance is inspectable:
        // per-view NSAppearance must win without any window or global NSApp state.
        for (scheme, expected) in [(ColorScheme.light, NSAppearance.Name.aqua), (.dark, .darkAqua)] {
            let root = AnyView(
                sample.frame(width: Self.probeSize.width, height: Self.probeSize.height)
                    .environment(\.colorScheme, scheme)
            )
            let hosting = NSHostingView(rootView: root)
            hosting.appearance = NSAppearance(named: expected)
            hosting.layoutSubtreeIfNeeded()
            #expect(hosting.effectiveAppearance.name == expected)
        }
    }

    @MainActor
    @Test("gallery section renders light and dark and writes labeled PNGs")
    func galleryRendersLightAndDarkWithPNGArtifacts() throws {
        let section = ToyboxFoundationsGallerySection().toyboxSurface()
        let directory = Self.artifactDirectory()
        let lightURL = directory.appendingPathComponent("toybox-foundations-light.png")
        let darkURL = directory.appendingPathComponent("toybox-foundations-dark.png")

        let light = try rasterizeHostedView(section, size: Self.gallerySize, colorScheme: .light, outputURL: lightURL)
        let dark = try rasterizeHostedView(section, size: Self.gallerySize, colorScheme: .dark, outputURL: darkURL)

        // Content must fit the canvas so nothing clips: the probe's buffer stores
        // the visual bottom in its first rows, and the gallery's bottom margin is
        // pure ground when nothing overflows the render height.
        let groundPixel = light.pixel(at: 0)
        let bottomRows = (0..<(8 * light.width)).map { light.pixel(at: $0) }
        #expect(
            bottomRows.allSatisfy { channelDelta($0, groundPixel) <= 12 },
            "gallery content clipped at the bottom edge"
        )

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

    @MainActor
    @Test("nil colorScheme and outputURL preserve the original hosted behavior")
    func hostedProbeDefaultsUnchanged() throws {
        let size = CGSize(width: 48, height: 32)
        let view = Rectangle().fill(Color(hex: 0xFF6B4A))
        let hosted = try rasterizeHostedView(view, size: size)
        let plain = try rasterizeView(view, size: size)
        let centerIndex = Int(size.height / 2) * Int(size.width) + Int(size.width / 2)
        #expect(closeTo(hosted.pixel(at: centerIndex), red: 255, green: 107, blue: 74))
        #expect(closeTo(plain.pixel(at: centerIndex), red: 255, green: 107, blue: 74))
    }

    // MARK: - Helpers

    /// Representative AppKit-backed native SwiftUI controls inside a Toybox surface.
    private var nativeControlSample: some View {
        VStack(spacing: 18) {
            TextField("Song title", text: .constant("Thunder Beat"))
            Toggle("Metronome", isOn: .constant(true))
            Slider(value: .constant(0.5))
        }
        .padding(24)
        .toyboxSurface()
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
