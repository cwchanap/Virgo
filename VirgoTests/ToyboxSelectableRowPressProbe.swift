// VirgoTests/ToyboxSelectableRowPressProbe.swift
import SwiftUI
import Testing
@testable import Virgo

#if os(macOS)
/// Fixed press-state canvas for `ToyboxSelectableRow`: the row plus mint
/// (width-reflow) and sky (height-reflow) sibling markers in a real
/// top-anchored flow, so pressing the row changes row pixels while both
/// markers keep their exact rect and pixels — proving zero parent reflow.
enum ToyboxSelectableRowPressProbe {
    static let canvasSize = CGSize(width: 380, height: 150)
    private static let markerSide: CGFloat = 16

    @MainActor
    static func canvas(selected: Bool, pressed: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 16) {
                ToyboxSelectableRow(
                    title: "Thunder Beat",
                    subtitle: "Rock Masters",
                    isSelected: selected,
                    previewPressed: pressed,
                    onActivate: {},
                    leading: { Color.clear.frame(width: 48, height: 48) },
                    trailing: { Text("128,450") }
                )
                .frame(width: 300)
                RoundedRectangle(cornerRadius: 4)
                    .fill(ToyboxCandy.mint.color)
                    .frame(width: markerSide, height: markerSide)
            }
            RoundedRectangle(cornerRadius: 4)
                .fill(Color(hex: 0x6BB2FF))
                .frame(width: markerSide, height: markerSide)
        }
        .frame(width: canvasSize.width, height: canvasSize.height, alignment: .topLeading)
        .toyboxSurface()
    }

    @MainActor
    static func render(selected: Bool, pressed: Bool) throws -> RasterBitmap {
        try rasterizeHostedView(canvas(selected: selected, pressed: pressed), size: canvasSize, colorScheme: .light)
    }

    /// Bounding rect of the marker pixels matching `isMarker`.
    static func markerBounds(
        of bitmap: RasterBitmap,
        matching isMarker: @escaping (RasterPixel) -> Bool
    ) -> CGRect? {
        var minX = bitmap.width, minY = bitmap.height
        var maxX = -1, maxY = -1
        for y in 0..<bitmap.height {
            for x in 0..<bitmap.width where isMarker(bitmap.pixel(at: y * bitmap.width + x)) {
                minX = min(minX, x)
                maxX = max(maxX, x)
                minY = min(minY, y)
                maxY = max(maxY, y)
            }
        }
        guard maxX >= 0 else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }

    /// Fraction of pixels differing (channel delta > 24) across `columns`.
    static func differingFraction(_ a: RasterBitmap, _ b: RasterBitmap, columns: Range<Int>) -> Double {
        guard a.width == b.width, a.height == b.height, !columns.isEmpty else { return 1 }
        var differing = 0
        for y in 0..<a.height {
            for x in columns where channelDelta(a.pixel(at: y * a.width + x), b.pixel(at: y * b.width + x)) > 24 {
                differing += 1
            }
        }
        return Double(differing) / Double(a.height * columns.count)
    }

    /// Whole-pixel identity of `region` (2-channel-unit tolerance for
    /// antialiasing jitter between two mounts of identical layout).
    static func regionIdentical(_ a: RasterBitmap, _ b: RasterBitmap, region: CGRect) -> Bool {
        guard a.width == b.width, a.height == b.height else { return false }
        let xRange = max(0, Int(region.minX))..<min(a.width, Int(region.maxX) + 1)
        let yRange = max(0, Int(region.minY))..<min(a.height, Int(region.maxY) + 1)
        for y in yRange {
            for x in xRange
            where channelDelta(a.pixel(at: y * a.width + x), b.pixel(at: y * b.width + x)) > 2 {
                return false
            }
        }
        return true
    }

    static func isMarkerMint(_ pixel: RasterPixel) -> Bool {
        abs(Int(pixel.red) - 0x35) <= 40
            && abs(Int(pixel.green) - 0xD6) <= 40
            && abs(Int(pixel.blue) - 0xAE) <= 40
    }

    /// Sky marker (#6BB2FF). The blue floor (>= 215) keeps this predicate
    /// disjoint from the mint one, so no pixel can match both swatches.
    static func isMarkerSky(_ pixel: RasterPixel) -> Bool {
        abs(Int(pixel.red) - 0x6B) <= 40
            && abs(Int(pixel.green) - 0xB2) <= 40
            && abs(Int(pixel.blue) - 0xFF) <= 40
    }

    private static func channelDelta(_ a: RasterPixel, _ b: RasterPixel) -> Int {
        abs(Int(a.red) - Int(b.red))
            + abs(Int(a.green) - Int(b.green))
            + abs(Int(a.blue) - Int(b.blue))
    }
}
#endif
