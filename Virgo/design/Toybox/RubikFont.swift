// Virgo/design/Toybox/RubikFont.swift
import CoreText
import Foundation
import SwiftUI

/// The bundled Rubik variable font (`Virgo/Resources/Fonts/Rubik-Variable.ttf`).
///
/// SwiftUI's `Font.custom(_:).weight(_)` collapses `.heavy`/`.black` to the same
/// rendered instance for this font (verified by the Rubik weight raster probe:
/// 800 and 900 produce identical ink), so Toybox weights pin the variable
/// `'wght'` axis through CoreText and bridge via cross-platform `Font(ctFont)`.
enum RubikFont {
    /// FourCharCode for the weight variation axis ('wght'); range 300...900.
    private static let weightAxisTag: UInt32 = 0x7767_6874

    /// The bundled variable font, loaded once straight from its TTF. Creating
    /// the base font by family name would enter the system-wide font namespace,
    /// where a user-installed Rubik can shadow the bundled file and flatten the
    /// pinned weight axis.
    private static let bundledBaseFont: CTFont = {
        guard let url = bundledRubikURL(),
              let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
              let descriptor = descriptors.first else {
            preconditionFailure("Rubik-Variable.ttf is missing from the app bundle")
        }
        return CTFontCreateWithFontDescriptor(descriptor, 12, nil)
    }()

    /// Mirrors `AppFonts.registerAll()`'s lookup: the app bundle first, then
    /// loaded bundles for the XCTest host.
    private static func bundledRubikURL() -> URL? {
        if let url = Bundle.main.url(forResource: "Rubik-Variable", withExtension: "ttf") {
            return url
        }
        for bundle in Bundle.allBundles {
            if let url = bundle.url(forResource: "Rubik-Variable", withExtension: "ttf") {
                return url
            }
        }
        return nil
    }

    /// Rubik at `size` with the 'wght' axis explicitly pinned to `weight`,
    /// so 500/700/800/900 render as distinct instances.
    static func ctFont(weight: CGFloat, size: CGFloat) -> CTFont {
        let descriptor = CTFontDescriptorCreateCopyWithVariation(
            CTFontCopyFontDescriptor(bundledBaseFont),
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
