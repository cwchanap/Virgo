// VirgoTests/ToyboxDockRasterProbe.swift
#if canImport(UIKit)
import CoreGraphics
import SwiftUI
import Testing
@testable import Virgo

struct DockSchemeProbe {
    let scheme: ColorScheme
    let label: String
    let hex: ToyboxThemeHex
}

/// One pixel of a rendered dock image (premultiplied-last RGBA).
struct DockRasterPixel {
    let red: UInt8
    let green: UInt8
    let blue: UInt8
    let alpha: UInt8

    init(red: UInt8, green: UInt8, blue: UInt8, alpha: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    init(hex: UInt32) {
        self.init(
            red: UInt8((hex >> 16) & 0xFF),
            green: UInt8((hex >> 8) & 0xFF),
            blue: UInt8(hex & 0xFF),
            alpha: 255
        )
    }
}

/// Top-down raster buffer for an `ImageRenderer` output (row 0 is the visual top).
struct DockRaster {
    let bytes: [UInt8]
    let width: Int
    let height: Int

    static let bytesPerPixel = 4

    func pixel(x: Int, y: Int) -> DockRasterPixel {
        let base = (y * width + x) * Self.bytesPerPixel
        return DockRasterPixel(
            red: bytes[base],
            green: bytes[base + 1],
            blue: bytes[base + 2],
            alpha: bytes[base + 3]
        )
    }
}

struct DockTileBounds {
    let minX: Int
    let maxX: Int
    let minY: Int
    let maxY: Int

    var height: Int { maxY - minY + 1 }

    func including(x: Int, y: Int) -> DockTileBounds {
        DockTileBounds(
            minX: min(minX, x),
            maxX: max(maxX, x),
            minY: min(minY, y),
            maxY: max(maxY, y)
        )
    }
}

struct DockTileProbe {
    let candy: ToyboxCandy
    let destination: AppDestination
    let selection: AppDestination
    let schemeLabel: String
    let hex: ToyboxThemeHex
}

enum DockRasterError: Error {
    case missingBuffer
    case missingContext
}

func dockRaster(from image: CGImage) throws -> DockRaster {
    let width = image.width
    let height = image.height
    let bytesPerRow = width * DockRaster.bytesPerPixel
    var bytes = [UInt8](repeating: 0, count: height * bytesPerRow)
    try bytes.withUnsafeMutableBytes { buffer in
        guard let baseAddress = buffer.baseAddress else {
            throw DockRasterError.missingBuffer
        }
        guard let context = CGContext(
            data: baseAddress,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw DockRasterError.missingContext
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    }
    return DockRaster(bytes: bytes, width: width, height: height)
}

func dockTileBounds(of candy: ToyboxCandy, in raster: DockRaster) -> DockTileBounds? {
    let expected = DockRasterPixel(hex: candy.hex)
    var bounds: DockTileBounds?
    for y in 0..<raster.height {
        for x in 0..<raster.width {
            let pixel = raster.pixel(x: x, y: y)
            guard pixel.alpha > 200,
                  abs(Int(pixel.red) - Int(expected.red)) <= 2,
                  abs(Int(pixel.green) - Int(expected.green)) <= 2,
                  abs(Int(pixel.blue) - Int(expected.blue)) <= 2 else { continue }
            bounds = bounds?.including(x: x, y: y)
                ?? DockTileBounds(minX: x, maxX: x, minY: y, maxY: y)
        }
    }
    return bounds
}

@MainActor
func assertDockTilePillMargin(_ probe: DockTileProbe, raster: DockRaster) throws {
    let context = "\(probe.schemeLabel) \(probe.selection.title) selected \(probe.destination.title)"
    let bounds = try #require(
        dockTileBounds(of: probe.candy, in: raster),
        "\(context): tile not found in raster"
    )
    let minHeight = Int(ToyboxMetrics.dockButtonHeight)
    #expect(
        bounds.height > minHeight,
        "\(context): scaled tile height \(bounds.height)px must exceed the \(minHeight)pt min frame"
    )
    let expectedHex = probe.destination == probe.selection
        ? probe.hex.selectedFill
        : probe.hex.card
    let expected = DockRasterPixel(hex: expectedHex)
    let hexLabel = String(expectedHex, radix: 16)
    let x = (bounds.minX + bounds.maxX) / 2
    for (margin, y) in [("above", bounds.minY - 4), ("below", bounds.maxY + 4)] {
        let pixel = raster.pixel(x: x, y: y)
        let pixelLabel = "R\(pixel.red) G\(pixel.green) B\(pixel.blue) A\(pixel.alpha)"
        let message = Comment(
            rawValue: "\(context): \(margin) margin pixel \(pixelLabel) at (\(x), \(y)) "
                + "is not #\(hexLabel)"
        )
        #expect(
            abs(Int(pixel.red) - Int(expected.red)) <= 6
                && abs(Int(pixel.green) - Int(expected.green)) <= 6
                && abs(Int(pixel.blue) - Int(expected.blue)) <= 6
                && pixel.alpha > 200,
            message
        )
    }
}
#endif
