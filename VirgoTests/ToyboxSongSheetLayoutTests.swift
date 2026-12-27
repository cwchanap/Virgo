//
//  ToyboxSongSheetLayoutTests.swift
//  VirgoTests
//
//  Hosted layout of the Toybox song sheet (VIRGO-39): at full width every
//  row and Close stay inside the card; at 390pt nothing is clipped and the
//  longest reason wraps instead of truncating; a long title stops at two
//  lines without pushing Close out, a long genre wraps the chips onto a
//  second line, and six charts in a short window scroll with Delete still
//  reachable. Light/Dark PNG artifacts.
//

import SwiftUI
import Testing
@testable import Virgo

#if os(macOS)
import AppKit

@Suite("Toybox song sheet layout", .serialized)
@MainActor
struct ToyboxSongSheetLayoutTests {
    private let fullViewport = CGSize(width: 760, height: 900)
    private let compactViewport = CGSize(width: 390, height: 1000)
    private let shortViewport = CGSize(width: 760, height: 420)

    /// Every labelled element and the Close button must sit inside the card
    /// region of `bitmap` (plus a 4pt tolerance for the outline).
    private func assertAllInsideCard(
        frames: [HostedAccessibilityElementFrameInfo],
        close: HostedAccessibilityElementFrameInfo,
        bitmap: RasterBitmap,
        windowFrame: CGRect,
        scheme: ColorScheme
    ) throws {
        let name = scheme == .dark ? "dark" : "light"
        let cardColor = scheme == .dark ? SongSheetHostedSupport.darkCard : SongSheetHostedSupport.lightCard
        let card = try #require(
            SongSheetHostedSupport.cardBounds(of: bitmap, cardColor: cardColor),
            "no card found in the \(name) render"
        )
        let allowed = card.insetBy(dx: -4, dy: -4)
        for element in frames where !element.label.isEmpty {
            let rect = SongSheetHostedSupport.viewportRect(element.frame, windowFrame: windowFrame)
            #expect(allowed.contains(rect), "\(name) “\(element.label)” outside card: \(rect) vs \(card)")
        }
        #expect(allowed.contains(SongSheetHostedSupport.viewportRect(close.frame, windowFrame: windowFrame)))
    }

    // MARK: - Regular width

    @Test("full-width sheet keeps every row and Close inside the card, Light and Dark artifacts")
    func fullWidthArtifactsAndContainment() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try SongSheetFixtures.makeStandardFixture()
            let loaders = await SongSheetFixtures.preloadedLoaders(for: fixture.charts)
            let canvas = SongSheetFixtures.sheetCanvas(
                prepared: fixture.prepared, log: SongSheetFixtures.HitLog(),
                rowLoaderOverride: SongSheetFixtures.overrideLoaders(loaders)
            )
            let bitmaps = try SongSheetHostedSupport.renderBothColorSchemes(
                canvas.frame(
                    minWidth: fullViewport.width,
                    minHeight: fullViewport.height,
                    alignment: .top
                )
                .toyboxSurface(),
                size: fullViewport, filePrefix: "song-sheet-full",
                directory: SongSheetHostedSupport.artifactDirectory()
            )

            let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: fullViewport)
            defer { window.orderOut(nil) }
            let frames = SongSheetHostedSupport.waitForSheetReady(window: window, hostingView: hostingView)
            let windowFrame = SongSheetHostedSupport.windowFrame(of: window, viewport: fullViewport)
            let close = try #require(frames.first { $0.identifier == "songSheetCloseButton" })

            for scheme in [ColorScheme.light, .dark] {
                try assertAllInsideCard(
                    frames: frames, close: close, bitmap: try #require(bitmaps[scheme]),
                    windowFrame: windowFrame, scheme: scheme
                )
            }

            // The card hugs its content when everything fits: its height
            // equals the content span (Close top → Delete bottom) plus the
            // 26pt chrome padding on each side, with no surplus — it no
            // longer accepts the whole proposed viewport height.
            let sheetContainer = try #require(
                frames.first { $0.label == "Thunder Beat: choose difficulty" },
                "no sheet container element"
            )
            let delete = try #require(frames.first { $0.label == "Delete song…" }, "no Delete button")
            let contentSpan = SongSheetHostedSupport.viewportRect(delete.frame, windowFrame: windowFrame).maxY
                - SongSheetHostedSupport.viewportRect(close.frame, windowFrame: windowFrame).minY
            #expect(
                abs(sheetContainer.frame.height - (contentSpan + 2 * ToyboxMetrics.sheetPadding)) <= 1,
                "card \(sheetContainer.frame.height) vs content \(contentSpan) + 2 × \(ToyboxMetrics.sheetPadding)"
            )
            #expect(
                SongSheetHostedSupport.differingPixelFraction(bitmaps[.light]!, bitmaps[.dark]!) > 0.02,
                "light and dark full-width renders must differ"
            )
        }
    }

    // MARK: - Compact width

    @Test("compact 390 keeps everything inside the sheet and wraps the longest reason")
    func compactArtifactsKeepEverythingInside() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try SongSheetFixtures.makeStandardFixture()
            let loaders = await SongSheetFixtures.preloadedLoaders(for: fixture.charts)
            let canvas = SongSheetFixtures.sheetCanvas(
                prepared: fixture.prepared, log: SongSheetFixtures.HitLog(),
                style: .filled, isCompactWidth: true,
                rowLoaderOverride: SongSheetFixtures.overrideLoaders(loaders)
            )
            let bitmaps = try SongSheetHostedSupport.renderBothColorSchemes(
                canvas, size: compactViewport, filePrefix: "song-sheet-compact-390",
                directory: SongSheetHostedSupport.artifactDirectory()
            )

            let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: compactViewport)
            defer { window.orderOut(nil) }
            let frames = SongSheetHostedSupport.waitForSheetReady(window: window, hostingView: hostingView)
            let windowFrame = SongSheetHostedSupport.windowFrame(of: window, viewport: compactViewport)

            for element in frames where !element.label.isEmpty {
                let rect = SongSheetHostedSupport.viewportRect(element.frame, windowFrame: windowFrame)
                #expect(
                    CGRect(origin: .zero, size: compactViewport).insetBy(dx: -1, dy: -1).contains(rect),
                    "compact “\(element.label)” clipped: \(rect)"
                )
            }

            // The longest reason wraps to more than one line rather than
            // truncating (a single-line 32pt chip would stay under 40pt tall).
            let reasonRect = SongSheetHostedSupport.viewportRect(
                try #require(frames.first { $0.label == SongSheetFixtures.unplayableExplanation }).frame,
                windowFrame: windowFrame
            )
            #expect(reasonRect.height > 40, "reason did not wrap: \(reasonRect)")

            #expect(
                SongSheetHostedSupport.differingPixelFraction(bitmaps[.light]!, bitmaps[.dark]!) > 0.02,
                "light and dark compact renders must differ"
            )
        }
    }

    // MARK: - Long content

    @Test("long content: two-line title, wrapping chips, scrolling rows, Delete reachable")
    func longContentStaysReachable() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let (prepared, charts) = try SongSheetFixtures.makeLongContentFixture()
            #expect(prepared.content.charts.count == 6)
            let canvas = SongSheetFixtures.sheetCanvas(
                prepared: prepared, log: SongSheetFixtures.HitLog()
            )
            let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: shortViewport)
            defer { window.orderOut(nil) }
            let frames = SongSheetHostedSupport.waitFor(window: window, hostingView: hostingView) { frames in
                frames.contains { $0.label == "Play Easy" }
            }
            let windowFrame = SongSheetHostedSupport.windowFrame(of: window, viewport: shortViewport)
            try assertTitleTwoLinesAndChipsWrap(frames: frames, windowFrame: windowFrame)

            let bitmap = try rasterizeHostedView(
                canvas, size: shortViewport, colorScheme: .light,
                outputURL: SongSheetHostedSupport.artifactDirectory()
                    .appendingPathComponent("song-sheet-long-content.png")
            )
            let card = try #require(
                SongSheetHostedSupport.cardBounds(of: bitmap, cardColor: SongSheetHostedSupport.lightCard)
            )
            let close = try #require(frames.first { $0.identifier == "songSheetCloseButton" }, "no Close")
            let closeRect = SongSheetHostedSupport.viewportRect(close.frame, windowFrame: windowFrame)
            #expect(card.insetBy(dx: -4, dy: -4).contains(closeRect), "Close pushed out: \(closeRect)")

            try assertDeleteReachableByScrolling(hostingView: hostingView, window: window, windowFrame: windowFrame)
            // Scrolling the content must not move the card itself: with the
            // scroll view INSIDE the card, a scrolled raster still shows the
            // card fill at the same place (outline and shadow stay put).
            let scrolled = try rasterizeHostedView(
                canvas, size: shortViewport, scrollY: 4000, colorScheme: .light
            )
            let scrolledCard = try #require(
                SongSheetHostedSupport.cardBounds(of: scrolled, cardColor: SongSheetHostedSupport.lightCard),
                "no card in the scrolled render"
            )
            #expect(
                abs(scrolledCard.minY - card.minY) <= 2 && abs(scrolledCard.maxY - card.maxY) <= 2,
                "card moved while scrolling: \(card) → \(scrolledCard)"
            )
        }
    }

    // MARK: - Oversized header chip

    /// The viewport frames of one mounted compact sheet's genre chip (nil
    /// when absent) and Close button.
    @MainActor
    private struct CompactSheetFrames {
        let genre: CGRect?
        let close: CGRect
    }

    /// Mounts a single-chart compact sheet with `genre` and reads the
    /// viewport frames of the genre chip and the Close button.
    @MainActor
    private func mountCompactSheet(
        genre: String,
        viewport: CGSize
    ) throws -> CompactSheetFrames {
        let easy = SwiftUICoverageFixtures.makeChart(difficulty: .easy, level: 30)
        let prepared = try SongSheetFixtures.makePrepared(genre: genre, charts: [easy])
        let canvas = SongSheetFixtures.sheetCanvas(
            prepared: prepared, log: SongSheetFixtures.HitLog(),
            style: .filled, isCompactWidth: true
        )
        let mount = SongSheetHostedSupport.mount(canvas, viewport: viewport)
        defer { mount.window.orderOut(nil) }
        let frames = SongSheetHostedSupport.waitFor(
            window: mount.window, hostingView: mount.hostingView
        ) { frames in
            frames.contains { $0.identifier == "songSheetCloseButton" }
        }
        let windowFrame = SongSheetHostedSupport.windowFrame(of: mount.window, viewport: viewport)
        return CompactSheetFrames(
            genre: frames.first { $0.value == genre }.map {
                SongSheetHostedSupport.viewportRect($0.frame, windowFrame: windowFrame)
            },
            close: SongSheetHostedSupport.viewportRect(
                try #require(frames.first { $0.identifier == "songSheetCloseButton" }).frame,
                windowFrame: windowFrame
            )
        )
    }

    @Test("a genre longer than the header at 390pt stays inside and does not move Close")
    func compactLongGenreStaysInsideAndKeepsClose() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let long = try mountCompactSheet(genre: SongSheetFixtures.longContentGenre, viewport: compactViewport)
            let short = try mountCompactSheet(genre: "Rock", viewport: compactViewport)

            let genreRect = try #require(long.genre, "no genre chip")
            #expect(
                CGRect(origin: .zero, size: compactViewport).insetBy(dx: -1, dy: -1).contains(genreRect),
                "oversized genre chip overflows the sheet: \(genreRect)"
            )
            #expect(
                abs(long.close.minX - short.close.minX) <= 1 && abs(long.close.minY - short.close.minY) <= 1,
                "Close moved by the oversized genre: \(short.close) → \(long.close)"
            )
        }
    }

    /// The long title stays two lines and the long genre chip wraps onto a
    /// second chip line below the time signature.
    private func assertTitleTwoLinesAndChipsWrap(
        frames: [HostedAccessibilityElementFrameInfo],
        windowFrame: CGRect
    ) throws {
        let titleRect = SongSheetHostedSupport.viewportRect(
            try #require(frames.first { $0.value == SongSheetFixtures.longContentTitle }, "no title element").frame,
            windowFrame: windowFrame
        )
        #expect(titleRect.height <= 110, "title exceeds two lines: \(titleRect)")

        let fourFour = try #require(frames.first { $0.value == "4/4" }, "no time-signature chip")
        let genreChip = try #require(frames.first { $0.value == SongSheetFixtures.longContentGenre }, "no genre chip")
        let fourFourRect = SongSheetHostedSupport.viewportRect(fourFour.frame, windowFrame: windowFrame)
        let genreRect = SongSheetHostedSupport.viewportRect(genreChip.frame, windowFrame: windowFrame)
        #expect(genreRect.minY > fourFourRect.maxY, "genre chip did not wrap to a second line")
    }

    /// Scrolling the sheet's content to the bottom keeps Delete inside the
    /// short window.
    private func assertDeleteReachableByScrolling(
        hostingView: NSView,
        window: NSWindow,
        windowFrame: CGRect
    ) throws {
        let scrollView = try #require(firstHostedScrollView(in: hostingView), "no scroll view")
        let clip = scrollView.contentView
        let maxOffset = max(0, (scrollView.documentView?.bounds.height ?? 0) - clip.bounds.height)
        clip.scroll(to: NSPoint(x: 0, y: maxOffset))
        scrollView.reflectScrolledClipView(clip)
        hostingView.layoutSubtreeIfNeeded()
        let scrolledFrames = hostedAccessibilityFrames(in: window, hostingView: hostingView)
        let delete = try #require(
            scrolledFrames.first { $0.label == "Delete song…" },
            "no Delete after scrolling"
        )
        let deleteRect = SongSheetHostedSupport.viewportRect(delete.frame, windowFrame: windowFrame)
        #expect(
            CGRect(origin: .zero, size: shortViewport).insetBy(dx: -2, dy: -2).contains(deleteRect),
            "Delete not reachable: \(deleteRect)"
        )
    }
}
#endif
