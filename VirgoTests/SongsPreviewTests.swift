//
//  SongsPreviewTests.swift
//  VirgoTests
//
//  The Songs screen's preview rules: what each badge shows and what redraws.
//

import AVFoundation
import Combine
import Foundation
import SwiftData
import SwiftUI
import Testing
@testable import Virgo

@Suite("Songs preview", .serialized, .timeLimit(.minutes(1)))
@MainActor
struct SongsPreviewTests {
    @Test("a playback-time change notifies the clock, not the service's observers")
    func playbackTimeNotifiesOnlyTheClock() {
        let service = AudioPlaybackService(startPlayback: { _ in false })
        var serviceChanges = 0
        var clockChanges = 0
        let watching = [
            service.objectWillChange.sink { _ in serviceChanges += 1 },
            service.clock.objectWillChange.sink { _ in clockChanges += 1 }
        ]

        service.currentTime = 1.5

        #expect(serviceChanges == 0)
        #expect(clockChanges == 1)
        #expect(service.clock.currentTime == 1.5)
        watching.forEach { $0.cancel() }
    }

    @Test("a song's preview badge is idle, playing or disabled")
    func previewStateFollowsTheSong() async throws {
        try await TestSetup.withTestSetup {
            let song = SwiftUICoverageFixtures.makeSong(title: "Clip", previewFilePath: "/tmp/clip.mp3")
            let silent = SwiftUICoverageFixtures.makeSong(title: "No clip")
            let local = SwiftUICoverageFixtures.makeSong(
                title: "Local", isServerImported: false, previewFilePath: "/tmp/clip.mp3"
            )
            for model in [song, silent, local] { TestContainer.shared.context.insert(model) }

            #expect(DownloadedSongsView.previewState(for: song, playing: nil) == .idle)
            #expect(DownloadedSongsView.previewState(for: song, playing: song.persistentModelID) == .playing)
            #expect(DownloadedSongsView.previewState(for: song, playing: silent.persistentModelID) == .idle)
            #expect(DownloadedSongsView.previewState(for: silent, playing: silent.persistentModelID) == .disabled)
            #expect(DownloadedSongsView.previewState(for: local, playing: local.persistentModelID) == .disabled)
        }
    }

    #if os(macOS)
    @Test(
        "a playing or loading preview stops when its badge leaves the screen",
        arguments: PreviewStopReason.allCases, [false, true]
    )
    func previewStopsWithItsBadge(reason: PreviewStopReason, loaded: Bool) async throws {
        try await TestSetup.withTestSetup {
            let screen = try PreviewScreen()
            defer { screen.close() }
            try await screen.tapPreview()
            if loaded {
                await screen.loadClip()
                #expect(screen.service.isPlaying)
            }

            screen.trigger(reason)
            if !loaded {
                await screen.loadClip()
            }

            #expect(!screen.service.isPlaying)
            #expect(screen.service.currentlyPlaying == nil)
            // A clip stopped while loading must never start at all.
            #expect(screen.starts == (loaded ? 1 : 0))
        }
    }

    @Test("the sheet counts as a badge for its own song only, whatever the clip's load state")
    func sheetRuleCountsForItsOwnSongOnly() throws {
        // Load-state independent on purpose: the rule reads no loader state —
        // the end-to-end cases below prove the transitions for both states.
        let context = TestContainer.isolatedContainer().context
        let previewed = Chart(difficulty: .easy)
        let other = Chart(difficulty: .medium)
        context.insert(previewed)
        context.insert(other)

        func gone(layout: SongsLayoutMode, openSheet: PersistentIdentifier?) -> Bool {
            SongsTabView.previewBadgeIsGone(
                layoutMode: layout,
                source: .downloaded,
                isDestinationActive: true,
                isPreviewedSongListed: true,
                openSheetSongID: openSheet,
                previewedSongID: previewed.persistentModelID
            )
        }

        // Rows: the open sheet is a badge for its own song only.
        #expect(!gone(layout: .rows, openSheet: previewed.persistentModelID))
        #expect(gone(layout: .rows, openSheet: nil))
        #expect(gone(layout: .rows, openSheet: other.persistentModelID))
        // Grid: the card's badge stays, so the sheet is irrelevant. A grid →
        // rows switch with another song's sheet open lands in the rows case above.
        #expect(!gone(layout: .grid, openSheet: previewed.persistentModelID))
        #expect(!gone(layout: .grid, openSheet: nil))
    }

    @Test(
        "a clip started in the sheet keeps playing when the grid closes it, and stops in the rows list",
        arguments: [false, true]
    )
    func sheetPreviewEndToEnd(loaded: Bool) async throws {
        try await TestSetup.withTestSetup {
            let screen = try PreviewScreen()
            defer { screen.close() }
            try screen.openSheetFromCard()
            try await screen.tapPreviewInSheet()
            if loaded {
                await screen.loadClip()
                #expect(screen.service.isPlaying)
            }

            // Grid: the card's badge stays, so the sheet's Close keeps the clip.
            try await screen.closeSheetFromItsButton()
            if loaded {
                #expect(screen.service.isPlaying)
            } else {
                await screen.loadClip()
                #expect(screen.service.isPlaying)
            }
            #expect(screen.starts == 1)

            // Rows: no badge and no sheet any more — the clip stops.
            screen.trigger(.listLayout)
            #expect(!screen.service.isPlaying)
            #expect(screen.service.currentlyPlaying == nil)
        }
    }

    /// The sheet survives the layout switch, and in the rows list it is the
    /// previewed song's only badge: closing it stops the clip.
    @Test(
        "in the rows list the open sheet is the badge: closing it stops the clip",
        arguments: [false, true]
    )
    func closingTheRowsSheetStopsTheClip(loaded: Bool) async throws {
        try await TestSetup.withTestSetup {
            let screen = try PreviewScreen()
            defer { screen.close() }
            try screen.openSheetFromCard()
            screen.trigger(.listLayout)
            try await screen.tapPreviewInSheet()
            if loaded {
                await screen.loadClip()
                #expect(screen.service.isPlaying)
            }

            try await screen.closeSheetFromItsButton()
            if loaded {
                #expect(!screen.service.isPlaying)
                #expect(screen.service.currentlyPlaying == nil)
                #expect(screen.starts == 1)
            } else {
                // A stopped pending clip must never start at all.
                await screen.loadClip()
                #expect(screen.starts == 0)
            }
        }
    }

    /// Song B's open sheet is not song A's badge: the grid → rows switch
    /// takes A's badge away, so A's clip stops.
    @Test(
        "another song's open sheet is not the badge: switching to rows stops the clip",
        arguments: [false, true]
    )
    func anotherSongsSheetStopsTheClipInTheRowsList(loaded: Bool) async throws {
        try await TestSetup.withTestSetup {
            let screen = try PreviewScreen()
            defer { screen.close() }
            try await screen.tapPreview()
            if loaded {
                await screen.loadClip()
                #expect(screen.service.isPlaying)
            }

            try screen.openSheetFromCard(title: "Other Song")
            screen.trigger(.listLayout)

            #expect(!screen.service.isPlaying)
            #expect(screen.service.currentlyPlaying == nil)
            if loaded {
                #expect(screen.starts == 1)
            } else {
                await screen.loadClip()
                #expect(screen.starts == 0)
            }

            try await screen.closeSheetFromItsButton(title: "Other Song")
        }
    }

    @Test("a search that still matches the song lets its clip start")
    func matchingSearchLetsTheClipStart() async throws {
        try await TestSetup.withTestSetup {
            let screen = try PreviewScreen()
            defer { screen.close() }
            try await screen.tapPreview()

            screen.search("clip")
            await screen.loadClip()

            #expect(screen.service.isPlaying)
            #expect(screen.starts == 1)
        }
    }

    /// B.7: a clip, playing or still loading, stops as soon as its song's
    /// delete starts — before the held delete finishes — and a stopped
    /// pending clip never starts at all.
    @Test(
        "a clip stops as soon as its song's delete starts, before the delete finishes",
        arguments: [false, true]
    )
    func deleteStartStopsTheClip(loaded: Bool) async throws {
        try await TestSetup.withTestSetup {
            let screen = try PreviewScreen(holdsDelete: true)
            defer { screen.close() }
            try screen.openSheetFromCard()
            try await screen.tapPreviewInSheet()
            if loaded {
                await screen.loadClip()
                #expect(screen.service.isPlaying)
            }

            try screen.startDelete()
            #expect(await screen.waitUntilDeleting(), "the sheet never showed Deleting…")
            #expect(!screen.service.isPlaying)
            #expect(screen.service.currentlyPlaying == nil)
            if loaded {
                #expect(screen.starts == 1)
            } else {
                // The late success lands after the stop: refused.
                await screen.loadClip()
                #expect(screen.starts == 0)
            }

            screen.openDeleteGate()
            #expect(await screen.waitUntilAllSheetsDismissed(), "the sheets did not dismiss")
            #expect(screen.starts == (loaded ? 1 : 0))
            #expect(!screen.service.isPlaying)
        }
    }
    #endif
}

#if os(macOS)
enum PreviewStopReason: CaseIterable {
    case listLayout, serverSource, inactiveDestination, searchedAway
}

@MainActor
private final class PreviewScreenModel: ObservableObject {
    @Published var searchText = ""
    @Published var isActive = true
    let serverSongService: ServerSongService

    init(serverSongService: ServerSongService) {
        self.serverSongService = serverSongService
    }
}

private struct PreviewScreenHost: View {
    @ObservedObject var model: PreviewScreenModel
    let songs: [Song]
    let service: AudioPlaybackService

    var body: some View {
        SongsTabView(
            allSongs: songs,
            serverSongs: [],
            serverSongService: model.serverSongService,
            searchText: $model.searchText,
            audioPlaybackService: service,
            onChartSelect: { _ in }
        )
        .environment(\.isDestinationActive, model.isActive)
    }
}

/// Holds the delete's background save until the test releases it, so the
/// sheet is observably in its "Deleting…" state while the assertions run.
private final class DeleteHoldGate: @unchecked Sendable {
    private let semaphore = DispatchSemaphore(value: 0)

    /// Capped so a test failing before its release cannot pin the detached
    /// delete thread forever.
    func waitBounded() {
        _ = semaphore.wait(timeout: .now() + 60)
    }

    func open() {
        semaphore.signal()
    }
}

/// A mounted Songs screen with one song whose clip the test releases by hand.
@MainActor
private final class PreviewScreen {
    private(set) var starts = 0
    private(set) var service: AudioPlaybackService!
    private let loader = ControlledPlayerLoader()
    private let model: PreviewScreenModel
    private let clipPath: String
    private let deleteGate: DeleteHoldGate?
    private var session: HostedAccessibilitySession!

    init(holdsDelete: Bool = false) throws {
        clipPath = try AudioPlaybackServiceTests().makeTemporaryWAVPath(durationSeconds: 1.0)
        let song = SwiftUICoverageFixtures.makeSong(title: "Clip Song", previewFilePath: clipPath)
        // A second downloaded song: another song's open sheet must not act
        // as this song's badge.
        let other = SwiftUICoverageFixtures.makeSong(title: "Other Song")
        TestContainer.keepActiveStoreAlive()
        TestContainer.shared.context.insert(song)
        TestContainer.shared.context.insert(other)
        let songService: ServerSongService
        if holdsDelete {
            let gate = DeleteHoldGate()
            deleteGate = gate
            songService = ServerSongService(saveModelContext: { _ in gate.waitBounded() })
            songService.setModelContext(TestContainer.shared.context)
        } else {
            deleteGate = nil
            songService = ServerSongService()
        }
        model = PreviewScreenModel(serverSongService: songService)
        service = AudioPlaybackService(
            loadPlayer: { [loader] in try await loader.load($0) },
            startPlayback: { [weak self] _ in
                self?.starts += 1
                return true
            }
        )
        session = HostedAccessibilitySession(
            of: PreviewScreenHost(model: model, songs: [song, other], service: service),
            viewport: CGSize(width: 1000, height: 700)
        )
    }

    func tapPreview() async throws {
        let press = session.press(targetLabel: "Preview Clip Song")
        try #require(press.found && press.accepted, "no preview badge to press: \(session.labels().labels)")
        await loader.waitForRequest(path: clipPath)
    }

    /// Opens a song's sheet from its grid card's open control.
    func openSheetFromCard(title: String = "Clip Song") throws {
        let press = session.press(targetLabel: "Play \(title)")
        try #require(press.found && press.accepted, "no card open control for \(title)")
    }

    /// Starts the clip from the sheet's preview ring — the card badge's action.
    func tapPreviewInSheet() async throws {
        let press = session.pressInPresentedSheet(targetLabel: "Preview Clip Song")
        try #require(press.found && press.accepted, "no preview ring in the sheet")
        await loader.waitForRequest(path: clipPath)
    }

    /// Closes the sheet from its Close button and waits (bounded) for the
    /// dismissal, so callers can judge what closing did to the clip.
    func closeSheetFromItsButton(title: String = "Clip Song") async throws {
        let press = session.pressInPresentedSheet(targetLabel: "Close \(title)")
        try #require(press.found && press.accepted, "no Close button in the sheet")
        try #require(await session.waitUntilSheetsDismissed(), "the sheet did not dismiss")
    }

    /// Taps "Delete song…" and then the confirm's Delete. The delete runs
    /// while the hold gate keeps its save blocked.
    func startDelete() throws {
        let tap = session.pressInPresentedSheet(targetLabel: "Delete song…")
        try #require(tap.found && tap.accepted, "no Delete song… in the sheet")
        let confirm = session.pressInPresentedSheet(targetLabel: "Delete")
        try #require(confirm.found && confirm.accepted, "no confirm Delete button")
    }

    /// Bounded, condition-based wait for the sheet's "Deleting…" state.
    func waitUntilDeleting() async -> Bool {
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline {
            if session.presentedSheetShows(label: "Deleting…") { return true }
            await Task.yield()
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
        return false
    }

    func openDeleteGate() {
        deleteGate?.open()
    }

    func waitUntilAllSheetsDismissed() async -> Bool {
        await session.waitUntilSheetsDismissed()
    }

    func loadClip() async {
        do {
            let player = try AVAudioPlayer(contentsOf: URL(fileURLWithPath: clipPath))
            await loader.succeed(path: clipPath, player: player)
        } catch {
            Issue.record("could not read the test clip: \(error)")
        }
    }

    func search(_ text: String) {
        model.searchText = text
        settle()
    }

    func trigger(_ reason: PreviewStopReason) {
        switch reason {
        case .listLayout: session.resize(to: CGSize(width: 600, height: 700))
        case .serverSource: #expect(session.press(targetLabel: "Server 0").accepted)
        case .inactiveDestination: model.isActive = false
        case .searchedAway: model.searchText = "polka"
        }
        settle()
    }

    /// Pumps the run loop until the screen has re-rendered.
    private func settle() {
        _ = session.labels()
    }

    func close() {
        service.stop()
        session.close()
        try? FileManager.default.removeItem(atPath: clipPath)
    }
}
#endif
