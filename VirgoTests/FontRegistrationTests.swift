// VirgoTests/FontRegistrationTests.swift
import Testing
import SwiftUI
import CoreText
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif
@testable import Virgo

/// The app-bundle `Rubik-Variable.ttf`, mirroring `AppFonts.registerAll()`'s
/// scan (Bundle.main first, then all loaded bundles for the XCTest host).
private func bundledRubikURL() -> URL? {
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

/// File path backing `font` (kCTFontURLAttribute), standardized so it can be
/// compared against the bundled TTF's own path.
private func fontBackingPath(of font: CTFont) -> String? {
    (CTFontCopyAttribute(font, kCTFontURLAttribute) as? URL)?.standardizedFileURL.path
}

@Suite("Font registration")
struct FontRegistrationTests {
    private func fontExists(_ name: String) -> Bool {
        #if canImport(UIKit)
        return UIFont(name: name, size: 12) != nil
        #elseif canImport(AppKit)
        return NSFont(name: name, size: 12) != nil
        #else
        return false
        #endif
    }

    @Test("registering bundled fonts makes the three families resolvable")
    func registersFamilies() {
        AppFonts.registerAll()
        #expect(fontExists(AppFontFamily.serif))
        #expect(fontExists(AppFontFamily.sans))
        #expect(fontExists(AppFontFamily.mono))
        #expect(fontExists("Rubik"))

        // Test idempotency: calling registerAll() again should not cause issues
        AppFonts.registerAll()
        #expect(fontExists(AppFontFamily.serif))
        #expect(fontExists(AppFontFamily.sans))
        #expect(fontExists(AppFontFamily.mono))
        #expect(fontExists("Rubik"))
    }

    /// `descriptor` must be a Rubik face whose single variation axis is 'wght'
    /// spanning all required weights.
    private func assertWghtAxis(of descriptor: CTFontDescriptor) throws {
        let family = CTFontDescriptorCopyAttribute(descriptor, kCTFontFamilyNameAttribute) as? String
        #expect(family == "Rubik")
        let axes = try #require(
            CTFontDescriptorCopyAttribute(descriptor, kCTFontVariationAxesAttribute) as? [[String: Any]],
            "every bundled Rubik face must expose its variation axes"
        )
        #expect(axes.count == 1, "Rubik must expose exactly one variation axis")

        let axis = try #require(axes.first)
        let identifier = (axis[kCTFontVariationAxisIdentifierKey as String] as? NSNumber)?.uint32Value
        #expect(identifier == 0x77676874, "single axis must be 'wght' (0x77676874)")

        let minValue = (axis[kCTFontVariationAxisMinimumValueKey as String] as? NSNumber)?.doubleValue
        let maxValue = (axis[kCTFontVariationAxisMaximumValueKey as String] as? NSNumber)?.doubleValue
        #expect(minValue ?? 0 <= 500, "wght axis must reach down to 500")
        #expect(maxValue ?? 0 >= 900, "wght axis must reach up to 900")
    }

    @Test("Rubik-Variable.ttf is bundled, parses to Rubik, and its wght axis spans 500...900")
    func rubikVariableAxisSpansRequiredWeights() throws {
        AppFonts.registerAll()

        let url = try #require(bundledRubikURL(), "Rubik-Variable.ttf must ship in the app bundle")
        #expect(url.lastPathComponent == "Rubik-Variable.ttf")

        // Inspect the bundled file's OWN descriptors: resolving "Rubik" by
        // name alone could be hijacked by a Rubik installed elsewhere on the
        // system. A variable TTF materializes one descriptor per named
        // instance (7 in this build); every face in the file must be Rubik
        // with the single 'wght' axis.
        let descriptors = try #require(
            CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
            "bundled Rubik-Variable.ttf must parse into font descriptors"
        )
        for descriptor in descriptors {
            try assertWghtAxis(of: descriptor)
        }

        let font = CTFontCreateWithFontDescriptor(try #require(descriptors.first), 64, nil)
        // PostScript name of the variable font's default instance; observed as
        // "Rubik-Light_Regular" (this Google Fonts build's default wght is 300).
        #expect((CTFontCopyPostScriptName(font) as String).hasPrefix("Rubik"))

        // Tie the registered name lookup back to the bundled file: it must
        // resolve to Rubik-Variable.ttf itself, not a same-named system font.
        let registered = CTFontCreateWithName("Rubik" as CFString, 64, nil)
        #expect(
            fontBackingPath(of: registered) == url.standardizedFileURL.path,
            "'Rubik' lookup must resolve to the bundled file, got \(fontBackingPath(of: registered) ?? "nil")"
        )
    }
}

#if os(macOS)
/// Weight-rendering spike for the bundled Rubik variable font: the same text
/// rasterized at 500/700/800/900 must yield distinct, strictly increasing dark
/// ink and never touch the bitmap border. Permanent regression coverage for
/// whichever rendering path Task 2's `ToyboxType` builds on. (SwiftUI's
/// `Font.custom(_:).weight(_)` failed this probe — `.black` collapsed to the
/// `.heavy` instance — hence the CoreText `wght`-pinned path under test here.)
@Suite("Rubik weight raster probe")
struct RubikWeightRasterProbeTests {
    private let sampleText = "VIRGO 128 BPM"

    private func darkInk(_ bitmap: RasterBitmap) -> Int {
        bitmap.count { $0.red < 128 && $0.green < 128 && $0.blue < 128 && $0.alpha > 128 }
    }

    /// Dark ink on the 1px outer border means the sample clipped the frame.
    private func borderDarkInk(_ bitmap: RasterBitmap) -> Int {
        func isDark(_ pixel: RasterPixel) -> Bool {
            pixel.red < 128 && pixel.green < 128 && pixel.blue < 128 && pixel.alpha > 128
        }
        var total = 0
        for x in 0..<bitmap.width {
            for y in [0, bitmap.height - 1] where isDark(bitmap.pixel(at: y * bitmap.width + x)) {
                total += 1
            }
        }
        for y in 0..<bitmap.height {
            for x in [0, bitmap.width - 1] where isDark(bitmap.pixel(at: y * bitmap.width + x)) {
                total += 1
            }
        }
        return total
    }

    /// The applied `wght` value on `font`'s explicit variation dictionary.
    private func appliedWeight(of font: CTFont) -> Double? {
        let variation = CTFontCopyVariation(font) as? [NSNumber: NSNumber]
        return variation?.first { $0.key.uint32Value == 0x7767_6874 }?.value.doubleValue
    }

    @MainActor
    @Test("CoreText-pinned Rubik weights render strictly increasing ink without clipping")
    func coreTextWeightsRenderDistinctInk() throws {
        AppFonts.registerAll()

        // Confirmed Rubik with a 'wght' axis covering all probe weights, so a
        // failure below can never be a silently substituted system font: the
        // name lookup must resolve to the bundled Rubik-Variable.ttf itself.
        let font = CTFontCreateWithName("Rubik" as CFString, 64, nil)
        #expect(CTFontCopyFamilyName(font) == "Rubik" as CFString)
        #expect(fontBackingPath(of: font) == bundledRubikURL()?.standardizedFileURL.path)

        let weights: [Double] = [500, 700, 800, 900]
        var inkCounts: [Int] = []
        for weight in weights {
            let rubik = RubikFont.ctFont(weight: CGFloat(weight), size: 64)
            #expect(CTFontCopyFamilyName(rubik) == "Rubik" as CFString)
            #expect(
                appliedWeight(of: rubik) == weight,
                "variation dictionary must pin 'wght' to \(weight), got \(String(describing: appliedWeight(of: rubik)))"
            )

            let view = Text(sampleText)
                .font(RubikFont.font(weight: CGFloat(weight), size: 64))
                .foregroundStyle(Color.black)
                .background(Color.white)
            let bitmap = try rasterizeView(view, size: CGSize(width: 640, height: 120))
            let ink = darkInk(bitmap)
            inkCounts.append(ink)
            #expect(ink > 0, "weight \(weight) must paint ink")
            #expect(borderDarkInk(bitmap) == 0, "weight \(weight) must not clip the frame")
        }

        #expect(inkCounts[0] < inkCounts[1], "500 (\(inkCounts[0])) < 700 (\(inkCounts[1]))")
        #expect(inkCounts[1] < inkCounts[2], "700 (\(inkCounts[1])) < 800 (\(inkCounts[2]))")
        #expect(inkCounts[2] < inkCounts[3], "800 (\(inkCounts[2])) < 900 (\(inkCounts[3]))")
    }
}
#endif
