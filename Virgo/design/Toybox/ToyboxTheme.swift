// Virgo/design/Toybox/ToyboxTheme.swift
import SwiftUI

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
        alert: 0xFF94CE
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
        alert: 0xFF94CE
    )
}

/// Semantic color roles for the Toybox design world (HPA-1013 foundations).
///
/// Toybox intentionally has NO custom `EnvironmentKey`: every component reads
/// `@Environment(\.colorScheme)` directly and calls `ToyboxTheme.resolve(...)`,
/// so there is exactly one resolution path and no injected-theme drift.
struct ToyboxTheme: Equatable, Sendable {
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

    init(hex: ToyboxThemeHex) {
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
    }

    static let light = ToyboxTheme(hex: .light)
    static let dark = ToyboxTheme(hex: .dark)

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
