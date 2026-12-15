// VirgoTests/ToyboxTypeAccessibilityTests.swift
import SwiftUI
import Testing
@testable import Virgo

@Suite("Toybox type accessibility")
struct ToyboxTypeAccessibilityTests {
    @Test("semantic role sizes and digit behavior survive the scalable-font representation")
    func typeRoleSpecs() {
        #expect(ToyboxType.display == ToyboxFontSpec(size: 44, weight: .black))
        #expect(ToyboxType.cardTitle == ToyboxFontSpec(size: 21, weight: .extraBold))
        #expect(ToyboxType.body == ToyboxFontSpec(size: 15, weight: .medium))
        #expect(ToyboxType.bodyStrong == ToyboxFontSpec(size: 15, weight: .extraBold))
        #expect(ToyboxType.caption == ToyboxFontSpec(size: 14, weight: .medium))
        #expect(ToyboxType.largeScore.monospacedDigits)
        #expect(ToyboxType.label == ToyboxFontSpec(size: 12, weight: .extraBold))
        #expect(ToyboxType.button == ToyboxFontSpec(size: 16, weight: .extraBold))
        #expect(ToyboxType.statLabel == ToyboxFontSpec(size: 10, weight: .extraBold))
    }

#if canImport(UIKit)
    @MainActor
    @Test("Toybox fonts scale once with Dynamic Type on iOS")
    func toyboxFontScalesOnceWithDynamicType() throws {
        func renderedWidth(for dynamicTypeSize: DynamicTypeSize) throws -> Int {
            let renderer = ImageRenderer(
                content: Text("VIRGO 128")
                    .font(ToyboxType.body)
                    .environment(\.dynamicTypeSize, dynamicTypeSize)
            )
            renderer.scale = 1
            return try #require(renderer.cgImage, "Dynamic Type probe must render").width
        }

        let standard = try renderedWidth(for: .large)
        let accessibility = try renderedWidth(for: .accessibility1)
        let ratio = Double(accessibility) / Double(standard)
        #expect(standard > 40, "probe image is too narrow to be the rendered text (\(standard)px)")
        // Body scaling is 17→27pt at these two stops (~1.59×). A ratio near 1
        // means the CTFont bridge stayed fixed; near 2.5 would mean the size was
        // scaled once by ScaledMetric and again by SwiftUI.
        #expect(ratio > 1.3, "Toybox font did not scale up with Dynamic Type (ratio \(ratio))")
        #expect(ratio < 2.0, "Toybox font appears to double-scale with Dynamic Type (ratio \(ratio))")
    }

    /// Text-bearing surfaces keep their mockup height at the default size
    /// but must grow (minHeight, not fixed height) when Dynamic Type scales
    /// their text, instead of painting the scaled text outside the surface.
    @MainActor
    @Test("stat tile and chip grow with Dynamic Type instead of clipping text")
    func textSurfacesGrowWithDynamicType() throws {
        func renderedHeight<V: View>(of view: V, dynamicTypeSize: DynamicTypeSize) throws -> Int {
            let renderer = ImageRenderer(
                content: view.environment(\.dynamicTypeSize, dynamicTypeSize)
            )
            renderer.scale = 1
            return try #require(renderer.cgImage, "surface probe must render").height
        }

        let tileStandard = try renderedHeight(
            of: ToyboxStatTile(label: "Best score", value: "128450"),
            dynamicTypeSize: .large
        )
        let tileScaled = try renderedHeight(
            of: ToyboxStatTile(label: "Best score", value: "128450"),
            dynamicTypeSize: .accessibility3
        )
        #expect(
            (58...62).contains(tileStandard),
            "default-size tile must keep its 60pt mockup height (got \(tileStandard))"
        )
        #expect(
            tileScaled > tileStandard + 10,
            "tile must grow with Dynamic Type (standard \(tileStandard), scaled \(tileScaled))"
        )

        let chipStandard = try renderedHeight(of: ToyboxChip("140 BPM"), dynamicTypeSize: .large)
        let chipScaled = try renderedHeight(of: ToyboxChip("140 BPM"), dynamicTypeSize: .accessibility3)
        #expect(
            (30...34).contains(chipStandard),
            "default-size chip must keep its 32pt mockup height (got \(chipStandard))"
        )
        #expect(
            chipScaled > chipStandard + 8,
            "chip must grow with Dynamic Type (standard \(chipStandard), scaled \(chipScaled))"
        )
    }

    /// HPA-1014 hero wordmark: at accessibility sizes the 156pt text must
    /// grow the slab past its 200pt minimum height (the sticker uses
    /// minHeight, and `.toyboxSlab` sizes to content) instead of being
    /// clipped into a fixed-height frame and overlapping the tagline — the
    /// pre-fix Start screen wrapped it in `.scaleEffect` + fixed
    /// `frame(height:)`, which kept layout at 200pt while text overflowed.
    @MainActor
    @Test("hero VIRGO sticker grows with Dynamic Type instead of clipping into its 200pt minimum")
    func heroStickerGrowsWithDynamicType() throws {
        func renderedSize(dynamicTypeSize: DynamicTypeSize) throws -> (width: Int, height: Int) {
            let renderer = ImageRenderer(
                content: ToyboxSticker.virgoHero()
                    .environment(\.dynamicTypeSize, dynamicTypeSize)
            )
            renderer.scale = 1
            let image = try #require(renderer.cgImage, "hero probe must render")
            return (image.width, image.height)
        }

        let standard = try renderedSize(dynamicTypeSize: .large)
        let scaled = try renderedSize(dynamicTypeSize: .accessibility3)
        // Rotated (−3°) 200pt-tall slab renders a ~234pt bounding box.
        #expect(
            standard.height > 180,
            "default-size hero probe must render the 200pt wordmark (got \(standard.height)px)"
        )
        #expect(
            scaled.height > standard.height + 20,
            "hero must grow with Dynamic Type (standard \(standard.height)px, scaled \(scaled.height)px)"
        )
        #expect(
            scaled.width > standard.width,
            "hero must widen with Dynamic Type (standard \(standard.width)px, scaled \(scaled.width)px)"
        )
    }
#endif
}
