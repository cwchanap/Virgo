// Virgo/design/Toybox/RubikFont.swift
import CoreText
import SwiftUI

/// The bundled Rubik variable font (`Virgo/Resources/Fonts/Rubik-Variable.ttf`).
///
/// SwiftUI's `Font.custom(_:).weight(_)` collapses `.heavy`/`.black` to the same
/// rendered instance for this font (verified by the Rubik weight raster probe:
/// 800 and 900 produce identical ink), so Toybox weights pin the variable
/// `'wght'` axis through CoreText and bridge via cross-platform `Font(ctFont)`.
enum RubikFont {
    /// Registered family name of the bundled variable font.
    static let familyName = "Rubik"

    /// FourCharCode for the weight variation axis ('wght'); range 300...900.
    private static let weightAxisTag: UInt32 = 0x7767_6874

    /// Rubik at `size` with the 'wght' axis explicitly pinned to `weight`,
    /// so 500/700/800/900 render as distinct instances.
    static func ctFont(weight: CGFloat, size: CGFloat) -> CTFont {
        let base = CTFontCreateWithName(familyName as CFString, size, nil)
        let descriptor = CTFontDescriptorCreateCopyWithVariation(
            CTFontCopyFontDescriptor(base),
            Int(weightAxisTag) as CFNumber,
            weight
        )
        return CTFontCreateWithFontDescriptor(descriptor, size, nil)
    }

    /// SwiftUI font for `ctFont(weight:size:)`; cross-platform (no NSFont/UIFont).
    static func font(weight: CGFloat, size: CGFloat) -> Font {
        Font(ctFont(weight: weight, size: size))
    }
}
