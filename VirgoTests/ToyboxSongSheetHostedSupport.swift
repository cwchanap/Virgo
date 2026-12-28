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
import SwiftData
import Testing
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

    /// Mounts `view` at `viewport` in an offscreen window. The root is
    /// pinned to at least the viewport (top-aligned): a content-hugging
    /// canvas (the song sheet's fitted card) otherwise shrinks the hosting
    /// view — and with it the window — so frames, pixels and click points
    /// stop matching the requested viewport. Pass `styleMask` to vary the
    /// window chrome (e.g. `[.titled, .resizable]` when a navigation title
    /// must draw in the title bar).
    static func mount(
        _ view: some View,
        viewport: CGSize,
        styleMask: NSWindow.StyleMask = [.borderless]
    ) -> (window: NSWindow, hostingView: NSView) {
        let hostingView = NSHostingView(rootView: AnyView(
            view.frame(minWidth: viewport.width, minHeight: viewport.height, alignment: .top)
        ))
        hostingView.frame = CGRect(origin: .zero, size: viewport)
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: viewport),
            styleMask: styleMask,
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

    /// Async twin of `waitFor` for updates driven by Swift Concurrency
    /// tasks: a hosted main-actor task only resumes when the TEST yields
    /// (a RunLoop spin alone never drains those hops — see
    /// `SwiftUITestUtilities.waitForRenderStabilization`), so this polls
    /// with bounded `Task.yield()`s against a deadline — never a sleep or
    /// fixed delay — and records an issue when the deadline passes.
    static func waitForAsync(
        window: NSWindow,
        hostingView: NSView,
        timeout: TimeInterval = 3,
        condition: ([HostedAccessibilityElementFrameInfo]) -> Bool
    ) async -> [HostedAccessibilityElementFrameInfo] {
        var frames = hostedAccessibilityFrames(in: window, hostingView: hostingView)
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(frames), Date() < deadline {
            await Task.yield()
            hostingView.layoutSubtreeIfNeeded()
            frames = hostedAccessibilityFrames(in: window, hostingView: hostingView)
        }
        if !condition(frames) {
            Issue.record("condition not met within \(timeout)s; labels seen: \(frames.map(\.label))")
        }
        return frames
    }

    /// Bounded condition polling shared by the sheet suites: yields so
    /// hosted tasks resume, pumps the run loop so SwiftUI/AppKit renders,
    /// and returns whether `condition` ever held. Never a sleep.
    static func waitUntil(
        _ condition: @escaping () -> Bool,
        timeout: TimeInterval = 3
    ) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        var done = condition()
        while !done, Date() < deadline {
            await Task.yield()
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
            done = condition()
        }
        return done
    }

    /// Bounded sheet-frame polling shared by the sheet suites: each pass
    /// re-walks `hostingView`'s frames, yields to drain task hops, and
    /// pumps the run loop so the update actually renders. Returns the
    /// frames from the pass where `condition` held (or the deadline's).
    static func waitUntilSheetFrames(
        _ condition: @escaping ([HostedAccessibilityElementFrameInfo]) -> Bool,
        window: NSWindow,
        hostingView: NSView,
        timeout: TimeInterval = 3
    ) async -> [HostedAccessibilityElementFrameInfo] {
        var frames = hostedAccessibilityFrames(in: window, hostingView: hostingView)
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(frames), Date() < deadline {
            await Task.yield()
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
                && frames.contains { $0.label == SongSheetFixtures.unplayableExplanation }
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
    /// The long VoiceOver explanation the malformed-time-signature fixture's
    /// chip reads: "Practice unavailable." plus the long reason (source
    /// measure 33 → "measure 34").
    static let unplayableExplanation =
        "Practice unavailable. Unsupported chart timing: measure 34 The chart time signature is malformed."
    /// Long-content fixture strings, shared by the fixture builder and its
    /// layout assertions.
    static let longContentTitle =
        "An Incredibly Long Song Title That Keeps Going And Wraps To Exactly Two Lines"
    static let longContentGenre = "Jazz Fusion Latin Funk Soul Groove Afrobeat Samba"

    /// `noteCount` manual notes on the sixteenth grid at spread offsets —
    /// the shared builder behind the fixture charts' realistic counts.
    private static func playedNotes(_ noteCount: Int) -> [Note] {
        let offsets = [0.0, 0.25, 0.5, 0.75]
        return (0..<noteCount).map { index in
            SwiftUICoverageFixtures.makeNote(
                measureNumber: 1 + index / offsets.count,
                measureOffset: offsets[index % offsets.count]
            )
        }
    }

    /// A plain (resolves playable) chart carrying `noteCount` manual notes at
    /// spread offsets — realistic non-zero counts for the render fixtures.
    static func makePlayedChart(
        difficulty: Difficulty,
        level: Int,
        noteCount: Int
    ) -> Chart {
        SwiftUICoverageFixtures.makeChart(
            difficulty: difficulty,
            level: level,
            timeSignature: .fourFour,
            notes: playedNotes(noteCount)
        )
    }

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
    /// Holds EVERY waiter — a second `wait()` parks alongside the first
    /// instead of leaking it — and `open()` resumes all of them,
    /// idempotently; tests still `defer { gate.open() }` so a throwing
    /// path never leaves a waiter parked.
    final class Gate {
        private var continuations: [CheckedContinuation<Void, Never>] = []
        private var opened = false

        /// True while at least one caller is parked in `wait()` — the
        /// direct proof a test's gated loader actually entered its wait.
        var isParked: Bool { !continuations.isEmpty }

        func wait() async {
            if opened { return }
            await withCheckedContinuation { continuations.append($0) }
        }

        func open() {
            opened = true
            let parked = continuations
            continuations = []
            parked.forEach { $0.resume() }
        }
    }

    /// Rhythm-fatal chart whose chip text names the bar (the longest reason).
    static func makeFatalChart(difficulty: Difficulty) throws -> Chart {
        try makeFatalChartWithCode(.malformedTimeSignature, bar: 33, difficulty: difficulty)
    }

    /// Realistic count for the fatal fixture rows, next to the standard
    /// fixture's 412/638/911, so the fixture models a real chart's shape.
    /// Unavailable rows hide the note count entirely, so no render shows
    /// it — the count is never displayed for a fatal chart.
    private static let fatalFixtureNoteCount = 1_148

    /// Rhythm-fatal chart with a chosen diagnostic, so a resolving row's
    /// reason can differ from the standard fixture's. The notes only shape
    /// the fixture's model graph; the persisted fatal metadata keeps the
    /// timing state fatal regardless of them.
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
        let chart = SwiftUICoverageFixtures.makeChart(
            difficulty: difficulty,
            notes: playedNotes(fatalFixtureNoteCount)
        )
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
    static func makeContent(genre: String = "Rock", charts: [Chart]) throws -> SongSheetContent {
        let inserted = try insertSong(genre: genre, charts: charts)
        return SongSheetContent(song: inserted.song)
    }

    /// Prepared content + chart references from a freshly inserted song.
    static func makePrepared(genre: String = "Rock", charts: [Chart]) throws -> SongSheetPrepared {
        let inserted = try insertSong(genre: genre, charts: charts)
        return SongSheetPrepared(song: inserted.song)
    }

    /// Standard fixture: best score on Easy, a second best score on Medium,
    /// unplayed Hard, unplayable Expert with the longest reason — the four
    /// states the acceptance render must show. Counts are realistic non-zero.
    static func makeStandardFixture() throws -> SongSheetStandardFixture {
        let easy = makePlayedChart(difficulty: .easy, level: 30, noteCount: 412)
        let medium = makePlayedChart(difficulty: .medium, level: 50, noteCount: 638)
        let hard = makePlayedChart(difficulty: .hard, level: 70, noteCount: 911)
        let expert = try makeFatalChart(difficulty: .expert)
        let inserted = try insertSong(charts: [easy, medium, hard, expert])
        easy.bestScore = 204310
        medium.bestScore = 187450
        return SongSheetStandardFixture(
            prepared: SongSheetPrepared(song: inserted.song),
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
    /// slowed-only attempt on Medium (keeps the dash in this render artifact).
    static func makeLongContentFixture() throws -> (prepared: SongSheetPrepared, charts: [Chart]) {
        let easy = makePlayedChart(difficulty: .easy, level: 30, noteCount: 8)
        let medium = makePlayedChart(difficulty: .medium, level: 50, noteCount: 12)
        let hard = makePlayedChart(difficulty: .hard, level: 70, noteCount: 16)
        let expert = try makeFatalChart(difficulty: .expert)
        let extra1 = makePlayedChart(difficulty: .easy, level: 50, noteCount: 10)
        let extra2 = makePlayedChart(difficulty: .hard, level: 80, noteCount: 20)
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
        return (SongSheetPrepared(song: inserted.song), inserted.song.charts)
    }

    /// The sheet mounted in the shared chrome on the resolved ground.
    static func sheetCanvas(
        prepared: SongSheetPrepared,
        log: HitLog,
        style: ToyboxSheetStyle = .floating,
        isCompactWidth: Bool = false,
        previewState: ToyboxPreviewState = .idle,
        scores: SongSheetScoresState? = nil,
        rowLoaderOverride: ((Chart) -> ChartPracticeStateLoader?)? = nil
    ) -> some View {
        ToyboxSheetChrome(style: style, isCompactWidth: isCompactWidth) {
            SongSheet(
                prepared: prepared,
                previewState: previewState,
                style: style,
                isCompactWidth: isCompactWidth,
                onPlay: { log.played.append($0) },
                onPreviewTap: { log.previewTaps += 1 },
                onClose: { log.closes += 1 },
                onDelete: {
                    log.deletes += 1
                    return true
                },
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
    /// Content + chart references paired once, exactly as production builds
    /// them when the song is tapped.
    let prepared: SongSheetPrepared
    let charts: [Chart]
    let song: Song
    let context: ModelContext
    let easy: Chart
    let medium: Chart
    let hard: Chart
    let expert: Chart
}
#endif
