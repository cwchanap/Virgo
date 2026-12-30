//
//  ToyboxSongSheetLayoutTests.swift
//  VirgoTests
//
//  Hosted layout of the Toybox song sheet (VIRGO-39): at full width every
//  row and Close stay inside the filled sheet; at 390pt nothing is clipped
//  and the longest reason wraps instead of truncating; a long title stops at two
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

    /// Every labelled element and the Close button must sit inside the
    /// filled sheet's viewport.
    private func assertAllInsideSheet(
        frames: [HostedAccessibilityElementFrameInfo],
        close: HostedAccessibilityElementFrameInfo,
        viewport: CGSize,
        windowFrame: CGRect
    ) {
        let allowed = CGRect(origin: .zero, size: viewport).insetBy(dx: -2, dy: -2)
        for element in frames where !element.label.isEmpty {
            let rect = SongSheetHostedSupport.viewportRect(element.frame, windowFrame: windowFrame)
            #expect(allowed.contains(rect), "“\(element.label)” outside the sheet: \(rect)")
        }
        #expect(allowed.contains(SongSheetHostedSupport.viewportRect(close.frame, windowFrame: windowFrame)))
    }

    // MARK: - Regular width

    @Test("full-width sheet keeps every row and Close inside the sheet, Light and Dark artifacts")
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

            #expect(bitmaps[.light] != nil, "missing light artifact")
            #expect(bitmaps[.dark] != nil, "missing dark artifact")
            assertAllInsideSheet(
                frames: frames, close: close, viewport: fullViewport, windowFrame: windowFrame
            )

            // Regular width keeps the filled sheet's 680pt content cap.
            let sheetContainer = try #require(
                frames.first { $0.label == "Thunder Beat: choose difficulty" },
                "no sheet container element"
            )
            #expect(sheetContainer.frame.width <= ToyboxMetrics.sheetMaxCardWidth + 1)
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
                isCompactWidth: true,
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

            // At 390pt the trophy remains on the name/Play line when that
            // line fits, instead of making every scored row taller.
            let trophy = try #require(
                frames.first { $0.label == "Best score 204,310. Show scores for Easy." },
                "no Easy trophy control"
            )
            let play = try #require(frames.first { $0.label == "Play Easy" }, "no Play Easy element")
            #expect(
                abs(trophy.frame.midY - play.frame.midY) <= 1,
                "390pt trophy moved onto its own line: trophy \(trophy.frame), Play \(play.frame)"
            )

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

            _ = try rasterizeHostedView(
                canvas, size: shortViewport, colorScheme: .light,
                outputURL: SongSheetHostedSupport.artifactDirectory()
                    .appendingPathComponent("song-sheet-long-content.png")
            )
            let close = try #require(frames.first { $0.identifier == "songSheetCloseButton" }, "no Close")
            let closeRect = SongSheetHostedSupport.viewportRect(close.frame, windowFrame: windowFrame)
            #expect(
                CGRect(origin: .zero, size: shortViewport).insetBy(dx: -2, dy: -2).contains(closeRect),
                "Close pushed out: \(closeRect)"
            )

            try assertDeleteReachableByScrolling(hostingView: hostingView, window: window, windowFrame: windowFrame)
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
            isCompactWidth: true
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
        let title = SongSheetFixtures.longContentTitle
        let titleRect = SongSheetHostedSupport.viewportRect(
            try #require(frames.first { $0.value == title || $0.label == title }, "no title element").frame,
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
