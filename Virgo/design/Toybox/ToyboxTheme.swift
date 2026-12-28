// Virgo/design/Toybox/ToyboxTheme.swift
import SwiftUI

/// How strong a candy's pale tint is: `card` for tinted cards, `pad` for the metronome's beat pads.
enum ToyboxTintStrength: Sendable {
    case card
    case pad
}

/// Raw sRGB hex values for every Toybox semantic role, per color-scheme surface.
/// Single source of truth for the palette: `ToyboxTheme` builds its `Color`s from
/// these, so unit tests can assert the exact hex for every role without float drift.
struct ToyboxThemeHex: Equatable, Sendable {
    let ground: UInt32
    let card: UInt32
    let ink: UInt32
    let mutedText: UInt32
    let outline: UInt32
    let unavailableOutline: UInt32
    let shadow: UInt32
    let selectedFill: UInt32
    let selectedText: UInt32
    let neutralChip: UInt32
    let textOnCandy: UInt32
    let progress: UInt32
    let alert: UInt32
    let paleTintOpacity: Double
    let padTintOpacity: Double
    let tintedCardOutline: UInt32
    let tick: UInt32

    static let light = ToyboxThemeHex(
        ground: 0xEFE9FF,
        card: 0xFFFFFF,
        ink: 0x17131F,
        mutedText: 0x4A4458,
        outline: 0x17131F,
        unavailableOutline: 0x7F7890,
        shadow: 0x17131F,
        selectedFill: 0x17131F,
        selectedText: 0xFFFFFF,
        neutralChip: 0xE4DBFB,
        textOnCandy: 0x17131F,
        progress: 0xB79CFF,
        alert: 0xFF94CE,
        paleTintOpacity: 0.16,
        padTintOpacity: 0.30,
        tintedCardOutline: 0x17131F,
        tick: 0xB9B2C9
    )

    static let dark = ToyboxThemeHex(
        ground: 0x1D182B,
        card: 0x2C2542,
        ink: 0xF7F3FF,
        mutedText: 0xCBC2E2,
        outline: 0x7D72A3,
        unavailableOutline: 0x7D72A3,
        shadow: 0x0B0911,
        selectedFill: 0xF7F3FF,
        selectedText: 0x17131F,
        neutralChip: 0x3B3258,
        textOnCandy: 0x17131F,
        progress: 0xB79CFF,
        alert: 0xFF94CE,
        paleTintOpacity: 0.22,
        padTintOpacity: 0.50,
        tintedCardOutline: 0xA99FCF,
        tick: 0x5B5178
    )

    /// Pale fill for `candy`: `card + (candy - card) * opacity`, rounded per channel.
    /// Light `card` is white, so one formula covers both modes.
    func paleTint(_ candy: ToyboxCandy, _ strength: ToyboxTintStrength = .card) -> UInt32 {
        let opacity = strength == .card ? paleTintOpacity : padTintOpacity
        func blend(_ base: UInt32, _ target: UInt32) -> UInt32 {
            let value = Double(base) + (Double(target) - Double(base)) * opacity
            return UInt32(value.rounded())
        }
        let target = candy.hex
        let red = blend((card >> 16) & 0xFF, (target >> 16) & 0xFF)
        let green = blend((card >> 8) & 0xFF, (target >> 8) & 0xFF)
        let blue = blend(card & 0xFF, target & 0xFF)
        return (red << 16) | (green << 8) | blue
    }
}

/// Semantic color roles for the Toybox design world (HPA-1013 foundations).
///
/// Toybox intentionally has NO custom `EnvironmentKey`: every component reads
/// `@Environment(\.colorScheme)` directly and calls `ToyboxTheme.resolve(...)`,
/// so there is exactly one resolution path and no injected-theme drift.
struct ToyboxTheme: Equatable, Sendable {
    private let hex: ToyboxThemeHex
    let ground: Color
    let card: Color
    let ink: Color
    let mutedText: Color
    let outline: Color
    let unavailableOutline: Color
    let shadow: Color
    let selectedFill: Color
    let selectedText: Color
    let neutralChip: Color
    let textOnCandy: Color
    let progress: Color
    let alert: Color
    let tintedCardOutline: Color
    let tick: Color

    init(hex: ToyboxThemeHex) {
        self.hex = hex
        ground = Color(hex: hex.ground)
        card = Color(hex: hex.card)
        ink = Color(hex: hex.ink)
        mutedText = Color(hex: hex.mutedText)
        outline = Color(hex: hex.outline)
        unavailableOutline = Color(hex: hex.unavailableOutline)
        shadow = Color(hex: hex.shadow)
        selectedFill = Color(hex: hex.selectedFill)
        selectedText = Color(hex: hex.selectedText)
        neutralChip = Color(hex: hex.neutralChip)
        textOnCandy = Color(hex: hex.textOnCandy)
        progress = Color(hex: hex.progress)
        alert = Color(hex: hex.alert)
        tintedCardOutline = Color(hex: hex.tintedCardOutline)
        tick = Color(hex: hex.tick)
    }

    static let light = ToyboxTheme(hex: .light)
    static let dark = ToyboxTheme(hex: .dark)

    /// Pale fill for `candy`. The `card` strength is paired with `tintedCardOutline`.
    func paleTint(_ candy: ToyboxCandy, _ strength: ToyboxTintStrength = .card) -> Color {
        Color(hex: hex.paleTint(candy, strength))
    }

    /// `.dark` resolves the dark surface; `.light` (and any future unknown case)
    /// resolves light — Toybox never falls through to the ambient legacy theme.
    static func resolve(_ scheme: ColorScheme) -> ToyboxTheme {
        switch scheme {
        case .dark: return .dark
        case .light: return .light
        @unknown default: return .light
        }
    }
}

private struct ToyboxSurfaceModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        // Strictly a background fill — no inherited foreground. Every text
        // sets its own semantic `.foregroundStyle(theme.ink / mutedText / ...)`.
        content.background(ToyboxTheme.resolve(colorScheme).ground)
    }
}

extension View {
    /// Roots a Toybox screen: fills with the resolved `ground` ONLY (a
    /// background, per the spec — never a default foreground). Components and
    /// text resolve the theme themselves from `@Environment(\.colorScheme)`.
    func toyboxSurface() -> some View {
        modifier(ToyboxSurfaceModifier())
    }
}
