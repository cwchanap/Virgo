//
//  ToyboxSongSheetDeleteTests.swift
//  VirgoTests
//
//  The song sheet's delete flow over the real `SongsTabView` presentation
//  (VIRGO-39): the confirm and its cancel, the delete's success and failure,
//  the deleting state that blocks every close — including Escape — and a
//  gated timing check that outlives its song's deletion without crashing.
//  The mount/store harness lives in `ToyboxSongSheetDeleteHarness.swift`.
//

import AVFoundation
import SwiftUI
import SwiftData
import Testing
@testable import Virgo

#if os(macOS)
import AppKit

/// Reference-type outcome probe: the sheet's closures mutate it, so the
/// inert-control presses are observed through live state, not a stale copy.
/// Every access stays on the main thread; `@unchecked Sendable` only lets the
/// playback closure capture it.
private final class InertProbe: @unchecked Sendable {
    var played: [Chart] = []
    var previewStarts = 0
}

/// Marks the parked `load(chart:)`'s RESUMPTION: the flag is set inside the
/// injected `wait` closure immediately after the gate's await returns — code
/// there runs exactly when `load` resumes from its suspension point, before
/// its post-wait existence check. Everything after the wait is synchronous,
/// so once the marker is up, only that check and the return remain.
private final class ResumptionMarker: @unchecked Sendable {
    var resumed = false
}

private let confirmMessage =
    "This removes the song’s charts and audio from this device and permanently deletes its scores."

/// Bounded wait for the sheet's dismissal — the shared closing assertion.
@MainActor
private func waitUntilSheetDismissed(_ opened: OpenedSheet, timeout: TimeInterval = 3) async -> Bool {
    await SongSheetHostedSupport.waitUntil({ !opened.isPresented }, timeout: timeout)
}

private func tearDown(_ window: NSWindow) {
    window.attachedSheet?.orderOut(nil)
    window.orderOut(nil)
}

/// Waits until the sheet's rows have resolved before a delete runs.
@MainActor
private func waitForRowsResolved(_ opened: OpenedSheet) async {
    await SongSheetHostedSupport.waitForAsync(window: opened.sheet, hostingView: opened.sheetHostingView) {
        $0.first { $0.label == "Play Easy" }?.isEnabled == true
    }
}

private func alertTitle(for song: Song) -> String {
    "Couldn’t delete \(song.title)."
}

/// Post-gate assertions for the parked row: the sheet still renders from the
/// copied values (no crash), and the row's loader never resolved — an
/// unresolved row keeps Play disabled and grows no reason chip beyond the
/// Expert's own.
@MainActor
private func assertSheetIntactAndRowUnresolved(_ frames: [HostedAccessibilityElementFrameInfo]) {
    #expect(frames.contains { $0.label == "Thunder Beat: choose difficulty" })
    #expect(frames.contains { $0.label == "Play Hard" }, "the gated row crashed after the gate")
    #expect(frames.first { $0.label == "Play Hard" }?.isEnabled == false, "the gated row resolved")
    #expect(
        frames.filter { $0.label == SongSheetFixtures.unplayableExplanation }.count == 1,
        "the gated row grew a reason chip"
    )
}

/// One mounted delete-state canvas: its window, hosting view and the
/// opened-sheet record over the canvas window (the sheet's own close logic
/// observable through `log.closes`).
@MainActor
private struct MountedDeleteCanvas {
    let window: NSWindow
    let hostingView: NSView
    let opened: OpenedSheet
}

@MainActor
private func mountCanvasSheet(
    prepared: SongSheetPrepared,
    service: ServerSongService,
    song: Song,
    onCloseLog log: SongSheetFixtures.HitLog,
    rowLoaderOverride: ((Chart) -> ChartPracticeStateLoader?)? = nil
) -> MountedDeleteCanvas {
    let canvas = ToyboxSheetChrome(isCompactWidth: false) {
        SongSheet(
            prepared: prepared,
            previewState: .idle,
            isCompactWidth: false,
            onPlay: { log.played.append($0) },
            onScores: { log.scores.append($0) },
            onPreviewTap: {},
            onClose: { log.closes += 1 },
            onDelete: { await service.deleteLocalSong(song) },
            rowLoaderOverride: rowLoaderOverride
        )
    }
    .toyboxSurface()
    let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: CGSize(width: 760, height: 900))
    let opened = OpenedSheet(
        window: window, hostingView: hostingView, sheet: window, sheetHostingView: hostingView
    )
    return MountedDeleteCanvas(window: window, hostingView: hostingView, opened: opened)
}

/// Precondition: every control reads disabled. Then Close, Play, the
/// preview ring and the trophy control are all pressed while the delete is
/// held, and the live probes prove none of them acted.
@MainActor
private func assertAllInert(
    _ frames: [HostedAccessibilityElementFrameInfo],
    opened: OpenedSheet,
    probe: InertProbe,
    audio: AudioPlaybackService,
    manager: CountingStatusManager
) async throws {
    let inert = [
        "Close Thunder Beat",
        "Play Easy",
        "Best score 204,310. Show scores for Easy.",
        "Preview Thunder Beat"
    ]
    for label in inert {
        let element = try #require(frames.first { $0.label == label }, "missing \(label)")
        #expect(element.isEnabled == false, "\(label) stayed enabled while deleting")
        #expect(
            !pressLabeledElement(roots: [opened.sheet], targetLabel: label).accepted,
            "\(label) accepted an accessibility press while deleting"
        )
    }
    // Coordinate clicks land on the disabled Close and ring: both swallowed.
    for match in [inert[0], inert[3]] {
        if let element = frames.first(where: { $0.label == match }) {
            SongSheetHostedSupport.click(
                element.frame, in: opened.sheet, viewport: opened.sheetHostingView.frame.size
            )
        }
    }
    // Pump the attempts through while the gate is still held — none of
    // them may act.
    let closedWhileHeld = await waitUntilSheetDismissed(opened, timeout: 0.75)
    #expect(!closedWhileHeld, "the sheet closed while deleting")
    #expect(
        sheetFrames(of: opened.sheet).contains { $0.label == "Preview Thunder Beat" },
        "the pressed ring left the idle preview state"
    )
    #expect(opened.sheet.attachedSheet == nil, "the pressed trophy control opened scores")
    #expect(!audio.isPlaying, "the pressed ring started the clip")
    #expect(probe.played.isEmpty, "a pressed Play acted")
    #expect(probe.previewStarts == 0, "a pressed ring reached playback")
    #expect(manager.deleteCalls == 1)
}

@Suite("Toybox song sheet delete", .serialized)
@MainActor
struct ToyboxSongSheetDeleteTests {
    private let gridViewport = CGSize(width: 1000, height: 700)

    @Test("the confirm names the cost exactly and Cancel never deletes")
    func confirmNamesTheCostAndCancelNeverDeletes() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try DeleteFixture.makeScored()
            let manager = CountingStatusManager()
            let service = makeService(manager: manager, behavior: SaveBehavior())
            let opened = try await openSheet(songs: [fixture.song], service: service, viewport: gridViewport)
            defer { tearDown(opened.window) }

            let confirm = try await tapDeleteSong(opened)
            let confirmView = try #require(confirm.contentView, "confirm has no content view")
            let frames = SongSheetHostedSupport.waitFor(window: confirm, hostingView: confirmView) {
                $0.contains { $0.label == "Delete Thunder Beat?" }
                    && $0.contains { $0.label == confirmMessage }
                    && $0.contains { $0.identifier == "songSheetDeleteConfirmButton" }
                    && $0.contains { $0.identifier == "songSheetDeleteCancelButton" }
            }
            #expect(frames.contains { $0.label == "Delete Thunder Beat?" })
            #expect(frames.contains { $0.label == confirmMessage })

            #expect(pressInWindow("Cancel", in: confirm))
            #expect(
                await SongSheetHostedSupport.waitUntil { opened.sheet.attachedSheet == nil },
                "the confirm did not dismiss"
            )
            let sheet = await SongSheetHostedSupport.waitUntilSheetFrames(
                { $0.contains { $0.identifier == "songSheetDeleteButton" } },
                window: opened.sheet, hostingView: opened.sheetHostingView
            )
            #expect(sheet.contains { $0.identifier == "songSheetCloseButton" })

            let counts = try storeCounts()
            #expect(counts.songs == 1 && counts.charts == 2 && counts.attempts == 1)
            #expect(fixture.easy.bestScore == 204310)
            #expect(manager.deleteCalls == 0, "Cancel ran a delete")

            // Positive control: the counting manager is wired to the real
            // delete — a later real confirm counts exactly one and empties
            // the store.
            try confirmDelete(await tapDeleteSong(opened))
            #expect(await waitUntilSheetDismissed(opened), "the sheet did not close")
            #expect(manager.deleteCalls == 1)
            #expect(try storeCounts().songs == 0)
        }
    }

    @Test("delete succeeds: the store empties and the live query ends on the first-run screen")
    func deleteSucceedsAndLeavesFirstRun() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            // The production mount: `ContentView` feeds `SongsTabView` from
            // its live `@Query` over the in-memory container (the existing
            // `ServerCatalogScreenTests` pattern) — no stand-in song array.
            let app = ContentView()
                .modelContainer(TestContainer.shared.container)
                .environmentObject(MetronomeEngine(audioDriver: RecordingAudioDriver()))
                .environmentObject(PracticeSettingsService())
            let session = HostedAccessibilitySession(of: app, viewport: gridViewport)
            defer { session.close() }

            // The startup seeds the bundled DTX fixture once; let that
            // settle, then clear the store so the delete below ends on an
            // EMPTY list (the store, not the host's array, is edited).
            let context = TestContainer.shared.context
            #expect(
                await SongSheetHostedSupport.waitUntil {
                    ((try? context.fetchCount(FetchDescriptor<Song>())) ?? 0) > 0
                },
                "the startup seed never landed"
            )
            for song in try context.fetch(FetchDescriptor<Song>()) { context.delete(song) }
            try context.save()

            let fixture = try DeleteFixture.makeScored()
            let cardID = SongCard.cardPlayButtonID(for: fixture.song)
            let deadline = Date().addingTimeInterval(5)
            while !session.frames().contains(where: { $0.identifier == cardID }), Date() < deadline {
                await Task.yield()
                RunLoop.current.run(until: Date().addingTimeInterval(0.02))
            }
            try #require(session.frames().contains { $0.identifier == cardID }, "the card never appeared")
            #expect(session.press(targetLabel: "Play \(fixture.song.title)").accepted, "no card open control")

            #expect(session.pressInPresentedSheet(targetLabel: "Delete song…").accepted, "no Delete song… control")
            #expect(session.pressInPresentedSheet(targetLabel: "Delete").accepted, "no confirm Delete")
            #expect(await session.waitUntilSheetsDismissed(), "the sheet did not close after the delete")
            // The real delete leaves NO orphans: a fresh fetch finds zero
            // songs and zero charts of the deleted song.
            #expect(
                await waitUntilStoreEmptyOfSongAndCharts(),
                "the store never emptied of the song and its charts"
            )

            // The live @Query re-derives the screen with no manual array
            // edit: the existing empty-state logic ends on the first run.
            let deadline2 = Date().addingTimeInterval(3)
            while !session.labels().labels.contains("No songs yet"), Date() < deadline2 {
                await Task.yield()
                RunLoop.current.run(until: Date().addingTimeInterval(0.02))
            }
            #expect(session.labels().labels.contains("No songs yet"), "the first-run screen never appeared")
        }
    }

    @Test("a delete succeeding while a row's timing check still waits does not crash it")
    func deleteWhileRowTimingCheckStillWaitsDoesNotCrash() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try SongSheetFixtures.makeStandardFixture()
            let manager = CountingStatusManager()
            let service = makeService(manager: manager, behavior: SaveBehavior())
            let gate = SongSheetFixtures.Gate()
            // Every path out of this test opens the gate: a parked waiter
            // must never outlive it (checked-continuation misuse).
            defer { gate.open() }
            let resumption = ResumptionMarker()
            let others = await SongSheetFixtures.preloadedLoaders(for: [fixture.easy, fixture.medium, fixture.expert])
            // The marker is set INSIDE the injected wait closure, right
            // after the gate's await returns — exactly when the parked load
            // resumes.
            let gatedLoader = ChartPracticeStateLoader(wait: {
                await gate.wait()
                resumption.resumed = true
            })
            let override: (Chart) -> ChartPracticeStateLoader? = { chart in
                chart.persistentModelID == fixture.hard.persistentModelID
                    ? gatedLoader
                    : others[chart.persistentModelID]
            }
            let log = SongSheetFixtures.HitLog()
            let mounted = mountCanvasSheet(
                prepared: fixture.prepared,
                service: service,
                song: fixture.song,
                onCloseLog: log,
                rowLoaderOverride: override
            )
            let window = mounted.window
            defer { window.orderOut(nil) }
            _ = SongSheetHostedSupport.waitForSheetReady(window: window, hostingView: mounted.hostingView)
            let opened = mounted.opened

            // Precondition: the gated row is parked in its timing check.
            #expect(await SongSheetHostedSupport.waitUntil { gate.isParked }, "the gated row's loader never parked")
            #expect(sheetFrames(of: window).contains { $0.label == "Play Hard" }, "the gated row vanished mid-wait")

            try confirmDelete(await tapDeleteSong(opened))
            #expect(await SongSheetHostedSupport.waitUntil { manager.deleteCalls == 1 }, "the delete did not run")
            // The delete ran to completion: the store holds no song and no
            // charts of it — no orphans — before the gate opens.
            #expect(
                await SongSheetHostedSupport.waitUntil({ manager.deleteCompletions == 1 }, timeout: 10),
                "the delete did not finish"
            )
            let countsAfterDelete = try storeCounts()
            #expect(
                countsAfterDelete.songs == 0 && countsAfterDelete.charts == 0,
                "the store never emptied of the song and its charts"
            )
            let during = sheetFrames(of: window)
            #expect(during.contains { $0.label == "Thunder Beat: choose difficulty" })
            #expect(during.contains { $0.label == "Play Hard" }, "the gated row vanished mid-wait")

            // The waiting row wakes on a deleted chart: its post-wait check
            // must skip. The marker lives inside the wait closure, so this
            // poll is bounded on the ROW's own resumption — reaching it
            // proves the suspension point executed without trapping.
            gate.open()
            #expect(await SongSheetHostedSupport.waitUntil { resumption.resumed }, "the parked load never resumed")
            // Past the marker `load` only runs its post-wait existence check
            // and returns synchronously — pump one bounded turn so that tail
            // has run before the assertions below.
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            let after = sheetFrames(of: window)
            assertSheetIntactAndRowUnresolved(after)
        }
    }

    @Test("delete fails: alert bar above the button, no sheet notice; a held second try succeeds")
    func deleteFailureThenHeldSecondTrySucceeds() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try DeleteFixture.makeScored()
            let behavior = SaveBehavior()
            let manager = CountingStatusManager(saveContext: { try behavior.perform($0) })
            let service = makeService(manager: manager, behavior: behavior)
            let opened = try await openSheet(songs: [fixture.song], service: service, viewport: gridViewport)
            defer { tearDown(opened.window) }

            behavior.set(.failing)
            try confirmDelete(await tapDeleteSong(opened))
            let title = alertTitle(for: fixture.song)
            let failed = await SongSheetHostedSupport.waitUntilSheetFrames(
                { $0.contains { $0.label == title } },
                window: opened.sheet, hostingView: opened.sheetHostingView
            )
            #expect(failed.contains { $0.label == "The song is still here. Try again." })
            #expect(opened.isPresented, "the sheet closed on a failed delete")
            #expect(try storeCounts().songs == 1)
            #expect(service.notices.isEmpty, "no notice is added above the lists")

            let semaphore = DispatchSemaphore(value: 0)
            behavior.set(.blocking(semaphore))
            defer { semaphore.signal() }
            try confirmDelete(await tapDeleteSong(opened))
            let deleting = await SongSheetHostedSupport.waitUntilSheetFrames(
                { $0.contains { $0.label == "Deleting…" } },
                window: opened.sheet, hostingView: opened.sheetHostingView
            )
            #expect(deleting.contains { $0.label == "Deleting…" })
            #expect(!deleting.contains { $0.label == title }, "the alert outlived the second delete")
            #expect(!deleting.contains { $0.label == "The song is still here. Try again." })

            semaphore.signal()
            #expect(await waitUntilSheetDismissed(opened), "the second delete did not close the sheet")
            #expect(try storeCounts().songs == 0)
            #expect(manager.deleteCalls == 2)
        }
    }

    @Test("while deleting every control is inert, exactly one delete runs, the button reads Deleting…")
    func deletingMakesEverythingInert() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            // A loadable clip at a UNIQUE temp path the test removes itself:
            // the real delete service removes the song's preview file, so a
            // fixture path must never be a shared literal.
            let clipPath = try AudioPlaybackServiceTests().makeTemporaryWAVPath(durationSeconds: 1.0)
            defer { try? FileManager.default.removeItem(atPath: clipPath) }
            let fixture = try DeleteFixture.makeScored(previewPath: clipPath)
            let behavior = SaveBehavior()
            let manager = CountingStatusManager(saveContext: { try behavior.perform($0) })
            let service = makeService(manager: manager, behavior: behavior)
            let probe = InertProbe()
            let audio = AudioPlaybackService(
                loadPlayer: { _ in try AVAudioPlayer(contentsOf: URL(fileURLWithPath: clipPath)) },
                startPlayback: { _ in
                    probe.previewStarts += 1
                    return true
                }
            )
            let opened = try await openSheet(
                songs: [fixture.song], service: service, viewport: gridViewport,
                onChartSelect: { probe.played.append($0) },
                audio: audio
            )
            defer { tearDown(opened.window) }
            await waitForRowsResolved(opened)

            let semaphore = DispatchSemaphore(value: 0)
            behavior.set(.blocking(semaphore))
            // Released on every exit before the explicit release below: if a
            // throwing step fails while the save is held, the deferred signal
            // releases the held save so the test can unwind. Signalling does
            // not wait for the detached delete to finish. (The happy path
            // releases it explicitly first.)
            defer { semaphore.signal() }
            try confirmDelete(await tapDeleteSong(opened))
            let deleting = await SongSheetHostedSupport.waitUntilSheetFrames(
                { $0.contains { $0.label == "Deleting…" } },
                window: opened.sheet, hostingView: opened.sheetHostingView
            )
            #expect(deleting.contains { $0.label == "Deleting…" })
            #expect(!deleting.contains { $0.identifier == "songSheetDeleteButton" })
            try await assertAllInert(deleting, opened: opened, probe: probe, audio: audio, manager: manager)

            semaphore.signal()
            #expect(await waitUntilSheetDismissed(opened))
            #expect(manager.deleteCalls == 1)
            #expect(probe.played.isEmpty)
            #expect(probe.previewStarts == 0)
        }
    }

    @Test("Escape does not close the sheet while it deletes")
    func escapeIsBlockedWhileDeleting() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try DeleteFixture.makeScored()
            let behavior = SaveBehavior()
            let manager = CountingStatusManager(saveContext: { try behavior.perform($0) })
            let service = makeService(manager: manager, behavior: behavior)
            let opened = try await openSheet(songs: [fixture.song], service: service, viewport: gridViewport)
            defer { tearDown(opened.window) }

            let semaphore = DispatchSemaphore(value: 0)
            behavior.set(.blocking(semaphore))
            defer { semaphore.signal() }
            try confirmDelete(await tapDeleteSong(opened))
            #expect(
                await SongSheetHostedSupport.waitUntilSheetFrames(
                    { $0.contains { $0.label == "Deleting…" } },
                    window: opened.sheet, hostingView: opened.sheetHostingView
                )
                .contains { $0.label == "Deleting…" }
            )

            sendEscape(to: opened.sheet)
            // Pump until the attempt has been processed: still presented
            // while the gate is held.
            let closedWhileHeld = await waitUntilSheetDismissed(opened, timeout: 0.75)
            #expect(!closedWhileHeld, "Escape closed the sheet while deleting")
            #expect(manager.deleteCalls == 1)

            // Positive control: releasing the gate closes the sheet — the
            // same observation provably detects a real dismissal.
            semaphore.signal()
            #expect(await waitUntilSheetDismissed(opened), "the sheet did not close after the gate opened")
        }
    }

    @Test("after a failed delete, Escape closes the sheet")
    func escapeClosesAfterAFailedDelete() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try DeleteFixture.makeScored()
            let behavior = SaveBehavior()
            let manager = CountingStatusManager(saveContext: { try behavior.perform($0) })
            let service = makeService(manager: manager, behavior: behavior)
            let opened = try await openSheet(songs: [fixture.song], service: service, viewport: gridViewport)
            defer { tearDown(opened.window) }

            behavior.set(.failing)
            try confirmDelete(await tapDeleteSong(opened))
            #expect(
                await SongSheetHostedSupport.waitUntilSheetFrames(
                    { $0.contains { $0.label == alertTitle(for: fixture.song) } },
                    window: opened.sheet, hostingView: opened.sheetHostingView
                )
                .contains { $0.label == alertTitle(for: fixture.song) }
            )

            sendEscape(to: opened.sheet)
            #expect(await waitUntilSheetDismissed(opened), "Escape did not close the failed sheet")
            #expect(try storeCounts().songs == 1)
        }
    }

    /// Escape with the confirm open: the confirm's own Cancel semantics take
    /// the key (`.cancelAction`, consumed here by the key-equivalent walk —
    /// the path a physical Escape takes in the key window), the confirm
    /// alone dismisses, and the sheet's close logic never runs — so no close
    /// and no delete happen. Content level is where the sheet can prove it:
    /// the headless real-sheet stack drops both windows on the confirm's
    /// system dismissal whatever the app code does (no window is key here),
    /// so the window-attachment claim is not observable in this harness.
    @Test("Escape with the confirm open closes only the confirm, and no delete runs")
    func escapeWithConfirmOpenClosesOnlyTheConfirm() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try SongSheetFixtures.makeStandardFixture()
            let manager = CountingStatusManager()
            let service = makeService(manager: manager, behavior: SaveBehavior())
            let log = SongSheetFixtures.HitLog()
            let mounted = mountCanvasSheet(
                prepared: fixture.prepared,
                service: service,
                song: fixture.song,
                onCloseLog: log
            )
            let window = mounted.window
            defer { window.orderOut(nil) }
            _ = SongSheetHostedSupport.waitForSheetReady(window: window, hostingView: mounted.hostingView)
            let opened = mounted.opened

            let confirm = try await tapDeleteSong(opened)
            try sendEscapeKey(to: confirm)
            #expect(
                await SongSheetHostedSupport.waitUntil { opened.sheet.attachedSheet == nil },
                "the confirm did not dismiss"
            )

            // The confirm took the whole Escape: the sheet's close path and
            // the delete never run, and the sheet keeps rendering.
            #expect(log.closes == 0, "the Escape ran the song sheet's close path")
            #expect(manager.deleteCalls == 0, "Escape with the confirm open ran a delete")
            #expect(try storeCounts().songs == 1)
            let sheet = await SongSheetHostedSupport.waitUntilSheetFrames(
                { $0.contains { $0.identifier == "songSheetDeleteButton" } },
                window: opened.sheet, hostingView: opened.sheetHostingView
            )
            #expect(sheet.contains { $0.identifier == "songSheetCloseButton" }, "the song sheet stopped rendering")
        }
    }
}
#endif
