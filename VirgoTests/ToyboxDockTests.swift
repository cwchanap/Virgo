// VirgoTests/ToyboxDockTests.swift
import SwiftUI
import Testing
@testable import Virgo

@Suite("Toybox dock")
struct ToyboxDockTests {
    // MARK: - Dock metrics (pure, all platforms)

    @Test("dock metrics match the reference board and the icon row fits 320pt")
    func dockMetrics() {
        #expect(ToyboxMetrics.dockCornerRadius == 36)
        #expect(ToyboxMetrics.dockButtonHeight == 52)
        #expect(ToyboxMetrics.dockButtonRadius == ToyboxMetrics.dockButtonHeight / 2)
        #expect(ToyboxMetrics.dockPadding == 8, "3pt outline + 5pt breathing = 8 from the edge")
        #expect(ToyboxMetrics.dockBottomOffset == 20)
        #expect(ToyboxMetrics.dockIconTileSize == 34)
        #expect(ToyboxMetrics.dockIconSize == 21)
        #expect(ToyboxMetrics.dockLabelLeadingPadding == 9)
        #expect(ToyboxMetrics.dockLabelTrailingPadding == 18)
        let iconRowTotal = 4 * ToyboxMetrics.dockIconButtonWidth
            + 3 * ToyboxMetrics.dockGap
            + 2 * ToyboxMetrics.dockPadding
        #expect(iconRowTotal == 284)
        #expect(iconRowTotal <= 320, "icon row must fit a 320pt split")
        #expect(ToyboxMetrics.dockIconTileSize <= ToyboxMetrics.dockIconButtonWidth)
        #expect(ToyboxMetrics.dockIconTileSize <= ToyboxMetrics.dockButtonHeight)
    }

#if os(macOS)
    // MARK: - Hosted dock rows (tile colours and macOS tooltips)

    private struct HostedRow {
        let width: CGFloat
        let name: String
        let isLabelled: Bool
    }

    private static let hostedRows = [
        HostedRow(width: 1280, name: "labelled", isLabelled: true),
        HostedRow(width: 320, name: "icon-only", isLabelled: false)
    ]

    @MainActor
    @Test("hosted dock: tiles paint their destination candy in light and dark, labelled and icon-only")
    func hostedDockTilesUseDestinationCandy() throws {
        for (scheme, schemeLabel) in [(ColorScheme.light, "light"), (ColorScheme.dark, "dark")] {
            for row in Self.hostedRows {
                let size = CGSize(width: row.width, height: 832)
                let shell = ToyboxAppShell(selection: .constant(.songs)) { _ in Color.clear.appSurface() }
                let snapshot = hostedAccessibilityFramesAndWindow(of: shell, viewport: size)
                let bitmap = try rasterizeHostedView(shell, size: size, colorScheme: scheme)
                for destination in AppDestination.allCases {
                    let context = "\(schemeLabel) \(row.name) \(destination.title)"
                    let button = try #require(
                        snapshot.frames.first { $0.identifier == destination.accessibilityIdentifier },
                        "\(context): button missing from frame walk"
                    )
                    let buttonWidth = button.frame.width
                    let isExpectedRow = row.isLabelled
                        ? buttonWidth > ToyboxMetrics.dockIconButtonWidth
                        : abs(buttonWidth - ToyboxMetrics.dockIconButtonWidth) <= 1
                    #expect(isExpectedRow, "\(context): \(row.name) row expected; button width \(buttonWidth)")
                    let centre = Self.tileCentre(
                        buttonFrame: button.frame,
                        windowFrame: snapshot.windowFrame,
                        isLabelled: row.isLabelled
                    )
                    // 14pt toward the leading edge from the tile centre is 3pt
                    // inside the 34pt tile's edge, vertically centred, clear of
                    // the 21pt glyph and the 11pt corner arc. Songs is selected
                    // by default, so its tile sits over the ink pill too.
                    let x = Int((centre.x - 14).rounded())
                    let y = Int(centre.y.rounded())
                    let pixel = bitmap.pixel(at: y * bitmap.width + x)
                    let expected = rasterPixel(hex: destination.toyboxCandy.hex)
                    let hex = String(destination.toyboxCandy.hex, radix: 16)
                    #expect(
                        abs(Int(pixel.red) - Int(expected.red)) <= 2
                            && abs(Int(pixel.green) - Int(expected.green)) <= 2
                            && abs(Int(pixel.blue) - Int(expected.blue)) <= 2
                            && pixel.alpha > 200,
                        "\(context): sample \(pixel) at (\(x), \(y)) is not #\(hex)"
                    )
                }
            }
        }
    }

    /// Tile centre in top-down raster points from a bottom-left AX button
    /// frame: the tile is the leading 34pt square of a labelled button (9pt
    /// leading padding) and centred in an icon-only button; both rows centre
    /// the tile vertically in the 52pt button.
    private static func tileCentre(
        buttonFrame: CGRect,
        windowFrame: CGRect,
        isLabelled: Bool
    ) -> CGPoint {
        let centreX = isLabelled
            ? buttonFrame.minX - windowFrame.minX
                + ToyboxMetrics.dockLabelLeadingPadding + ToyboxMetrics.dockIconTileSize / 2
            : buttonFrame.midX - windowFrame.minX
        return CGPoint(x: centreX, y: windowFrame.maxY - buttonFrame.midY)
    }

    /// Bounding box of pixels matching a candy tile fill within ±2 per
    /// channel; antialiased edges fall outside and are ignored.
    private struct TileBounds {
        let minX: Int
        let maxX: Int
        let minY: Int
        let maxY: Int
    }

    private static func tileBounds(
        of candy: ToyboxCandy,
        in bitmap: RasterBitmap
    ) -> TileBounds? {
        let expected = rasterPixel(hex: candy.hex)
        var bounds: TileBounds?
        for y in 0..<bitmap.height {
            for x in 0..<bitmap.width {
                let pixel = bitmap.pixel(at: y * bitmap.width + x)
                guard pixel.alpha > 200,
                      abs(Int(pixel.red) - Int(expected.red)) <= 2,
                      abs(Int(pixel.green) - Int(expected.green)) <= 2,
                      abs(Int(pixel.blue) - Int(expected.blue)) <= 2 else { continue }
                if let existing = bounds {
                    bounds = TileBounds(
                        minX: min(existing.minX, x), maxX: max(existing.maxX, x),
                        minY: min(existing.minY, y), maxY: max(existing.maxY, y)
                    )
                } else {
                    bounds = TileBounds(minX: x, maxX: x, minY: y, maxY: y)
                }
            }
        }
        return bounds
    }

    @MainActor
    @Test("hosted dock: selection pill margins are visible in both schemes")
    func hostedDockSelectedPillMarginsVisibleInBothSchemes() throws {
        let size = CGSize(width: 320, height: 200)
        let destinations: [(AppDestination, ToyboxCandy)] = [
            (.songs, .tomato), (.metronome, .sky)
        ]
        for (scheme, schemeLabel, hex) in [
            (ColorScheme.light, "light", ToyboxThemeHex.light),
            (ColorScheme.dark, "dark", ToyboxThemeHex.dark)
        ] {
            for selection in [AppDestination.songs, AppDestination.metronome] {
                // macOS @ScaledMetric ignores dynamicTypeSize overrides; the
                // UIKit test covers the accessibility3 enlargement.
                let dock = ToyboxDock(selection: selection, onSelect: { _ in })
                let bitmap = try rasterizeHostedView(dock, size: size, colorScheme: scheme)
                let dockContext = "\(schemeLabel) \(selection.title) selected"
                for (destination, candy) in destinations {
                    let context = "\(dockContext) \(destination.title) tile"
                    let bounds = try #require(
                        Self.tileBounds(of: candy, in: bitmap),
                        "\(context): tile not found in raster"
                    )
                    let isSelected = destination == selection
                    let expectedHex = isSelected ? hex.selectedFill : hex.card
                    let expected = rasterPixel(hex: expectedHex)
                    let hexLabel = String(expectedHex, radix: 16)
                    let x = (bounds.minX + bounds.maxX) / 2
                    for (margin, y) in [("above", bounds.minY - 4), ("below", bounds.maxY + 4)] {
                        let pixel = bitmap.pixel(at: y * bitmap.width + x)
                        let message: Comment =
                            "\(context): \(margin) margin pixel \(pixel) at (\(x), \(y)) is not #\(hexLabel)"
                        #expect(
                            abs(Int(pixel.red) - Int(expected.red)) <= 6
                                && abs(Int(pixel.green) - Int(expected.green)) <= 6
                                && abs(Int(pixel.blue) - Int(expected.blue)) <= 6
                                && pixel.alpha > 200,
                            message
                        )
                    }
                }
            }
        }
    }

    @MainActor
    @Test("hosted dock: every button exposes its title as accessibility help in both rows")
    func hostedDockButtonsExposeTitleAsHelp() throws {
        for (width, rowLabel) in [(CGFloat(1280), "labelled"), (CGFloat(320), "icon-only")] {
            let frames = hostedAccessibilityFramesAndWindow(
                of: ToyboxDock(selection: .songs, onSelect: { _ in }),
                viewport: CGSize(width: width, height: 100)
            ).frames
            for destination in AppDestination.allCases {
                let context = "\(rowLabel) \(destination.title)"
                let button = try #require(
                    frames.first { $0.identifier == destination.accessibilityIdentifier },
                    "\(context): missing from frame walk: \(frames.map(\.label))"
                )
                #expect(button.label == destination.title, "\(context): label \(button.label)")
                #expect(button.help == destination.title, "\(context): AXHelp \(button.help ?? "nil")")
            }
        }
    }
#endif

#if canImport(UIKit)
    @MainActor
    @Test("wide labelled dock keeps the selection pill margin visible at accessibility3")
    func wideLabelledDockSelectionPillMarginVisibleAtAccessibility3() throws {
        let viewportWidth: CGFloat = 1194
        let dock = ToyboxDock(selection: .songs, onSelect: { _ in })
            .frame(width: viewportWidth)
            .environment(\.colorScheme, .light)
            .environment(\.dynamicTypeSize, .accessibility3)
        let renderer = ImageRenderer(content: dock)
        renderer.scale = 1
        let image = try #require(renderer.cgImage, "wide dock raster probe must render")
        let raster = try dockRaster(from: image)
        #expect(raster.width == Int(viewportWidth), "wide probe width changed: \(raster.width)")
        let songsBounds = try #require(
            dockTileBounds(of: .tomato, in: raster),
            "songs tile missing from wide raster"
        )
        #expect(
            CGFloat(songsBounds.minX) < viewportWidth / 3,
            "wide probe must use the labelled row; centred icon row starts at x \(songsBounds.minX)"
        )
        try assertDockTilePillMargin(
            DockTileProbe(
                candy: .tomato,
                destination: .songs,
                selection: .songs,
                schemeLabel: "light wide",
                hex: .light
            ),
            raster: raster
        )
    }

    @MainActor
    @Test("dock tiles stay inside a 320pt proposal at accessibility5")
    func dockTilesStayInsideNarrowViewportAtAccessibility5() throws {
        let viewportWidth: CGFloat = 320
        let canvasWidth: CGFloat = 400
        let leadingMargin = (canvasWidth - viewportWidth) / 2

        func renderedRaster(for dynamicTypeSize: DynamicTypeSize) throws -> DockRaster {
            let dock = ToyboxDock(selection: .songs, onSelect: { _ in })
                .frame(width: viewportWidth)
                .frame(width: canvasWidth)
                .environment(\.dynamicTypeSize, dynamicTypeSize)
            let renderer = ImageRenderer(content: dock)
            renderer.scale = 1
            let image = try #require(renderer.cgImage, "dock narrow-width probe must render")
            return try dockRaster(from: image)
        }

        func songsTileWidth(in raster: DockRaster) throws -> Int {
            let bounds = try #require(dockTileBounds(of: .tomato, in: raster))
            return bounds.maxX - bounds.minX + 1
        }

        let accessibility3Width = try songsTileWidth(in: renderedRaster(for: .accessibility3))
        let accessibility4Width = try songsTileWidth(in: renderedRaster(for: .accessibility4))
        let raster = try renderedRaster(for: .accessibility5)
        let accessibility5Width = try songsTileWidth(in: raster)
        #expect(
            accessibility4Width > accessibility3Width && accessibility5Width > accessibility4Width,
            "accessibility widths must grow: \(accessibility3Width)/\(accessibility4Width)/\(accessibility5Width)px"
        )
        #expect(raster.width == Int(canvasWidth), "probe canvas width changed: \(raster.width)")
        for destination in AppDestination.allCases {
            let bounds = try #require(
                dockTileBounds(of: destination.toyboxCandy, in: raster),
                "\(destination.title) tile missing from narrow-width raster"
            )
            #expect(
                CGFloat(bounds.minX) - ToyboxMetrics.dockPadding >= leadingMargin,
                "\(destination.title) tile/card starts at x \(bounds.minX), outside the 320pt viewport"
            )
            #expect(
                CGFloat(bounds.maxX) + ToyboxMetrics.dockPadding < leadingMargin + viewportWidth,
                "\(destination.title) tile/card ends at x \(bounds.maxX), outside the 320pt viewport"
            )
        }
    }
#endif
}
