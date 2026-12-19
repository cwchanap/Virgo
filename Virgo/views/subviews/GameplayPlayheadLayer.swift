//
//  GameplayPlayheadLayer.swift
//  Virgo
//
//  HPA-1018 Step 1 — notation colors as plain values. The gameplay sheet
//  resolves its palette once in `GameplayView.body` and passes these values
//  down, so no drawing loop reads the environment.
//

import SwiftUI
import DrumNotation

/// Resolved colors for the gameplay notation sheet, carried as plain values.
struct GameplayNotationColors: Equatable {
    /// Heads, stems, beams, bars, clef, meter, feel marks, warnings, playhead.
    let ink: Color
    /// Decorative staff-line furniture tier.
    let staffLines: Color
    /// Pale grape wash behind the current measure.
    let measureWash: Color

    static let light = GameplayNotationColors(
        ink: Color(hex: 0x17131F),
        staffLines: Color(hex: 0x8E879C),
        measureWash: Color(hex: 0xB79CFF).opacity(0.34)
    )

    static let dark = GameplayNotationColors(
        ink: Color(hex: 0xF7F3FF),
        staffLines: Color(hex: 0x8177A0),
        measureWash: Color(hex: 0xB79CFF).opacity(0.24)
    )

    static func resolve(_ scheme: ColorScheme) -> Self {
        switch scheme {
        case .dark: return .dark
        case .light: return .light
        @unknown default: return .light
        }
    }

    var drumNotationAppearance: DrumNotationAppearance {
        DrumNotationAppearance(foreground: ink, staffLines: staffLines)
    }
}
