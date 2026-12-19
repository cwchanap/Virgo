//
//  GameplayStateGalleryPixelProbe.swift
//  VirgoTests
//
//  HPA-1018 Step 7 — Light-raster card outline probe for the state gallery's
//  layout-jump gate.
//

import CoreGraphics

#if os(macOS)

private let galleryLightOutline = RasterPixel(red: 0x17, green: 0x13, blue: 0x1F, alpha: 0xFF)
private let galleryLightCard = RasterPixel(red: 0xFF, green: 0xFF, blue: 0xFF, alpha: 0xFF)

private func galleryColorDelta(_ pixel: RasterPixel, _ reference: RasterPixel) -> Int {
    abs(Int(pixel.red) - Int(reference.red))
        + abs(Int(pixel.green) - Int(reference.green))
        + abs(Int(pixel.blue) - Int(reference.blue))
}

private func isGalleryOutline(_ pixel: RasterPixel) -> Bool {
    galleryColorDelta(pixel, galleryLightOutline) <= 40
}

private func isGalleryCardFill(_ pixel: RasterPixel) -> Bool {
    galleryColorDelta(pixel, galleryLightCard) <= 12
}

/// Row groups where the pixel at x = 640 is outline-colored and most of the
/// row is too. The full-width test keeps header and notation ink out; the
/// groups are (top to bottom) card top outline, card bottom outline+shadow,
/// transport top outline and transport bottom outline+shadow.
private func fullWidthOutlineGroups(in bitmap: RasterBitmap, sampleX: Int) -> [[Int]] {
    var groups: [[Int]] = []
    for y in 0..<bitmap.height {
        let rowStart = y * bitmap.width
        guard isGalleryOutline(bitmap.pixel(at: rowStart + sampleX)) else { continue }
        let rowMatches = (0..<bitmap.width).reduce(0) { total, x in
            total + (isGalleryOutline(bitmap.pixel(at: rowStart + x)) ? 1 : 0)
        }
        guard rowMatches > bitmap.width / 2 else { continue }
        if let last = groups.last?.last, y == last + 1 {
            groups[groups.count - 1].append(y)
        } else {
            groups.append([y])
        }
    }
    return groups
}

/// Top and bottom outline edge rows of the sheet card in a Light raster,
/// sampled at x = 640. In Light the card fill (`#FFFFFF`), outline and hard
/// shadow (`#17131F` both) make the bottom outline and shadow one contiguous
/// ink block, so the bottom edge is located from the card fill's last row
/// plus the stroke thickness measured in the card's top outline group (the
/// contiguous outline rows before the fill begins) — never from a layout
/// constant or the end of the merged outline+shadow block. A shadow offset or
/// extent change cannot move these rows; a card-bottom move or stroke
/// thickness change does.
func cardOutlineEdges(in bitmap: RasterBitmap, viewport: CGSize) -> (top: Int, bottom: Int)? {
    guard bitmap.width == Int(viewport.width),
          bitmap.height == Int(viewport.height) else { return nil }
    let sampleX = Int(viewport.width / 2)
    let groups = fullWidthOutlineGroups(in: bitmap, sampleX: sampleX)
    func row(_ y: Int) -> RasterPixel { bitmap.pixel(at: y * bitmap.width + sampleX) }
    func hasCardFill(after group: [Int]) -> Bool {
        guard let last = group.last else { return false }
        let upperBound = min(bitmap.height - 1, last + 4)
        guard last < upperBound else { return false }
        return ((last + 1)...upperBound).contains { isGalleryCardFill(row($0)) }
    }

    // The card top is the first full-width stroke followed by card fill; the
    // count of outline rows in that group measures the inset stroke thickness.
    guard let topGroupIndex = groups.firstIndex(where: { hasCardFill(after: $0) }),
          groups.indices.contains(topGroupIndex + 1) else { return nil }
    let topGroup = groups[topGroupIndex]
    guard let topEdge = topGroup.first else { return nil }
    let strokeRows = topGroup.count

    // The next full-width stroke below the card fill is the bottom outline;
    // its contiguous group continues into the hard shadow below the stroke.
    let bottomBlock = groups[topGroupIndex + 1]
    guard let blockStart = bottomBlock.first,
          let fillBottom = (1...8).map({ blockStart - $0 }).first(where: { y in
              y >= 0 && isGalleryCardFill(row(y))
          }) else { return nil }
    let bottomEdge = fillBottom + strokeRows
    guard bottomEdge >= blockStart, bottomEdge <= bottomBlock[bottomBlock.count - 1],
          isGalleryOutline(row(topEdge)), isGalleryOutline(row(bottomEdge)) else { return nil }
    return (top: topEdge, bottom: bottomEdge)
}

#endif
