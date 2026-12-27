//
//  ToyboxSongSheetDeleteHarness.swift
//  VirgoTests
//
//  The hosted harness behind the song sheet's delete-flow suite (VIRGO-39):
//  `SongsTabView` mounted with the test's own service so the sheet's delete
//  closure is the real one, the counting/blocking store behaviors, the scored
//  fixture, and the bounded polling helpers. Split out of the suite file for
//  SwiftLint's 600-line file limit.
//

import SwiftUI
import SwiftData
import Testing
@testable import Virgo

#if os(macOS)
import AppKit

/// The Songs screen the delete suite mounts: the test's songs and its own
/// audio service, reporting chart selection back to the test.
struct DeleteSheetHost: View {
    let songs: [Song]
    let serverSongService: ServerSongService
    let audioPlaybackService: AudioPlaybackService
    let onChartSelect: (Chart) -> Void
    @State private var searchText = ""

    var body: some View {
        SongsTabView(
            allSongs: songs,
            serverSongs: [],
            serverSongService: serverSongService,
            searchText: $searchText,
            audioPlaybackService: audioPlaybackService,
            onChartSelect: onChartSelect
        )
    }
}

/// Counts `deleteLocalSong` calls and forwards to the real manager, so the
/// tests prove the delete ran exactly once while the store really changes.
@MainActor
final class CountingStatusManager: ServerSongStatusManager {
    private(set) var deleteCalls = 0

    override func deleteLocalSong(_ song: Song, container: ModelContainer) async -> Bool {
        deleteCalls += 1
        return await super.deleteLocalSong(song, container: container)
    }
}

struct DeleteSaveFailed: Error {}

/// What the service's save hook does: normal, throwing (failed delete), or
/// blocking on a semaphore the test releases (held delete).
final class SaveBehavior: @unchecked Sendable {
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
enum DeleteFixture {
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
struct OpenedSheet {
    let window: NSWindow
    let hostingView: NSView
    let sheet: NSWindow
    let sheetHostingView: NSView

    var isPresented: Bool { window.attachedSheet === sheet }
}

// MARK: - Harness

@MainActor
func waitUntil(_ condition: @escaping () -> Bool, timeout: TimeInterval = 3) async -> Bool {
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
func sheetFrames(of window: NSWindow) -> [HostedAccessibilityElementFrameInfo] {
    guard let view = window.contentView else { return [] }
    return hostedAccessibilityFrames(in: window, hostingView: view)
}

@MainActor
func waitUntilSheet(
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
func makeService(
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
func openSheet(
    songs: [Song],
    service: ServerSongService,
    viewport: CGSize,
    onChartSelect: @escaping (Chart) -> Void = { _ in },
    audio: AudioPlaybackService? = nil
) async throws -> OpenedSheet {
    let host = DeleteSheetHost(
        songs: songs,
        serverSongService: service,
        audioPlaybackService: audio ?? AudioPlaybackService(startPlayback: { _ in false }),
        onChartSelect: onChartSelect
    )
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
        sheetHostingView: sheetHostingView
    )
}

/// Taps "Delete song…" until the confirm presents — after a failed delete
/// the alert bar shifts the layout and the sheet may be mid-transition, so
/// each attempt walks fresh frames and falls back from the accessibility
/// press to a coordinate click.
@MainActor
func tapDeleteSong(_ opened: OpenedSheet) async throws -> NSWindow {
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
func pressInWindow(_ label: String, in window: NSWindow, timeout: TimeInterval = 2) -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    var accepted = false
    repeat {
        RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        accepted = pressLabeledElement(roots: [window], targetLabel: label).accepted
    } while !accepted && Date() < deadline
    return accepted
}

@MainActor
func confirmDelete(_ confirm: NSWindow) throws {
    try #require(pressInWindow("Delete", in: confirm), "confirm Delete refused")
}

/// Sends the macOS Escape (cancel) command into the sheet's responder chain —
/// the entry point a physical Escape reaches first.
@MainActor
func sendEscape(to window: NSWindow) {
    window.firstResponder?.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
}

/// Delivers a REAL Escape key event to `window` — the physical key path
/// (keyDown → performKeyEquivalent, where the confirm's Cancel button
/// carries `.cancelAction`). `NSApp.postEvent` never lands on these
/// borderless hosted windows (see `dispatchClick`), and `sendEscape`'s
/// responder walk bypasses the key-equivalent machinery.
@MainActor
func sendEscapeKey(to window: NSWindow) throws {
    let down = try #require(NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [],
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
        context: nil, characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}",
        isARepeat: false, keyCode: 53
    ), "no Escape key event")
    // The physical Escape reaches the confirm's Cancel button through the
    // key-equivalent walk (`.keyboardShortcut(.cancelAction)`), which
    // CONSUMES the event — nothing is forwarded to the presenting sheet.
    // The plain sendEvent path cannot engage the shortcut in this headless
    // host (no window is key, and SwiftUI matches shortcuts only there),
    // so the walk is invoked directly.
    #expect(window.performKeyEquivalent(with: down), "the confirm did not consume the Escape")
    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
}

/// Bounded poll: a fresh fetch finds zero songs AND zero charts — the real
/// delete leaves no orphans behind.
@MainActor
func waitUntilStoreEmptyOfSongAndCharts(timeout: TimeInterval = 3) async -> Bool {
    await waitUntil {
        (try? storeCounts()).map { $0.songs == 0 && $0.charts == 0 } ?? false
    }
}

/// Fresh-context store counts — a background-context delete is only visible
/// to a new read.
@MainActor
struct StoreCounts {
    let songs: Int, charts: Int, attempts: Int
}

@MainActor
func storeCounts() throws -> StoreCounts {
    let fresh = ModelContext(TestContainer.shared.container)
    return StoreCounts(
        songs: try fresh.fetchCount(FetchDescriptor<Song>()),
        charts: try fresh.fetchCount(FetchDescriptor<Chart>()),
        attempts: try fresh.fetchCount(FetchDescriptor<ScoreRecord>())
    )
}
#endif
