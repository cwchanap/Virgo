//
//  ToyboxSongSheetDeleteArtifactsTests.swift
//  VirgoTests
//
//  The VIRGO-39 states-board delete artifacts (C.2): preview playing with a
//  slowed-only dash, deleting, and delete failed — Light and Dark PNGs plus
//  the geometry assertions (alert bar above the Delete control, inside the
//  card, nothing clipped).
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

@Suite("Toybox song sheet delete artifacts", .serialized)
@MainActor
struct ToyboxSongSheetDeleteArtifactsTests {
    private let viewport = CGSize(width: 760, height: 900)
    /// The failed state adds the alert bar above the Delete control; the
    /// taller canvas keeps the whole card visible with nothing below the fold.
    private let failedViewport = CGSize(width: 760, height: 1060)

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
            let easy = SongSheetFixtures.makePlayedChart(difficulty: .easy, level: 30, noteCount: 8)
            let medium = SongSheetFixtures.makePlayedChart(difficulty: .medium, level: 50, noteCount: 12)
            let hard = SongSheetFixtures.makePlayedChart(difficulty: .hard, level: 70, noteCount: 16)
            let inserted = try SongSheetFixtures.insertSong(charts: [easy, medium, hard])
            easy.bestScore = 204310
            inserted.context.insert(
                ScoreRecord(
                    score: 1500, maxCombo: 12, accuracy: 90, speedMultiplier: 0.75,
                    playedAt: Date(), chart: medium
                )
            )
            try inserted.context.save()
            let prepared = SongSheetPrepared(song: inserted.song)
            let loaders = await SongSheetFixtures.preloadedLoaders(for: [easy, medium, hard])
            let canvas = SongSheetFixtures.sheetCanvas(
                prepared: prepared,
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

    @Test("deleting artifact: spinner with Deleting… inside the card, Light and Dark")
    func deletingArtifacts() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try SongSheetFixtures.makeStandardFixture()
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
        }
    }

    @Test("delete-failed artifact: alert bar above the Delete control, Light and Dark")
    func deleteFailedArtifacts() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            // Three playable rows: with the alert bar the whole card must fit
            // the viewport, so the alert and the Delete control show unclipped.
            let easy = SongSheetFixtures.makePlayedChart(difficulty: .easy, level: 30, noteCount: 412)
            let medium = SongSheetFixtures.makePlayedChart(difficulty: .medium, level: 50, noteCount: 638)
            let hard = SongSheetFixtures.makePlayedChart(difficulty: .hard, level: 70, noteCount: 911)
            let inserted = try SongSheetFixtures.insertSong(charts: [easy, medium, hard])
            easy.bestScore = 204310
            medium.bestScore = 187450
            try inserted.context.save()
            let session = HostedAccessibilitySession(
                of: DeleteStateCanvas(
                    prepared: SongSheetPrepared(song: inserted.song),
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
            let delete = try #require(
                frames.first { $0.identifier == "songSheetDeleteButton" }, "no Delete control"
            )
            let alertRect = viewportFrame(alert, windowFrame: session.hostingWindowFrame)
            let deleteRect = viewportFrame(delete, windowFrame: session.hostingWindowFrame)
            #expect(alertRect.maxY <= deleteRect.minY + 2, "the alert bar must sit above the Delete control")
            assertInsideViewport(frames, windowFrame: session.hostingWindowFrame, size: failedViewport)
        }
    }
}
#endif
