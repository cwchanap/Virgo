//
//  GameplayNotationColorsTests.swift
//  VirgoTests
//
//  HPA-1018 Step 1 — the gameplay sheet palette is resolved plain values and
//  participates in the static notation input's equality.
//

import Testing
import SwiftUI
import CoreGraphics
@testable import Virgo

@Suite("Gameplay notation colors")
struct GameplayNotationColorsTests {
    @Test("light palette hex values match the spec")
    func lightPaletteHexes() throws {
        let colors = GameplayNotationColors.light
        try assertColor(colors.ink, hex: 0x17131F, opacity: 1, role: "ink")
        try assertColor(colors.staffLines, hex: 0x8E879C, opacity: 1, role: "staffLines")
        try assertColor(colors.measureWash, hex: 0xB79CFF, opacity: 0.34, role: "measureWash")
    }

    @Test("dark palette hex values match the spec")
    func darkPaletteHexes() throws {
        let colors = GameplayNotationColors.dark
        try assertColor(colors.ink, hex: 0xF7F3FF, opacity: 1, role: "ink")
        try assertColor(colors.staffLines, hex: 0x8177A0, opacity: 1, role: "staffLines")
        try assertColor(colors.measureWash, hex: 0xB79CFF, opacity: 0.24, role: "measureWash")
    }

    @Test("resolve maps light and dark to their palettes")
    func resolvePalettes() {
        #expect(GameplayNotationColors.resolve(.light) == .light)
        #expect(GameplayNotationColors.resolve(.dark) == .dark)
        #expect(GameplayNotationColors.light != GameplayNotationColors.dark)
    }

    @Test("drum notation appearance uses the palette's ink and staff lines")
    func drumNotationAppearanceUsesPalette() {
        for colors in [GameplayNotationColors.light, GameplayNotationColors.dark] {
            let appearance = colors.drumNotationAppearance
            #expect(appearance.foreground == colors.ink)
            #expect(appearance.staffLines == colors.staffLines)
        }
    }

    @Test("static notation input equality compares generation and colors")
    func staticNotationInputEqualityComparesGenerationAndColors() {
        let dark = makeInput(generation: 7, colors: .dark)
        #expect(dark == makeInput(generation: 7, colors: .dark))
        #expect(dark != makeInput(generation: 7, colors: .light))
        #expect(dark != makeInput(generation: 8, colors: .dark))
    }

    private func makeInput(
        generation: UInt64,
        colors: GameplayNotationColors
    ) -> GameplayStaticNotationInput {
        GameplayStaticNotationInput(
            engraving: nil,
            presentation: nil,
            engravedRowAnchorTops: [],
            legacyMeasurePositions: [],
            legacyContentHeight: 0,
            timeSignature: .fourFour,
            hasRenderableContent: false,
            generation: generation,
            colors: colors
        )
    }

    private func assertColor(
        _ color: Color,
        hex expectedHex: UInt32,
        opacity expectedOpacity: CGFloat,
        role: String
    ) throws {
        let cgColor = try #require(color.cgColor, "\(role): color must expose a CGColor")
        let sRGB = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let cg = cgColor.converted(to: sRGB, intent: .defaultIntent, options: nil) ?? cgColor
        let comps = try #require(cg.components, "\(role): color must expose RGB components")
        try #require(comps.count >= 3, "\(role): color must expose RGB components")
        func byte(_ value: CGFloat) -> UInt32 {
            UInt32((min(max(value, 0), 1) * 255).rounded())
        }
        let hex = (byte(comps[0]) << 16) | (byte(comps[1]) << 8) | byte(comps[2])
        #expect(
            hex == expectedHex,
            "role \(role): #\(String(hex, radix: 16)) but expected #\(String(expectedHex, radix: 16))"
        )
        let alpha = comps.count >= 4 ? comps[3] : 1
        #expect(
            abs(alpha - expectedOpacity) < 0.001,
            "role \(role): opacity \(alpha) but expected \(expectedOpacity)"
        )
    }
}
