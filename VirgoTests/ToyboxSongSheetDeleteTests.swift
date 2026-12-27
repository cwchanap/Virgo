//
//  ToyboxSongSheetDeleteTests.swift
//  VirgoTests
//
//  The song sheet's delete flow over the real `SongsTabView` presentation
//  (VIRGO-39): the confirm and its cancel, the delete's success and failure,
//  the deleting state that blocks every close — including Escape — and a
//  gated timing check that outlives its song's deletion without crashing.
//

import SwiftUI
import SwiftData
import Testing
@testable import Virgo

#if os(macOS)
import AppKit

/// `SongsTabView` mounted with the test's own service, so the sheet's delete
/// closure is the real one: stop the clip, then `deleteLocalSong`. The songs
/// stand in for the live `@Query`: updating them after a delete re-derives
/// the screen exactly as the query would.
private final class DeleteHostModel: ObservableObject {
    @Published var songs: [Song]
    let serverSongService: ServerSongService

    init(songs: [Song], serverSongService: ServerSongService) {
        self.songs = songs
        self.serverSongService = serverSongService
    }
}

private struct DeleteSheetHost: View {
    @ObservedObject var model: DeleteHostModel
    @ObservedObject var service: AudioPlaybackService
    let onChartSelect: (Chart) -> Void
    @State private var searchText = ""

    var body: some View {
        SongsTabView(
            allSongs: model.songs,
            serverSongs: [],
            serverSongService: model.serverSongService,
            searchText: $searchText,
            audioPlaybackService: service,
            onChartSelect: onChartSelect
        )
    }
}

/// Counts `deleteLocalSong` calls and forwards to the real manager, so the
/// tests prove the delete ran exactly once while the store really changes.
@MainActor
private final class CountingStatusManager: ServerSongStatusManager {
    private(set) var deleteCalls = 0

    override func deleteLocalSong(_ song: Song, container: ModelContainer) async -> Bool {
        deleteCalls += 1
        return await super.deleteLocalSong(song, container: container)
    }
}

private struct DeleteSaveFailed: Error {}

/// What the service's save hook does: normal, throwing (failed delete), or
/// blocking on a semaphore the test releases (held delete).
private final class SaveBehavior: @unchecked Sendable {
    enum Mode {
        case normal
        case failing
        case blocking(DispatchSemaphore)
    }

    private let lock = NSLock()
    private var mode: Mode = .normal

    func set(_ newMode: Mode) {
        lock.lock()
        mode = newMode
        lock.unlock()
    }

    func perform(_ context: ModelContext) throws {
        lock.lock()
        let current = mode
        lock.unlock()
        switch current {
        case .normal:
            try context.save()
        case .failing:
            throw DeleteSaveFailed()
        case .blocking(let semaphore):
            // Capped so a test failing before its release cannot pin the
            // detached delete thread forever.
            _ = semaphore.wait(timeout: .now() + 60)
            try context.save()
        }
    }
}

/// One scored fixture song: best-score Easy, plain Medium, one saved attempt.
@MainActor
private enum DeleteFixture {
    struct Scored {
        let song: Song
        let easy: Chart
    }

    static func makeScored(withPreview: Bool = false) throws -> Scored {
        let easy = SongSheetFixtures.makePlayedChart(difficulty: .easy, level: 30, noteCount: 8)
        let medium = SongSheetFixtures.makePlayedChart(difficulty: .medium, level: 50, noteCount: 12)
        let song = SwiftUICoverageFixtures.makeSong(
            title: "Thunder Beat",
            charts: [easy, medium],
            previewFilePath: withPreview ? "/tmp/clip.m4a" : nil
        )
        let context = TestContainer.shared.context
        context.insert(song)
        song.charts.forEach { context.insert($0) }
        easy.bestScore = 204310
        context.insert(makeAttempt(speed: 0.75, chart: easy))
        try context.save()
        return Scored(song: song, easy: easy)
    }

    static func makeAttempt(speed: Double, chart: Chart) -> ScoreRecord {
        ScoreRecord(
            score: 1500, maxCombo: 12, accuracy: 90, speedMultiplier: speed,
            playedAt: Date(), chart: chart
        )
    }
}

/// The sheet opened from the grid card, with everything needed to drive it.
@MainActor
private struct OpenedSheet {
    let window: NSWindow
    let hostingView: NSView
    let sheet: NSWindow
    let sheetHostingView: NSView
    /// The host model (nil for a bare canvas mount) — its `songs` stand in
    /// for the live `@Query`.
    let model: DeleteHostModel?

    var isPresented: Bool { window.attachedSheet === sheet }
}

// MARK: - Harness

@MainActor
private func waitUntil(_ condition: @escaping () -> Bool, timeout: TimeInterval = 3) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    var done = condition()
    while !done, Date() < deadline {
        await Task.yield()
        RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        done = condition()
    }
    return done
}

@MainActor
private func sheetFrames(of window: NSWindow) -> [HostedAccessibilityElementFrameInfo] {
    guard let view = window.contentView else { return [] }
    return hostedAccessibilityFrames(in: window, hostingView: view)
}

@MainActor
private func waitUntilSheet(
    _ condition: @escaping ([HostedAccessibilityElementFrameInfo]) -> Bool,
    window: NSWindow
) async -> [HostedAccessibilityElementFrameInfo] {
    let deadline = Date().addingTimeInterval(3)
    var frames = sheetFrames(of: window)
    while !condition(frames), Date() < deadline {
        await Task.yield()
        RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        frames = sheetFrames(of: window)
    }
    return frames
}

@MainActor
private func makeService(
    manager: CountingStatusManager,
    behavior: SaveBehavior
) -> ServerSongService {
    let service = ServerSongService(
        statusManager: manager,
        saveModelContext: { try behavior.perform($0) }
    )
    service.setModelContext(TestContainer.shared.context)
    return service
}

@MainActor
private func openSheet(
    songs: [Song],
    service: ServerSongService,
    viewport: CGSize,
    onChartSelect: @escaping (Chart) -> Void = { _ in }
) async throws -> OpenedSheet {
    let model = DeleteHostModel(songs: songs, serverSongService: service)
    let audio = AudioPlaybackService(startPlayback: { _ in false })
    let host = DeleteSheetHost(model: model, service: audio, onChartSelect: onChartSelect)
    let (window, hostingView) = SongSheetHostedSupport.mount(host, viewport: viewport)
    let cardID = SongCard.cardPlayButtonID(for: songs[0])
    let frames = SongSheetHostedSupport.waitFor(window: window, hostingView: hostingView) {
        $0.contains { $0.identifier == cardID }
    }
    let open = try #require(frames.first { $0.identifier == cardID }, "no card open control")
    SongSheetHostedSupport.click(open.frame, in: window, viewport: viewport)
    let deadline = Date().addingTimeInterval(3)
    var sheet: NSWindow?
    while sheet == nil, Date() < deadline {
        sheet = window.attachedSheet
        if sheet == nil { await Task.yield() }
    }
    let presented = try #require(sheet, "the song sheet did not present")
    let sheetHostingView = try #require(presented.contentView, "sheet has no content view")
    return OpenedSheet(
        window: window, hostingView: hostingView, sheet: presented,
        sheetHostingView: sheetHostingView, model: model
    )
}

/// Taps "Delete song…" until the confirm presents — after a failed delete
/// the alert bar shifts the layout and the sheet may be mid-transition, so
/// each attempt walks fresh frames and falls back from the accessibility
/// press to a coordinate click.
@MainActor
private func tapDeleteSong(_ opened: OpenedSheet) async throws -> NSWindow {
    let deadline = Date().addingTimeInterval(3)
    while opened.sheet.attachedSheet == nil, Date() < deadline {
        if sheetFrames(of: opened.sheet).contains(where: {
            $0.identifier == "songSheetDeleteButton"
        }) {
            let ax = pressLabeledElement(roots: [opened.sheet], targetLabel: "Delete song…")
            if !ax.accepted, let button = sheetFrames(of: opened.sheet).first(where: {
                $0.identifier == "songSheetDeleteButton"
            }) {
                SongSheetHostedSupport.click(
                    button.frame, in: opened.sheet, viewport: opened.sheetHostingView.frame.size
                )
            }
        }
        await Task.yield()
        RunLoop.current.run(until: Date().addingTimeInterval(0.02))
    }
    return try #require(opened.sheet.attachedSheet, "the confirm did not present")
}

@MainActor
private func pressInWindow(_ label: String, in window: NSWindow, timeout: TimeInterval = 2) -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    var accepted = false
    repeat {
        RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        accepted = pressLabeledElement(roots: [window], targetLabel: label).accepted
    } while !accepted && Date() < deadline
    return accepted
}

@MainActor
private func confirmDelete(_ confirm: NSWindow) throws {
    try #require(pressInWindow("Delete", in: confirm), "confirm Delete refused")
}

/// Sends the macOS Escape (cancel) command into the sheet's responder chain —
/// the entry point a physical Escape reaches first.
@MainActor
private func sendEscape(to window: NSWindow) {
    window.firstResponder?.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
}

/// Fresh-context store counts — a background-context delete is only visible
/// to a new read.
@MainActor
private struct StoreCounts {
    let songs: Int, charts: Int, attempts: Int
}

@MainActor
private func storeCounts() throws -> StoreCounts {
    let fresh = ModelContext(TestContainer.shared.container)
    return StoreCounts(
        songs: try fresh.fetchCount(FetchDescriptor<Song>()),
        charts: try fresh.fetchCount(FetchDescriptor<Chart>()),
        attempts: try fresh.fetchCount(FetchDescriptor<ScoreRecord>())
    )
}

// MARK: - Tests

@Suite("Toybox song sheet delete", .serialized)
@MainActor
struct ToyboxSongSheetDeleteTests {
    private let gridViewport = CGSize(width: 1000, height: 700)
    private let canvasViewport = CGSize(width: 760, height: 900)

    static let confirmMessage =
        "This removes the song’s charts and audio from this device and permanently deletes its scores."

    private func tearDown(_ window: NSWindow) {
        window.attachedSheet?.orderOut(nil)
        window.orderOut(nil)
    }

    /// Waits until the sheet's rows have resolved before a delete runs.
    private func waitForRowsResolved(_ opened: OpenedSheet) async {
        await SongSheetHostedSupport.waitForAsync(window: opened.sheet, hostingView: opened.sheetHostingView) {
            $0.first { $0.label == "Play Easy" }?.isEnabled == true
        }
    }

    private func alertTitle(for song: Song) -> String {
        "Couldn’t delete \(song.title)."
    }

    @Test("the confirm names the cost exactly and Cancel never deletes")
    func confirmNamesTheCostAndCancelNeverDeletes() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try DeleteFixture.makeScored()
            let service = makeService(manager: CountingStatusManager(), behavior: SaveBehavior())
            let opened = try await openSheet(songs: [fixture.song], service: service, viewport: gridViewport)
            defer { tearDown(opened.window) }

            let confirm = try await tapDeleteSong(opened)
            let confirmView = try #require(confirm.contentView, "confirm has no content view")
            let frames = SongSheetHostedSupport.waitFor(window: confirm, hostingView: confirmView) {
                $0.contains { $0.label == "Delete Thunder Beat?" }
                    && $0.contains { $0.label == Self.confirmMessage }
                    && $0.contains { $0.identifier == "songSheetDeleteConfirmButton" }
                    && $0.contains { $0.identifier == "songSheetDeleteCancelButton" }
            }
            #expect(frames.contains { $0.label == "Delete Thunder Beat?" })
            #expect(frames.contains { $0.label == Self.confirmMessage })

            #expect(pressInWindow("Cancel", in: confirm))
            #expect(await waitUntil { opened.sheet.attachedSheet == nil }, "the confirm did not dismiss")
            let sheet = await waitUntilSheet(
                { $0.contains { $0.identifier == "songSheetDeleteButton" } }, window: opened.sheet
            )
            #expect(sheet.contains { $0.identifier == "songSheetCloseButton" })

            let counts = try storeCounts()
            #expect(counts.songs == 1 && counts.charts == 2 && counts.attempts == 1)
            #expect(fixture.easy.bestScore == 204310)
        }
    }

    @Test("delete succeeds: one call, the sheet closes, the store empties, first-run shows")
    func deleteSucceedsAndLeavesFirstRun() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try DeleteFixture.makeScored()
            let manager = CountingStatusManager()
            let service = makeService(manager: manager, behavior: SaveBehavior())
            var selected: [Chart] = []
            let opened = try await openSheet(
                songs: [fixture.song], service: service, viewport: gridViewport,
                onChartSelect: { selected.append($0) }
            )
            defer { tearDown(opened.window) }
            await waitForRowsResolved(opened)

            try confirmDelete(await tapDeleteSong(opened))
            #expect(await waitUntil { !opened.isPresented }, "the sheet did not close")
            let counts = try storeCounts()
            #expect(counts.songs == 0 && counts.charts == 0)
            #expect(manager.deleteCalls == 1)
            #expect(selected.isEmpty)

            // The live query equivalent: the song is gone from the list, so
            // the existing empty-state logic ends on the first-run screen.
            opened.model?.songs = []
            let base = await waitUntilSheet(
                { $0.contains { $0.label == "No songs yet" } }, window: opened.window
            )
            #expect(base.contains { $0.label == "No songs yet" })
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
            let others = await SongSheetFixtures.preloadedLoaders(for: [fixture.easy, fixture.medium, fixture.expert])
            let gatedLoader = ChartPracticeStateLoader(wait: { await gate.wait() })
            let override: (Chart) -> ChartPracticeStateLoader? = { chart in
                chart.persistentModelID == fixture.hard.persistentModelID
                    ? gatedLoader
                    : others[chart.persistentModelID]
            }
            let log = SongSheetFixtures.HitLog()
            let canvas = ToyboxSheetChrome(style: .floating, isCompactWidth: false) {
                SongSheet(
                    prepared: fixture.prepared,
                    previewState: .idle,
                    style: .floating,
                    isCompactWidth: false,
                    onPlay: { log.played.append($0) },
                    onPreviewTap: {},
                    onClose: { log.closes += 1 },
                    onDelete: { await service.deleteLocalSong(fixture.song) },
                    rowLoaderOverride: override
                )
            }
            .toyboxSurface()
            let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: canvasViewport)
            defer { window.orderOut(nil) }
            _ = SongSheetHostedSupport.waitForSheetReady(window: window, hostingView: hostingView)

            let opened = OpenedSheet(
                window: window, hostingView: hostingView, sheet: window,
                sheetHostingView: try #require(hostingView), model: nil
            )
            try confirmDelete(await tapDeleteSong(opened))
            #expect(await waitUntil { manager.deleteCalls == 1 }, "the delete did not complete")
            let during = sheetFrames(of: window)
            #expect(during.contains { $0.label == "Thunder Beat: choose difficulty" })
            #expect(during.contains { $0.label == "Play Hard" }, "the gated row vanished mid-wait")

            // The waiting resolver wakes on a deleted chart: it must skip.
            gate.open()
            for _ in 0..<10 {
                await Task.yield()
                RunLoop.current.run(until: Date().addingTimeInterval(0.01))
            }
            let after = sheetFrames(of: window)
            #expect(after.contains { $0.label == "Thunder Beat: choose difficulty" })
            #expect(after.contains { $0.label == "Play Hard" }, "the gated row crashed after the gate")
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
            let failed = await waitUntilSheet({ $0.contains { $0.label == title } }, window: opened.sheet)
            #expect(failed.contains { $0.label == "The song is still here. Try again." })
            #expect(opened.isPresented, "the sheet closed on a failed delete")
            #expect(try storeCounts().songs == 1)
            // The service's legacy failure notice (removed in 4b): exactly
            // one, from the service — the sheet's own failure adds none.
            #expect(service.notices.count == 1)
            #expect(service.notices.first?.message == "Try deleting it again from Scores.")

            let semaphore = DispatchSemaphore(value: 0)
            behavior.set(.blocking(semaphore))
            try confirmDelete(await tapDeleteSong(opened))
            let deleting = await waitUntilSheet(
                { $0.contains { $0.label == "Deleting…" } }, window: opened.sheet
            )
            #expect(deleting.contains { $0.label == "Deleting…" })
            #expect(!deleting.contains { $0.label == title }, "the alert outlived the second delete")
            #expect(!deleting.contains { $0.label == "The song is still here. Try again." })

            semaphore.signal()
            #expect(await waitUntil { !opened.isPresented }, "the second delete did not close the sheet")
            #expect(try storeCounts().songs == 0)
            #expect(manager.deleteCalls == 2)
        }
    }

    @Test("while deleting every control is inert, exactly one delete runs, the button reads Deleting…")
    func deletingMakesEverythingInert() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let fixture = try DeleteFixture.makeScored(withPreview: true)
            let behavior = SaveBehavior()
            let manager = CountingStatusManager(saveContext: { try behavior.perform($0) })
            let service = makeService(manager: manager, behavior: behavior)
            var selected: [Chart] = []
            let opened = try await openSheet(
                songs: [fixture.song], service: service, viewport: gridViewport,
                onChartSelect: { selected.append($0) }
            )
            defer { tearDown(opened.window) }
            await waitForRowsResolved(opened)

            let semaphore = DispatchSemaphore(value: 0)
            behavior.set(.blocking(semaphore))
            try confirmDelete(await tapDeleteSong(opened))
            let deleting = await waitUntilSheet(
                { $0.contains { $0.label == "Deleting…" } }, window: opened.sheet
            )
            #expect(deleting.contains { $0.label == "Deleting…" })
            #expect(!deleting.contains { $0.identifier == "songSheetDeleteButton" })
            try await assertAllInert(deleting, opened: opened, selected: selected, manager: manager)

            semaphore.signal()
            #expect(await waitUntil { !opened.isPresented })
            #expect(manager.deleteCalls == 1)
        }
    }

    private func assertAllInert(
        _ frames: [HostedAccessibilityElementFrameInfo],
        opened: OpenedSheet,
        selected: [Chart],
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
        }
        // Pressing Close does nothing: the sheet keeps its deleting state.
        if let close = frames.first(where: { $0.identifier == "songSheetCloseButton" }) {
            SongSheetHostedSupport.click(
                close.frame, in: opened.sheet, viewport: opened.sheetHostingView.frame.size
            )
        }
        #expect(await waitUntil({ opened.isPresented }, timeout: 1), "the sheet closed while deleting")
        #expect(
            !pressLabeledElement(roots: [opened.sheet], targetLabel: "Play Easy").accepted,
            "a disabled Play accepted an accessibility press"
        )
        #expect(selected.isEmpty)
        #expect(manager.deleteCalls == 1)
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
            try confirmDelete(await tapDeleteSong(opened))
            #expect(
                await waitUntilSheet({ $0.contains { $0.label == "Deleting…" } }, window: opened.sheet)
                    .contains { $0.label == "Deleting…" }
            )

            sendEscape(to: opened.sheet)
            #expect(await waitUntil({ opened.isPresented }, timeout: 1), "Escape closed the sheet while deleting")
            #expect(manager.deleteCalls == 1)

            semaphore.signal()
            #expect(await waitUntil { !opened.isPresented })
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
                await waitUntilSheet(
                    { $0.contains { $0.label == alertTitle(for: fixture.song) } }, window: opened.sheet
                )
                .contains { $0.label == alertTitle(for: fixture.song) }
            )

            sendEscape(to: opened.sheet)
            #expect(await waitUntil({ !opened.isPresented }), "Escape did not close the failed sheet")
            #expect(try storeCounts().songs == 1)
        }
    }
}
#endif
