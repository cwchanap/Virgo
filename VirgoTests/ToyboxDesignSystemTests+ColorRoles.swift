// VirgoTests/ToyboxDesignSystemTests+ColorRoles.swift
import SwiftUI
import Testing
import Foundation
@testable import Virgo

extension ToyboxDesignSystemTests {
    // MARK: - New theme roles

    @Test("light and dark pale-tint opacity, tinted-card outline and tick match the spec")
    func newThemeHexRoles() throws {
        #expect(ToyboxThemeHex.light.paleTintOpacity == 0.16)
        #expect(ToyboxThemeHex.dark.paleTintOpacity == 0.22)
        #expect(ToyboxThemeHex.light.tintedCardOutline == 0x17131F)
        #expect(ToyboxThemeHex.dark.tintedCardOutline == 0xA99FCF)
        #expect(ToyboxThemeHex.light.tick == 0xB9B2C9)
        #expect(ToyboxThemeHex.dark.tick == 0x5B5178)
        try assertHex(ToyboxTheme.light.tintedCardOutline, 0x17131F, role: "light tintedCardOutline")
        try assertHex(ToyboxTheme.dark.tintedCardOutline, 0xA99FCF, role: "dark tintedCardOutline")
        try assertHex(ToyboxTheme.light.tick, 0xB9B2C9, role: "light tick")
        try assertHex(ToyboxTheme.dark.tick, 0x5B5178, role: "dark tick")
    }

    @Test("paleTint reproduces the twelve mockup card fills")
    func paleTintMockupHexes() throws {
        let light: [ToyboxCandy: UInt32] = [
            .tomato: 0xFFE7E2, .mint: 0xDFF8F2, .sun: 0xFFF8E0,
            .sky: 0xE7F3FF, .pink: 0xFFEEF7, .grape: 0xF3EFFF
        ]
        let dark: [ToyboxCandy: UInt32] = [
            .tomato: 0x5A3444, .mint: 0x2E4C5A, .sun: 0x5A4B41,
            .sky: 0x3A446C, .pink: 0x5A3D61, .grape: 0x4B3F6C
        ]
        let modes = [
            PaleTintMode(name: "Light", hex: .light, theme: .light, expected: light),
            PaleTintMode(name: "Dark", hex: .dark, theme: .dark, expected: dark)
        ]
        for mode in modes {
            for candy in ToyboxCandy.allCases {
                let expected = try #require(mode.expected[candy], "missing \(mode.name) \(candy)")
                #expect(mode.hex.paleTint(candy) == expected, "\(mode.name) hex paleTint \(candy)")
                try assertHex(mode.theme.paleTint(candy), expected, role: "\(mode.name) paleTint \(candy)")
            }
        }
    }

    // MARK: - Candy role maps

    @Test("level, drum and destination candy maps are complete")
    func roleCandyMaps() {
        let levels: [(difficulty: Difficulty, candy: ToyboxCandy)] = [
            (.easy, .mint), (.medium, .sky), (.hard, .sun), (.expert, .tomato)
        ]
        #expect(levels.count == Difficulty.allCases.count)
        for (difficulty, candy) in levels {
            #expect(difficulty.toyboxCandy == candy, "Difficulty.\(difficulty)")
        }

        let drums: [(drum: DrumType, candy: ToyboxCandy)] = [
            (.kick, .tomato), (.snare, .sky), (.tom1, .mint), (.tom2, .mint), (.tom3, .mint),
            (.crash, .pink), (.ride, .grape), (.hiHat, .sun), (.hiHatPedal, .sun), (.cowbell, .sun)
        ]
        #expect(drums.count == DrumType.allCases.count)
        for (drum, candy) in drums {
            #expect(drum.toyboxCandy == candy, "DrumType.\(drum)")
        }

        let destinations: [(destination: AppDestination, candy: ToyboxCandy)] = [
            (.songs, .tomato), (.metronome, .sky), (.scores, .sun), (.settings, .grape)
        ]
        #expect(destinations.count == AppDestination.allCases.count)
        for (destination, candy) in destinations {
            #expect(destination.toyboxCandy == candy, "AppDestination.\(destination)")
        }
    }

    // MARK: - Tinted-card outline contrast

    @Test("dark tinted-card outline reaches 3:1 against every pale tint")
    func darkTintedCardOutlineContrast() {
        for candy in ToyboxCandy.allCases {
            let tint = ToyboxThemeHex.dark.paleTint(candy)
            let ratio = contrastRatio(ToyboxThemeHex.dark.tintedCardOutline, tint)
            #expect(ratio >= 3.0, "dark tintedCardOutline on \(candy): \(ratio):1")
        }

        // Guard: the old Dark outline fails the 3:1 floor on at least one tint,
        // which is why the tintedCardOutline role exists.
        let oldOutlineFailures = ToyboxCandy.allCases.filter { candy in
            contrastRatio(ToyboxThemeHex.dark.outline, ToyboxThemeHex.dark.paleTint(candy)) < 3.0
        }
        #expect(!oldOutlineFailures.isEmpty, "old dark outline must fail 3:1 on at least one pale tint")
    }

    @Test("beat pad numbers reach 3:1 on every pad colour, lit or not")
    func beatPadNumberContrast() {
        #expect(ToyboxThemeHex.light.padTintOpacity == 0.30)
        #expect(ToyboxThemeHex.dark.padTintOpacity == 0.50)
        #expect(MetronomeBeatRow.candies == [.tomato, .sun, .mint, .sky])
        for (name, theme) in [("Light", ToyboxThemeHex.light), ("Dark", .dark)] {
            for candy in MetronomeBeatRow.candies {
                let unlit = contrastRatio(theme.ink, theme.paleTint(candy, .pad))
                let lit = contrastRatio(theme.textOnCandy, candy.hex)
                #expect(unlit >= 3.0, "\(name) \(candy) pad tint: \(unlit):1")
                #expect(lit >= 3.0, "\(name) \(candy) lit pad: \(lit):1")
            }
        }
    }

#if os(macOS)
    // MARK: - ToyboxCard tint rendering

    @MainActor
    @Test("dark tinted card rasters the pale fill and tinted-card outline")
    func darkTintedCardRaster() throws {
        let bitmap = try rasterizeView(
            tintedCardCanvas(cornerRadius: ToyboxMetrics.cardRadius, tint: .sun, isDashed: false),
            size: Self.tintedCardCanvasSize
        )
        // Card sits at (24, 24), 160×100: the 3pt outline covers its first 3px.
        assertPixel(visualPixel(bitmap, x: 104, y: 25), hex: 0xA99FCF, label: "tinted card outline")
        assertPixel(visualPixel(bitmap, x: 104, y: 74), hex: 0x5A4B41, label: "sun pale fill")
    }

    @MainActor
    @Test("dark dashed tinted card paints its top-edge dashes in the tinted-card outline")
    func darkDashedTintedCardRaster() throws {
        // Square corners keep the top-edge scan clear of the rounded corner's
        // antialiased pixels; the dash phase is still discovered by scanning.
        let bitmap = try rasterizeView(
            tintedCardCanvas(cornerRadius: 0, tint: .sun, isDashed: true),
            size: Self.tintedCardCanvasSize
        )
        let ground = rasterPixel(hex: 0x1D182B)
        let firstNonGround = (0..<bitmap.width)
            .map { visualPixel(bitmap, x: $0, y: 25) }
            .first { channelDelta($0, ground) > 12 }
        let dash = try #require(firstNonGround, "expected a painted dash on the top edge")
        assertPixel(dash, hex: 0xA99FCF, label: "dashed tinted card top edge")
        #expect(channelDelta(dash, rasterPixel(hex: 0x7D72A3)) > 12, "dash must not use unavailableOutline")
    }

    private func tintedCardCanvas(cornerRadius: CGFloat, tint: ToyboxCandy, isDashed: Bool) -> some View {
        ToyboxCard(cornerRadius: cornerRadius, tint: tint, isDashed: isDashed) {
            Color.clear.frame(width: 120, height: 60)
        }
        .padding(24)
        .frame(
            width: Self.tintedCardCanvasSize.width,
            height: Self.tintedCardCanvasSize.height,
            alignment: .topLeading
        )
        .toyboxSurface()
        .environment(\.colorScheme, .dark)
    }

    private static let tintedCardCanvasSize = CGSize(width: 220, height: 160)

    #if DEBUG
    // MARK: - Colour-roles gallery

    @MainActor
    @Test("colour-roles gallery renders light and dark on its own canvas and writes PNGs")
    func colorRolesGalleryRendersLightAndDark() throws {
        let size = Self.colorRolesGallerySize
        let directory = Self.artifactDirectory()
        let lightURL = directory.appendingPathComponent("toybox-roles-light.png")
        let darkURL = directory.appendingPathComponent("toybox-roles-dark.png")

        func render(_ colorScheme: ColorScheme, outputURL: URL) throws -> RasterBitmap {
            try rasterizeHostedView(
                ToyboxColorRolesGallerySection()
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .toyboxSurface(),
                size: size,
                colorScheme: colorScheme,
                outputURL: outputURL
            )
        }
        let light = try render(.light, outputURL: lightURL)
        let dark = try render(.dark, outputURL: darkURL)

        for (bitmap, scheme, label) in [(light, ColorScheme.light, "light"), (dark, .dark, "dark")] {
            let expectedGround = rasterPixel(hex: try sRGBHex(ToyboxTheme.resolve(scheme).ground))
            #expect(
                canvasBorderPixels(of: bitmap).allSatisfy { channelDelta($0, expectedGround) <= 12 },
                "\(label) colour-roles gallery content clipped at a canvas edge"
            )
        }

        let minimumInk = Int(size.width * size.height / 50)
        for (bitmap, label) in [(light, "light"), (dark, "dark")] {
            let background = bitmap.pixel(at: 0)
            let ink = inkCount(bitmap, background: background)
            #expect(ink > minimumInk, "\(label) colour-roles render has no ink")
        }
        #expect(differingPixelFraction(light, dark) > 0.05, "colour-roles light and dark renders must differ")

        for url in [lightURL, darkURL] {
            let data = try #require(try? Data(contentsOf: url), "missing PNG at \(url.path)")
            try #require(data.count > 8, "PNG at \(url.path) is empty")
            let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
            #expect(Array(data.prefix(8)) == signature, "\(url.lastPathComponent) is not a PNG")
        }
    }

    private static let colorRolesGallerySize = CGSize(width: 1280, height: 820)
    #endif
#endif
}

#if os(macOS)
/// Asserts a rasterised pixel matches `hex` within ±2 per channel.
private func assertPixel(_ pixel: RasterPixel, hex: UInt32, label: String) {
    let expected = rasterPixel(hex: hex)
    let redDelta = abs(Int(pixel.red) - Int(expected.red))
    let greenDelta = abs(Int(pixel.green) - Int(expected.green))
    let blueDelta = abs(Int(pixel.blue) - Int(expected.blue))
    #expect(
        redDelta <= 2 && greenDelta <= 2 && blueDelta <= 2,
        "\(label): got rgb(\(pixel.red), \(pixel.green), \(pixel.blue)), expected #\(String(hex, radix: 16))"
    )
}
#endif

/// One scheme's pale-tint expectation set for the mockup-fill test.
private struct PaleTintMode {
    let name: String
    let hex: ToyboxThemeHex
    let theme: ToyboxTheme
    let expected: [ToyboxCandy: UInt32]
}

/// WCAG relative luminance of an opaque sRGB hex colour.
private func relativeLuminance(hex: UInt32) -> Double {
    func linear(_ channel: UInt32) -> Double {
        let srgb = Double(channel) / 255
        return srgb <= 0.03928 ? srgb / 12.92 : pow((srgb + 0.055) / 1.055, 2.4)
    }
    let red = linear((hex >> 16) & 0xFF)
    let green = linear((hex >> 8) & 0xFF)
    let blue = linear(hex & 0xFF)
    return 0.2126 * red + 0.7152 * green + 0.0722 * blue
}

/// WCAG contrast ratio between two opaque sRGB hex colours.
private func contrastRatio(_ first: UInt32, _ second: UInt32) -> Double {
    let luminanceA = relativeLuminance(hex: first)
    let luminanceB = relativeLuminance(hex: second)
    return (max(luminanceA, luminanceB) + 0.05) / (min(luminanceA, luminanceB) + 0.05)
}
