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

/// A Rubik role at its design-specified size. The view modifier created from
/// this value scales `size` with Dynamic Type before pinning Rubik's weight
/// axis, so the variable-font workaround does not opt text out of accessibility
/// sizing.
struct ToyboxFontSpec: Equatable, Sendable {
    let size: CGFloat
    let weight: ToyboxFontWeight
    let monospacedDigits: Bool

    init(size: CGFloat, weight: ToyboxFontWeight, monospacedDigits: Bool = false) {
        self.size = size
        self.weight = weight
        self.monospacedDigits = monospacedDigits
    }

    func monospacedDigit() -> ToyboxFontSpec {
        ToyboxFontSpec(size: size, weight: weight, monospacedDigits: true)
    }
}

/// Scales one Toybox font spec relative to the body Dynamic Type style.
private struct ToyboxFontModifier: ViewModifier {
    let spec: ToyboxFontSpec
    @ScaledMetric private var scaledSize: CGFloat

    init(spec: ToyboxFontSpec) {
        self.spec = spec
        _scaledSize = ScaledMetric(wrappedValue: spec.size, relativeTo: .body)
    }

    func body(content: Content) -> some View {
        var font = RubikFont.font(weight: spec.weight.rawValue, size: scaledSize)
        if spec.monospacedDigits {
            font = font.monospacedDigit()
        }
        return content.font(font)
    }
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

    static let display = ToyboxFontSpec(size: 44, weight: .black)
    static let cardTitle = ToyboxFontSpec(size: 21, weight: .extraBold)
    static let body = ToyboxFontSpec(size: 15, weight: .medium)
    static let bodyStrong = ToyboxFontSpec(size: 15, weight: .extraBold)
    static let caption = ToyboxFontSpec(size: 14, weight: .medium)
    /// Tabular numerals for scores/BPM counters.
    static let largeScore = ToyboxFontSpec(size: 40, weight: .black).monospacedDigit()
    /// Uppercase, tracked with `labelTracking`.
    static let label = ToyboxFontSpec(size: 12, weight: .extraBold)
    static let button = ToyboxFontSpec(size: 16, weight: .extraBold)
    /// Uppercase, tracked with `statLabelTracking`.
    static let statLabel = ToyboxFontSpec(size: 10, weight: .extraBold)

    /// Component-specific inline mockup sizes (e.g. 24/900 VIRGO sticker,
    /// 18/800 drum ring BPM, 17/900 judgment text).
    static func rubik(_ size: CGFloat, weight: ToyboxFontWeight) -> ToyboxFontSpec {
        ToyboxFontSpec(size: size, weight: weight)
    }
}

extension View {
    /// Applies a Toybox Rubik role. This overload keeps the existing
    /// `.font(ToyboxType...)` call sites while routing the size through
    /// `@ScaledMetric` instead of freezing it in a static `Font`.
    func font(_ spec: ToyboxFontSpec) -> some View {
        modifier(ToyboxFontModifier(spec: spec))
    }

    /// Applies the uppercase tracked treatment shared by the `label`/`statLabel`
    /// roles (e.g. `.toyboxUppercaseLabel(ToyboxType.label, tracking: ToyboxType.labelTracking)`).
    func toyboxUppercaseLabel(_ typeface: ToyboxFontSpec, tracking: CGFloat) -> some View {
        font(typeface)
            .tracking(tracking)
            .textCase(.uppercase)
    }
}
