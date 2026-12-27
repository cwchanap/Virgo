//
//  ToyboxSongSheetHostedSupport.swift
//  VirgoTests
//
//  Mounted-window and pixel helpers shared by the VIRGO-39 song-sheet suites
//  (row and sheet): offscreen mount, bounded frame polling, AX→viewport
//  conversion, click points, card bounding boxes, the artifact directory,
//  and the shared song-sheet fixtures.
//

import SwiftUI
@testable import Virgo

#if os(macOS)
import AppKit

@MainActor
enum SongSheetHostedSupport {
    // Light-scheme reference colours (dark scheme only ever needs the card).
    static let lightCard = RasterPixel(red: 255, green: 255, blue: 255, alpha: 255)
    static let darkCard = RasterPixel(red: 44, green: 37, blue: 66, alpha: 255)
    static let lightOutline = RasterPixel(red: 0x17, green: 0x13, blue: 0x1F, alpha: 255)
    static let lightUnavailableOutline = RasterPixel(red: 0x7F, green: 0x78, blue: 0x90, alpha: 255)

    /// Mounts `view` at `viewport` in an offscreen borderless window.
    static func mount(_ view: some View, viewport: CGSize) -> (window: NSWindow, hostingView: NSView) {
        let hostingView = NSHostingView(rootView: AnyView(view))
        hostingView.frame = CGRect(origin: .zero, size: viewport)
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: viewport),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = hostingView
        window.orderBack(nil)
        hostingView.layoutSubtreeIfNeeded()
        hostingView.displayIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        return (window: window, hostingView: hostingView)
    }

    /// Polls the mounted tree until `condition` holds (or the deadline
    /// passes) — async state (timing checks) settles a run loop hop after
    /// mounting, so assertions poll instead of sleeping.
    static func waitFor(
        window: NSWindow,
        hostingView: NSView,
        timeout: TimeInterval = 3,
        condition: ([HostedAccessibilityElementFrameInfo]) -> Bool
    ) -> [HostedAccessibilityElementFrameInfo] {
        var frames = hostedAccessibilityFrames(in: window, hostingView: hostingView)
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(frames), Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
            hostingView.layoutSubtreeIfNeeded()
            frames = hostedAccessibilityFrames(in: window, hostingView: hostingView)
        }
        return frames
    }

    /// Waits until the standard fixture sheet is fully resolved: Easy's Play
    /// enabled and Expert's unplayable reason present.
    static func waitForSheetReady(
        window: NSWindow,
        hostingView: NSView
    ) -> [HostedAccessibilityElementFrameInfo] {
        waitFor(window: window, hostingView: hostingView) { frames in
            frames.first { $0.label == "Play Easy" }?.isEnabled == true
                && frames.contains { $0.label == SongSheetFixtures.unplayableReason }
        }
    }

    /// The hosting view's screen rect — the same space AX frames report.
    static func windowFrame(of window: NSWindow, viewport: CGSize) -> CGRect {
        window.convertToScreen(CGRect(origin: .zero, size: viewport))
    }

    /// Converts an AX frame (screen space, bottom-left origin) to a click
    /// point in this window's coordinate space (also bottom-left origin).
    static func windowClickPoint(of frame: CGRect, in window: NSWindow, viewport: CGSize) -> NSPoint {
        let screen = windowFrame(of: window, viewport: viewport)
        return NSPoint(x: frame.midX - screen.minX, y: frame.midY - screen.minY)
    }

    /// Clicks the centre of an accessibility `frame` inside `window`.
    static func click(_ frame: CGRect, in window: NSWindow, viewport: CGSize) {
        dispatchClick(at: windowClickPoint(of: frame, in: window, viewport: viewport), in: window)
    }

    /// Converts an AX frame to the viewport's top-left coordinates.
    static func viewportRect(_ axFrame: CGRect, windowFrame: CGRect) -> CGRect {
        CGRect(
            x: axFrame.minX - windowFrame.minX,
            y: windowFrame.maxY - axFrame.maxY,
            width: axFrame.width,
            height: axFrame.height
        )
    }

    static func channelDelta(_ a: RasterPixel, _ b: RasterPixel) -> Int {
        abs(Int(a.red) - Int(b.red))
            + abs(Int(a.green) - Int(b.green))
            + abs(Int(a.blue) - Int(b.blue))
    }

    static func differingPixelFraction(_ a: RasterBitmap, _ b: RasterBitmap) -> Double {
        guard a.pixelCount == b.pixelCount, a.pixelCount > 0 else { return 1 }
        let differing = (0..<a.pixelCount).filter { channelDelta(a.pixel(at: $0), b.pixel(at: $0)) > 24 }.count
        return Double(differing) / Double(a.pixelCount)
    }

    /// Bounding box of pixels matching `cardColor` within tolerance — the
    /// card/slab region drawn on the resolved ground.
    static func cardBounds(of bitmap: RasterBitmap, cardColor: RasterPixel) -> CGRect? {
        var minX = Int.max, minY = Int.max
        var maxX = -1, maxY = -1
        for y in 0..<bitmap.height {
            for x in 0..<bitmap.width
            where channelDelta(bitmap.pixel(at: y * bitmap.width + x), cardColor) <= 12 {
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX >= minX else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }

    /// Light and Dark rasters of one canvas, written as
    /// `<filePrefix>-light.png` / `<filePrefix>-dark.png` into `directory`.
    static func renderBothColorSchemes(
        _ view: some View,
        size: CGSize,
        filePrefix: String,
        directory: URL
    ) throws -> [ColorScheme: RasterBitmap] {
        var bitmaps: [ColorScheme: RasterBitmap] = [:]
        for scheme in [ColorScheme.light, .dark] {
            let suffix = scheme == .dark ? "dark" : "light"
            bitmaps[scheme] = try rasterizeHostedView(
                view,
                size: size,
                colorScheme: scheme,
                outputURL: directory.appendingPathComponent("\(filePrefix)-\(suffix).png")
            )
        }
        return bitmaps
    }

    /// Honors `TOYBOX_ARTIFACT_DIR` (xcodebuild forwards `TEST_RUNNER_`-prefixed
    /// env vars stripped of the prefix); falls back to a clean temp directory.
    static func artifactDirectory() -> URL {
        if let custom = ProcessInfo.processInfo.environment["TOYBOX_ARTIFACT_DIR"], !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        return FileManager.default.temporaryDirectory
            .appendingPathComponent("toybox-artifacts", isDirectory: true)
    }
}

// MARK: - Shared song-sheet fixtures

@MainActor
enum SongSheetFixtures {
    /// The long chip reason the malformed-time-signature fixture produces
    /// (source measure 33 → "bar 34").
    static let unplayableReason = "Can't play: unreadable time signature in bar 34"
    /// Long-content fixture strings, shared by the fixture builder and its
    /// layout assertions.
    static let longContentTitle =
        "An Incredibly Long Song Title That Keeps Going And Wraps To Exactly Two Lines"
    static let longContentGenre = "Jazz Fusion Latin Funk Soul Groove Afrobeat Samba"

    /// Tap recorder shared by the row and sheet suites.
    final class HitLog {
        var played: [Chart] = []
        var scores: [Chart] = []
        var previewTaps = 0
        var closes = 0
        var deletes = 0
    }

    /// Suspends `ChartPracticeStateLoader.load` at its wait point until
    /// `open()` — never opened, the row keeps rendering as "being checked".
    /// Test-owned gate standing in for the loader's injected wait. `open()`
    /// may run before the loader enters `wait()` (the row can observe
    /// `.loading` first), so the flag releases the parked call immediately.
    final class Gate {
        private var continuation: CheckedContinuation<Void, Never>?
        private var opened = false

        func wait() async {
            if opened { return }
            await withCheckedContinuation { continuation = $0 }
        }

        func open() {
            opened = true
            continuation?.resume()
            continuation = nil
        }
    }

    /// Rhythm-fatal chart whose chip text names the bar (the longest reason).
    static func makeFatalChart(difficulty: Difficulty) throws -> Chart {
        try makeFatalChartWithCode(.malformedTimeSignature, bar: 33, difficulty: difficulty)
    }

    /// Rhythm-fatal chart with a chosen diagnostic, so a resolving row's
    /// reason can differ from the standard fixture's.
    static func makeFatalChartWithCode(
        _ code: RhythmDiagnosticCode,
        bar: Int?,
        difficulty: Difficulty = .hard
    ) throws -> Chart {
        let diagnostic = try PersistedRhythmDiagnostic(
            code: code,
            severity: .timingFatal,
            sourceMeasureIndex: bar
        )
        let metadata = try ChartRhythmMetadata(
            timeSignature: nil,
            feel: .straight,
            measureLengthOverrides: [],
            bgmStartAnchor: nil,
            timingStatus: .fatal,
            diagnostics: [diagnostic]
        )
        let chart = SwiftUICoverageFixtures.makeChart(difficulty: difficulty)
        try chart.setRhythmMetadata(metadata)
        return chart
    }

    /// Inserts a song with the given charts. Plain inserted charts (no notes,
    /// no metadata) resolve playable — pinned by the row suite's
    /// fixturePlainChartResolvesPlayable.
    static func insertSong(
        title: String = "Thunder Beat",
        artist: String = "Rock Masters",
        bpm: Double = 140,
        duration: String = "3:45",
        genre: String = "Rock",
        charts: [Chart]
    ) throws -> (song: Song, context: ModelContext) {
        let song = SwiftUICoverageFixtures.makeSong(
            title: title,
            artist: artist,
            bpm: bpm,
            duration: duration,
            genre: genre,
            charts: charts
        )
        let context = TestContainer.shared.context
        context.insert(song)
        song.charts.forEach { context.insert($0) }
        try context.save()
        return (song, context)
    }

    /// Content built from a freshly inserted song with the given charts.
    static func makeContent(charts: [Chart]) throws -> SongSheetContent {
        let inserted = try insertSong(charts: charts)
        return SongSheetContent(song: inserted.song)
    }

    /// Standard fixture: best score on Easy, a slowed-only attempt on Medium,
    /// unplayed Hard, unplayable Expert with the longest reason.
    static func makeStandardFixture() throws -> SongSheetStandardFixture {
        let easy = SwiftUICoverageFixtures.makeChart(difficulty: .easy, level: 30)
        let medium = SwiftUICoverageFixtures.makeChart(difficulty: .medium, level: 50)
        let hard = SwiftUICoverageFixtures.makeChart(difficulty: .hard, level: 70)
        let expert = try makeFatalChart(difficulty: .expert)
        let inserted = try insertSong(charts: [easy, medium, hard, expert])
        easy.bestScore = 204310
        let attempt = ScoreRecord(
            score: 1500, maxCombo: 12, accuracy: 90, speedMultiplier: 0.75,
            playedAt: Date(), chart: medium
        )
        inserted.context.insert(attempt)
        try inserted.context.save()
        return SongSheetStandardFixture(
            content: SongSheetContent(song: inserted.song),
            charts: [easy, medium, hard, expert],
            song: inserted.song,
            context: inserted.context,
            easy: easy,
            medium: medium,
            hard: hard,
            expert: expert
        )
    }

    /// Six charts (two extra beyond easy/medium/hard/expert) with a very long
    /// title and a long genre; best scores on Easy and the extras, a
    /// slowed-only attempt on Medium.
    static func makeLongContentFixture() throws -> (content: SongSheetContent, charts: [Chart]) {
        let easy = SwiftUICoverageFixtures.makeChart(difficulty: .easy, level: 30)
        let medium = SwiftUICoverageFixtures.makeChart(difficulty: .medium, level: 50)
        let hard = SwiftUICoverageFixtures.makeChart(difficulty: .hard, level: 70)
        let expert = try makeFatalChart(difficulty: .expert)
        let extra1 = SwiftUICoverageFixtures.makeChart(difficulty: .easy, level: 50)
        let extra2 = SwiftUICoverageFixtures.makeChart(difficulty: .hard, level: 80)
        easy.bestScore = 204310
        extra1.bestScore = 100000
        extra2.bestScore = 90000
        let inserted = try insertSong(
            title: longContentTitle,
            genre: longContentGenre,
            charts: [easy, medium, hard, expert, extra1, extra2]
        )
        let attempt = ScoreRecord(
            score: 1500, maxCombo: 12, accuracy: 90, speedMultiplier: 0.75,
            playedAt: Date(), chart: medium
        )
        inserted.context.insert(attempt)
        try inserted.context.save()
        return (SongSheetContent(song: inserted.song), inserted.song.charts)
    }

    /// The sheet mounted in the shared chrome on the resolved ground.
    static func sheetCanvas(
        content: SongSheetContent,
        charts: [Chart],
        log: HitLog,
        style: ToyboxSheetStyle = .floating,
        isCompactWidth: Bool = false,
        previewState: ToyboxPreviewState = .idle,
        scores: SongSheetScoresState? = nil,
        rowLoaderOverride: ((Chart) -> ChartPracticeStateLoader?)? = nil
    ) -> some View {
        ToyboxSheetChrome(style: style, isCompactWidth: isCompactWidth) {
            SongSheet(
                content: content,
                charts: charts,
                previewState: previewState,
                style: style,
                isCompactWidth: isCompactWidth,
                onPlay: { log.played.append($0) },
                onPreviewTap: { log.previewTaps += 1 },
                onClose: { log.closes += 1 },
                onDelete: { log.deletes += 1 },
                scores: scores,
                rowLoaderOverride: rowLoaderOverride
            )
        }
        .toyboxSurface()
    }

    /// Preloads one loader per chart so playable rows render enabled from the
    /// first frame. Mounted-hosted task-driven resolution is exercised by the
    /// gated checking-row test instead.
    static func preloadedLoaders(
        for charts: [Chart]
    ) async -> [PersistentIdentifier: ChartPracticeStateLoader] {
        var loaders: [PersistentIdentifier: ChartPracticeStateLoader] = [:]
        for chart in charts {
            let loader = ChartPracticeStateLoader()
            await loader.load(chart: chart)
            loaders[chart.persistentModelID] = loader
        }
        return loaders
    }

    /// Maps each chart to its preloaded loader.
    static func overrideLoaders(
        _ loaders: [PersistentIdentifier: ChartPracticeStateLoader]
    ) -> (Chart) -> ChartPracticeStateLoader? {
        { chart in loaders[chart.persistentModelID] }
    }
}

/// The standard easy/medium/hard/expert fixture plus everything needed to
/// mount a sheet for it. Tiny struct instead of the previous big tuples.
@MainActor
struct SongSheetStandardFixture {
    let content: SongSheetContent
    let charts: [Chart]
    let song: Song
    let context: ModelContext
    let easy: Chart
    let medium: Chart
    let hard: Chart
    let expert: Chart
}
#endif
