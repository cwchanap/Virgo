// Virgo/design/Toybox/ToyboxType.swift
import SwiftUI

/// Rubik variable weights exposed by the Toybox type scale. Pinned through
/// CoreText via `RubikFont` — never `.custom(...).weight(...)` (collapses 800/900).
enum ToyboxFontWeight: CGFloat, Sendable {
    case medium = 500
    case bold = 700
    case extraBold = 800
    case black = 900
}

/// Toybox semantic font roles from the foundations mockup. Letter tracking for
/// the oversized/tight roles is applied by the caller via `View.tracking(_:)`
/// using the constants below (SwiftUI tracking is view-level, not font-level).
enum ToyboxType {
    /// `display` (44/900): -0.02em at 44pt.
    static let displayTracking: CGFloat = -0.88
    /// `label` (12/800 caps): +0.07em at 12pt.
    static let labelTracking: CGFloat = 0.84
    /// `statLabel` (10/800 caps): +0.07em at 10pt.
    static let statLabelTracking: CGFloat = 0.70

    static let display: Font = RubikFont.font(weight: ToyboxFontWeight.black.rawValue, size: 44)
    static let cardTitle: Font = RubikFont.font(weight: ToyboxFontWeight.extraBold.rawValue, size: 21)
    static let body: Font = RubikFont.font(weight: ToyboxFontWeight.medium.rawValue, size: 15)
    static let bodyStrong: Font = RubikFont.font(weight: ToyboxFontWeight.extraBold.rawValue, size: 15)
    static let caption: Font = RubikFont.font(weight: ToyboxFontWeight.medium.rawValue, size: 14)
    /// Tabular numerals for scores/BPM counters.
    static let largeScore: Font = RubikFont.font(weight: ToyboxFontWeight.black.rawValue, size: 40)
        .monospacedDigit()
    /// Uppercase, tracked with `labelTracking`.
    static let label: Font = RubikFont.font(weight: ToyboxFontWeight.extraBold.rawValue, size: 12)
    static let button: Font = RubikFont.font(weight: ToyboxFontWeight.extraBold.rawValue, size: 16)
    /// Uppercase, tracked with `statLabelTracking`.
    static let statLabel: Font = RubikFont.font(weight: ToyboxFontWeight.extraBold.rawValue, size: 10)

    /// Component-specific inline mockup sizes (e.g. 24/900 VIRGO sticker,
    /// 18/800 drum ring BPM, 17/900 judgment text).
    static func rubik(_ size: CGFloat, weight: ToyboxFontWeight) -> Font {
        RubikFont.font(weight: weight.rawValue, size: size)
    }
}

extension View {
    /// Applies the uppercase tracked treatment shared by the `label`/`statLabel`
    /// roles (e.g. `.toyboxUppercaseLabel(ToyboxType.label, tracking: ToyboxType.labelTracking)`).
    func toyboxUppercaseLabel(_ typeface: Font, tracking: CGFloat) -> some View {
        font(typeface)
            .tracking(tracking)
            .textCase(.uppercase)
    }
}
