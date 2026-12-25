//
//  SongsCardRowTests.swift
//  VirgoTests
//
//  The downloaded song card and narrow row: their separate controls, spoken
//  names and the row's press.
//

import Foundation
import SwiftUI
import Testing
@testable import Virgo

#if os(macOS)
import AppKit

@Suite("Songs card and row", .serialized)
@MainActor
struct SongsCardRowTests {
    private static let cardViewport = CGSize(width: 380, height: 240)

    private func makeSong() -> Song {
        SwiftUICoverageFixtures.makeSong(
            title: "Thunder Beat", artist: "Rock Masters", bpm: 140.6, duration: "3:45",
            previewFilePath: "/tmp/clip.mp3"
        )
    }

    private func makeCard(
        _ song: Song,
        state: ToyboxPreviewState,
        clock: PlaybackClock? = nil
    ) -> some View {
        SongCard(
            song: song,
            previewState: state,
            clock: clock ?? PlaybackClock(),
            clipDuration: 30,
            isDeleting: false,
            onOpen: {},
            onPreviewTap: {}
        )
        .frame(width: Self.cardViewport.width, height: Self.cardViewport.height)
    }

    private func node(_ label: String, in card: some View) -> HostedAccessibilityNodeInfo? {
        hostedAccessibilityNode(of: card, viewport: Self.cardViewport, targetLabel: label)
    }

    @Test("Preview and Play are separate controls whose tooltips are their labels")
    func previewAndPlayAreSeparate() async throws {
        try await TestSetup.withTestSetup {
            let song = makeSong()
            let card = makeCard(song, state: .idle)

            let preview = try #require(node("Preview Thunder Beat", in: card))
            #expect(preview.help == "Preview Thunder Beat")
            #expect(preview.identifier == SongCard.cardPreviewButtonID(for: song))
            // The tempo is the text gameplay shows.
            #expect(preview.value == "141 BPM")

            let play = try #require(node("Play Thunder Beat", in: card))
            #expect(play.help == "Play Thunder Beat")
            #expect(play.identifier == SongCard.cardPlayButtonID(for: song))

            let dump = hostedAccessibilityLabels(of: card, viewport: Self.cardViewport)
            #expect(
                dump.labels.contains { $0.contains("Thunder Beat") && $0.contains("Rock Masters") },
                "the title button should name the song: \(dump.labels)"
            )
            #expect(dump.values.contains("3:45"), "got \(dump.values)")
        }
    }

    @Test("a playing card says Pause preview and shows the clip's elapsed time")
    func playingCardShowsElapsedTime() async throws {
        try await TestSetup.withTestSetup {
            let clock = PlaybackClock()
            clock.currentTime = 12.4
            let card = makeCard(makeSong(), state: .playing, clock: clock)

            #expect(node("Pause preview of Thunder Beat", in: card) != nil)
            let values = hostedAccessibilityLabels(of: card, viewport: Self.cardViewport).values
            #expect(values.contains("0:12 / 0:30"), "got \(values)")
            #expect(!values.contains("3:45"), "got \(values)")
        }
    }

    @Test("a real click anywhere on the narrow row opens that song")
    func clickingTheRowOpensIt() async throws {
        try await TestSetup.withTestSetup {
            var opened = 0
            let viewport = CGSize(width: 360, height: 100)
            let row = SongRow(song: makeSong(), isDeleting: false, onOpen: { opened += 1 })
                .frame(width: viewport.width, height: viewport.height)

            try withMountedWindow(of: row, viewport: viewport) { window in
                dispatchClick(at: NSPoint(x: 40, y: 50), in: window)
                dispatchClick(at: NSPoint(x: 340, y: 50), in: window)
            }

            #expect(opened == 2)
        }
    }

    @Test("a click on a narrow list row brings up the difficulty picker")
    func narrowListRowOpensThePicker() async throws {
        try await TestSetup.withTestSetup {
            let song = makeSong()
            TestContainer.keepActiveStoreAlive()
            TestContainer.shared.context.insert(song)
            let viewport = CGSize(width: 360, height: 400)
            let list = DownloadedSongsView(
                songs: [song],
                serverSongService: ServerSongService(),
                audioPlaybackService: AudioPlaybackService(startPlayback: { _ in false }),
                layoutMode: .rows,
                onChartSelect: { _ in },
                onPreviewTap: { _ in }
            )
            .frame(width: viewport.width, height: viewport.height)

            try withMountedWindow(of: list, viewport: viewport) { window in
                #expect(window.attachedSheet == nil)
                // The first row sits at the top; window points count up from the bottom.
                dispatchClick(at: NSPoint(x: 60, y: viewport.height - 40), in: window)
                let deadline = Date().addingTimeInterval(3)
                while window.attachedSheet == nil, Date() < deadline {
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                }
                #expect(window.attachedSheet != nil, "the row did not bring up the picker")
                if let sheet = window.attachedSheet { window.endSheet(sheet) }
            }
        }
    }
}
#endif
