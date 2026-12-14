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
#endif
}
