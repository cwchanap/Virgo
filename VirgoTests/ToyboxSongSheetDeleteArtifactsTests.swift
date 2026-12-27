//
//  ToyboxSongSheetDeleteArtifactsTests.swift
//  VirgoTests
//
//  The VIRGO-39 states-board delete artifacts (C.2): preview playing with a
//  slowed-only dash, deleting, and delete failed — Light and Dark PNGs plus
//  the geometry assertions (alert bar above the Delete control, inside the
//  card, nothing clipped). All three states render the SAME four-row song,
//  so the renders are comparable.
//

import SwiftUI
import SwiftData
import Testing
@testable import Virgo

#if os(macOS)
import AppKit

/// A sheet canvas whose delete closure the test chooses: gated (deleting) or
/// failing (the alert bar). The root is pinned to the viewport (top-aligned)
/// like `SongSheetHostedSupport.mount` — the content-hugging fitted card
/// would otherwise shrink the session's hosting view.
private struct DeleteStateCanvas: View {
    let prepared: SongSheetPrepared
    let onDelete: () async -> Bool
    let onClose: () -> Void
    let viewport: CGSize

    var body: some View {
        ToyboxSheetChrome(style: .floating, isCompactWidth: false) {
            SongSheet(
                prepared: prepared,
                previewState: .idle,
                style: .floating,
                isCompactWidth: false,
                onPlay: { _ in },
                onPreviewTap: {},
                onClose: onClose,
                onDelete: onDelete
            )
        }
        .toyboxSurface()
        .frame(minWidth: viewport.width, minHeight: viewport.height, alignment: .top)
    }
}

/// The alert bar slab's bounds in bitmap points (scale 1): the rows whose
/// alert-pink run is at least three-fifths of the bitmap wide and that start
/// no higher than `below` — the bar spans the card, while the Expert row's
/// pink reason chip is narrow and sits above the bar — then the bounding box
/// of those rows' pink pixels (background, icon and padding render on the
/// slab fill). File-private to keep the suite's type body under its limit.
@MainActor
private func alertBarBounds(of bitmap: RasterBitmap, below: Int) -> CGRect? {
    let alertPink = RasterPixel(red: 255, green: 148, blue: 206, alpha: 255)
    let wideRun = bitmap.width * 3 / 5
    var minX = Int.max, maxX = -1, minY = Int.max, maxY = -1
    for y in max(0, below)..<bitmap.height {
        var rowMinX = Int.max
        var rowMaxX = -1
        for x in 0..<bitmap.width
        where SongSheetHostedSupport.channelDelta(bitmap.pixel(at: y * bitmap.width + x), alertPink) <= 12 {
            rowMinX = min(rowMinX, x)
            rowMaxX = max(rowMaxX, x)
        }
        guard rowMaxX - rowMinX + 1 >= wideRun else { continue }
        minX = min(minX, rowMinX)
        maxX = max(maxX, rowMaxX)
        minY = min(minY, y)
        maxY = max(maxY, y)
    }
    guard maxX >= minX else { return nil }
    return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
}

@Suite("Toybox song sheet delete artifacts", .serialized)
@MainActor
struct ToyboxSongSheetDeleteArtifactsTests {
    private let viewport = CGSize(width: 760, height: 900)
    /// The failed state adds the alert bar above the Delete control; the
    /// taller canvas keeps the whole four-row card visible with nothing
    /// below the fold.
    private let failedViewport = CGSize(width: 760, height: 1060)

    /// The one four-row song every delete-state artifact renders: best-score
    /// Easy, slowed-only Medium (the dash), unplayed Hard, unplayable Expert
    /// — so states, deleting and delete-failed renders are comparable.
    private func makeStateArtifactFixture() throws -> SongSheetStandardFixture {
        let easy = SongSheetFixtures.makePlayedChart(difficulty: .easy, level: 30, noteCount: 412)
        let medium = SongSheetFixtures.makePlayedChart(difficulty: .medium, level: 50, noteCount: 638)
        let hard = SongSheetFixtures.makePlayedChart(difficulty: .hard, level: 70, noteCount: 911)
        let expert = try SongSheetFixtures.makeFatalChart(difficulty: .expert)
        let inserted = try SongSheetFixtures.insertSong(charts: [easy, medium, hard, expert])
        easy.bestScore = 204310
        inserted.context.insert(
            ScoreRecord(
                score: 1500, maxCombo: 12, accuracy: 90, speedMultiplier: 0.75,
                playedAt: Date(), chart: medium
            )
        )
        try inserted.context.save()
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

    private func viewportFrame(
        _ element: HostedAccessibilityElementFrameInfo,
        windowFrame: CGRect
    ) -> CGRect {
        SongSheetHostedSupport.viewportRect(element.frame, windowFrame: windowFrame)
    }

    private func assertInsideViewport(
        _ frames: [HostedAccessibilityElementFrameInfo],
        windowFrame: CGRect,
        size: CGSize
    ) {
        let bounds = CGRect(origin: .zero, size: size).insetBy(dx: -2, dy: -2)
        for element in frames {
            #expect(
                bounds.contains(viewportFrame(element, windowFrame: windowFrame)),
                "\(element.label.isEmpty ? element.identifier : element.label) clipped"
            )
        }
    }

    /// Fraction of pixels that differ between the two renders inside `rect`
    /// (viewport points) — the ring/badge dimming probe.
    private func differingFraction(
        _ a: RasterBitmap,
        _ b: RasterBitmap,
        rect: CGRect,
        viewport: CGSize
    ) -> Double? {
        guard a.width == b.width, a.height == b.height, viewport.width > 0, viewport.height > 0 else {
            return nil
        }
        let scaleX = Double(a.width) / viewport.width
        let scaleY = Double(a.height) / viewport.height
        let pixelRect = CGRect(
            x: (rect.minX * scaleX).rounded(),
            y: (rect.minY * scaleY).rounded(),
            width: (rect.width * scaleX).rounded(),
            height: (rect.height * scaleY).rounded()
        ).integral
        var differing = 0
        var total = 0
        for y in Int(pixelRect.minY)..<Int(pixelRect.maxY) {
            for x in Int(pixelRect.minX)..<Int(pixelRect.maxX) {
                guard x >= 0, x < a.width, y >= 0, y < a.height else { continue }
                total += 1
                if SongSheetHostedSupport.channelDelta(
                    a.pixel(at: y * a.width + x), b.pixel(at: y * a.width + x)
                ) > 24 {
                    differing += 1
                }
            }
        }
        guard total > 0 else { return nil }
        return Double(differing) / Double(total)
    }

    /// Mean per-pixel channel distance from `card` over `rect` (viewport
    /// points) — how far the region sits from the card colour, so the dimmed
    /// ring reads strictly closer to the card than the full-colour one.
    private func meanDistanceFromCard(
        _ bitmap: RasterBitmap,
        rect: CGRect,
        viewport: CGSize,
        card: RasterPixel
    ) -> Double? {
        guard viewport.width > 0, viewport.height > 0 else {
            return nil
        }
        let scaleX = Double(bitmap.width) / viewport.width
        let scaleY = Double(bitmap.height) / viewport.height
        let pixelRect = CGRect(
            x: (rect.minX * scaleX).rounded(),
            y: (rect.minY * scaleY).rounded(),
            width: (rect.width * scaleX).rounded(),
            height: (rect.height * scaleY).rounded()
        ).integral
        var total = 0.0
        var count = 0
        for y in Int(pixelRect.minY)..<Int(pixelRect.maxY) {
            for x in Int(pixelRect.minX)..<Int(pixelRect.maxX) {
                guard x >= 0, x < bitmap.width, y >= 0, y < bitmap.height else { continue }
                total += Double(SongSheetHostedSupport.channelDelta(bitmap.pixel(at: y * bitmap.width + x), card))
                count += 1
            }
        }
        guard count > 0 else { return nil }
        return total / Double(count)
    }

    /// Confirms the delete and waits (bounded) until the sheet shows `label`.
    private func driveDelete(
        _ session: HostedAccessibilitySession,
        until label: String
    ) async throws {
        #expect(session.press(targetLabel: "Delete song…").accepted, "no Delete song… control")
        #expect(session.pressInPresentedSheet(targetLabel: "Delete").accepted, "no confirm Delete")
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline {
            if session.labels().labels.contains(label) { return }
            await Task.yield()
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
        Issue.record("the sheet never showed \(label)")
    }

    @Test("states artifact: slowed-only dash and a playing preview, Light and Dark")
    func statesArtifactsWithSlowedOnlyAndPlayingPreview() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try makeStateArtifactFixture()
            let loaders = await SongSheetFixtures.preloadedLoaders(for: fixture.charts)
            let canvas = SongSheetFixtures.sheetCanvas(
                prepared: fixture.prepared,
                log: SongSheetFixtures.HitLog(),
                previewState: .playing,
                rowLoaderOverride: SongSheetFixtures.overrideLoaders(loaders)
            )
            let bitmaps = try SongSheetHostedSupport.renderBothColorSchemes(
                canvas, size: viewport, filePrefix: "song-sheet-states",
                directory: SongSheetHostedSupport.artifactDirectory()
            )

            let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: viewport)
            defer { window.orderOut(nil) }
            let frames = SongSheetHostedSupport.waitFor(window: window, hostingView: hostingView) {
                $0.first { $0.label == "Play Easy" }?.isEnabled == true
            }
            #expect(frames.contains { $0.label == "No full-speed score yet. Show scores for Medium." })
            #expect(frames.contains { $0.label == "Pause preview of Thunder Beat" })
            assertInsideViewport(
                frames,
                windowFrame: SongSheetHostedSupport.windowFrame(of: window, viewport: viewport),
                size: viewport
            )
            #expect(
                SongSheetHostedSupport.differingPixelFraction(bitmaps[.light]!, bitmaps[.dark]!) > 0.02,
                "light and dark states renders must differ"
            )
        }
    }

    /// While deleting the ring and badge render dimmed (the same 0.45 a
    /// disabled row gets): their region must differ from the pre-delete
    /// render in BOTH schemes, and sit strictly closer to the card colour —
    /// dimmed, not recoloured.
    private func assertRingDimmed(
        referenceLight: RasterBitmap,
        referenceDark: RasterBitmap,
        deletingLight: RasterBitmap,
        deletingDark: RasterBitmap,
        ringRect: CGRect
    ) {
        let lightCard = SongSheetHostedSupport.lightCard
        let darkCard = SongSheetHostedSupport.darkCard
        #expect(
            (differingFraction(referenceLight, deletingLight, rect: ringRect, viewport: viewport) ?? 0) > 0.05,
            "the ring/badge did not dim in the light deleting render"
        )
        #expect(
            (differingFraction(referenceDark, deletingDark, rect: ringRect, viewport: viewport) ?? 0) > 0.05,
            "the ring/badge did not dim in the dark deleting render"
        )
        let lightMean: Double =
            meanDistanceFromCard(deletingLight, rect: ringRect, viewport: viewport, card: lightCard) ?? 1
        let lightReference: Double =
            meanDistanceFromCard(referenceLight, rect: ringRect, viewport: viewport, card: lightCard) ?? 0
        let darkMean: Double =
            meanDistanceFromCard(deletingDark, rect: ringRect, viewport: viewport, card: darkCard) ?? 1
        let darkReference: Double =
            meanDistanceFromCard(referenceDark, rect: ringRect, viewport: viewport, card: darkCard) ?? 0
        #expect(lightMean < lightReference, "the light deleting ring is not dimmed toward the card")
        #expect(darkMean < darkReference, "the dark deleting ring is not dimmed toward the card")
    }

    @Test("deleting artifact: spinner with Deleting… inside the card, Light and Dark")
    func deletingArtifacts() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try makeStateArtifactFixture()
            let gate = SongSheetFixtures.Gate()
            let session = HostedAccessibilitySession(
                of: DeleteStateCanvas(
                    prepared: fixture.prepared,
                    onDelete: { await gate.wait(); return true },
                    onClose: {},
                    viewport: viewport
                ),
                viewport: viewport
            )
            defer {
                gate.open()
                session.close()
            }
            // The ring's geometry is fixed before the delete: the dimming
            // probe below compares this exact region pre/post deletion.
            let ring = try #require(
                session.frames().first { $0.label == "Preview Thunder Beat" }, "no preview ring"
            )
            let ringRect = viewportFrame(ring, windowFrame: session.hostingWindowFrame)
            let referenceLight = try session.bitmap(colorScheme: .light)
            let referenceDark = try session.bitmap(colorScheme: .dark)

            try await driveDelete(session, until: "Deleting…")
            let directory = SongSheetHostedSupport.artifactDirectory()
            try session.snapshot(
                to: directory.appendingPathComponent("song-sheet-deleting-light.png"), colorScheme: .light
            )
            try session.snapshot(
                to: directory.appendingPathComponent("song-sheet-deleting-dark.png"), colorScheme: .dark
            )
            let frames = session.frames()
            #expect(frames.contains { $0.label == "Deleting…" })
            #expect(!frames.contains { $0.identifier == "songSheetDeleteButton" })
            assertInsideViewport(frames, windowFrame: session.hostingWindowFrame, size: viewport)

            // While deleting the ring and badge render dimmed (the same
            // 0.45 a disabled row gets) — asserted per scheme below.
            let deletingLight = try session.bitmap(colorScheme: .light)
            let deletingDark = try session.bitmap(colorScheme: .dark)
            assertRingDimmed(
                referenceLight: referenceLight,
                referenceDark: referenceDark,
                deletingLight: deletingLight,
                deletingDark: deletingDark,
                ringRect: ringRect
            )
        }
    }

    @Test("delete-failed artifact: alert bar above the Delete control, Light and Dark")
    func deleteFailedArtifacts() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try makeStateArtifactFixture()
            let session = HostedAccessibilitySession(
                of: DeleteStateCanvas(
                    prepared: fixture.prepared,
                    onDelete: { false },
                    onClose: {},
                    viewport: failedViewport
                ),
                viewport: failedViewport
            )
            defer { session.close() }
            let alertTitle = "Couldn’t delete Thunder Beat."
            try await driveDelete(session, until: alertTitle)
            let directory = SongSheetHostedSupport.artifactDirectory()
            try session.snapshot(
                to: directory.appendingPathComponent("song-sheet-delete-failed-light.png"), colorScheme: .light
            )
            try session.snapshot(
                to: directory.appendingPathComponent("song-sheet-delete-failed-dark.png"), colorScheme: .dark
            )
            let frames = session.frames()
            let alert = try #require(frames.first { $0.label == alertTitle }, "no alert bar")
            let message = try #require(
                frames.first { $0.label == "The song is still here. Try again." }, "no alert message"
            )
            let delete = try #require(
                frames.first { $0.identifier == "songSheetDeleteButton" }, "no Delete control"
            )
            let alertRect = viewportFrame(alert, windowFrame: session.hostingWindowFrame)
            let deleteRect = viewportFrame(delete, windowFrame: session.hostingWindowFrame)
            #expect(alertRect.maxY <= deleteRect.minY + 2, "the alert bar must sit above the Delete control")
            assertInsideViewport(frames, windowFrame: session.hostingWindowFrame, size: failedViewport)

            // The FULL alert bar — background slab, icon and padding — lies
            // inside the CARD, not only the viewport, and both of its text
            // lines lie inside the bar: nothing of the bar is clipped.
            let lightRender = try session.bitmap(colorScheme: .light)
            let card = try #require(
                SongSheetHostedSupport.cardBounds(of: lightRender, cardColor: SongSheetHostedSupport.lightCard),
                "no card found in the failed render"
            )
            let allowed = card.insetBy(dx: -4, dy: -4)
            let bar = try #require(
                alertBarBounds(of: lightRender, below: Int(alertRect.minY) - 40),
                "no alert bar slab in the failed render"
            )
            let messageRect = viewportFrame(message, windowFrame: session.hostingWindowFrame)
            #expect(allowed.contains(bar), "the alert bar is clipped by the card")
            let barInterior = bar.insetBy(dx: 2, dy: 2)
            #expect(barInterior.contains(alertRect), "the alert title line is outside the bar")
            #expect(barInterior.contains(messageRect), "the alert message line is outside the bar")
        }
    }
}
#endif
