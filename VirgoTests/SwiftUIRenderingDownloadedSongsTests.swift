//
//  SwiftUIRenderingDownloadedSongsTests.swift
//  VirgoTests
//

import Testing
import SwiftUI
import SwiftData
@testable import Virgo

/// Owns the rendered content of `DownloadedSongsView` and `SongCard`.
@Suite("SwiftUI downloaded-song rendering", .serialized)
@MainActor
struct SwiftUIRenderingDownloadedSongsTests {

    // MARK: - DownloadedSongsView

    @Test("DownloadedSongsView renders populated state with DTX Import songs")
    func testDownloadedSongsViewPopulatedState() async throws {
        try await TestSetup.withTestSetup {
            let song1 = makeDownloadedSong(title: "Wave 2 Song A")
            let song2 = makeDownloadedSong(title: "Wave 2 Song B")
            let audioPlaybackService = AudioPlaybackService(startPlayback: { _ in false })

            let view = DownloadedSongsView(
                songs: [song1, song2],
                audioPlaybackService: audioPlaybackService,
                layoutMode: .grid,
                onOpen: { _ in },
                onPreviewTap: { _ in }
            )

            // Mounting the populated view verifies the row (with its newly
            // re-attached accessibility identifier) renders without crashing.
            // The identifier itself is verified at the UI-test level, where the
            // accessibility tree is actually queryable (reflection-based
            // identifier collection cannot see .accessibilityIdentifier).
            SwiftUITestUtilities.assertViewWithEnvironment(
                view,
                size: CGSize(width: 1024, height: 768)
            )
        }
    }

    @Test("DownloadedSongsView.rowViewID stays stable across SwiftData reloads")
    func testDownloadedSongsViewRowViewIDStableAcrossReloads() async throws {
        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context
            let song = makeDownloadedSong(title: "Stable Row ID")
            context.insert(song)
            try context.save()

            let originalRowViewID = DownloadedSongsView.rowViewID(for: song)

            let verificationContext = ModelContext(TestContainer.shared.container)
            let reloadedSong = try #require(
                verificationContext.fetch(FetchDescriptor<Song>()).first
            )

            #expect(song.persistentModelID == reloadedSong.persistentModelID)
            #expect(ObjectIdentifier(song) != ObjectIdentifier(reloadedSong))
            #expect(
                DownloadedSongsView.rowViewID(for: reloadedSong) == originalRowViewID,
                "Row view IDs should stay stable for the same SwiftData model across reloads"
            )
        }
    }

    @Test("DownloadedSongsView.downloadedSongs filters to server-imported songs only")
    func testDownloadedSongsViewFiltersNonDTXSongs() async throws {
        try await TestSetup.withTestSetup {
            let downloadedSong = makeDownloadedSong(title: "DTX Track")
            let nonDownloadedSong = Song(
                title: "Rock Track",
                artist: "Rock Artist",
                bpm: 120,
                duration: "3:00",
                genre: "Rock",
                timeSignature: .fourFour,
                isServerImported: false
            )
            let audioPlaybackService = AudioPlaybackService(startPlayback: { _ in false })

            let view = DownloadedSongsView(
                songs: [downloadedSong, nonDownloadedSong],
                audioPlaybackService: audioPlaybackService,
                layoutMode: .grid,
                onOpen: { _ in },
                onPreviewTap: { _ in }
            )

            // Assert real filtering behaviour: only the server-imported song passes the predicate
            #expect(view.downloadedSongs.count == 1)
            #expect(view.downloadedSongs.first?.title == "DTX Track")

            SwiftUITestUtilities.assertViewWithEnvironment(
                view,
                size: CGSize(width: 1024, height: 768)
            )
        }
    }

    @Test("DownloadedSongsView.downloadedSongs ignores deleted songs from stale query snapshots")
    func testDownloadedSongsViewFiltersDeletedSongs() async throws {
        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context
            let deletedSong = makeDownloadedSong(title: "Deleted DTX Track")
            let liveSong = makeDownloadedSong(title: "Live DTX Track")
            context.insert(deletedSong)
            context.insert(liveSong)
            try context.save()
            context.delete(deletedSong)
            try context.save()

            let audioPlaybackService = AudioPlaybackService(startPlayback: { _ in false })
            let view = DownloadedSongsView(
                songs: [deletedSong, liveSong],
                audioPlaybackService: audioPlaybackService,
                layoutMode: .grid,
                onOpen: { _ in },
                onPreviewTap: { _ in }
            )

            #expect(view.downloadedSongs.map(\.title) == ["Live DTX Track"])
        }
    }

    @Test("DownloadedSongsView renders with currently playing song highlighted")
    func testDownloadedSongsViewWithPlayingState() async throws {
        try await TestSetup.withTestSetup {
            let song = makeDownloadedSong(title: "Playing Song")
            song.previewFilePath = "/tmp/playing-song.mp3"
            let audioPlaybackService = AudioPlaybackService(startPlayback: { _ in false })
            audioPlaybackService.currentlyPlaying = song.persistentModelID
            audioPlaybackService.isPlaying = true

            let view = DownloadedSongsView(
                songs: [song],
                audioPlaybackService: audioPlaybackService,
                layoutMode: .grid,
                onOpen: { _ in },
                onPreviewTap: { _ in }
            )

            SwiftUITestUtilities.assertViewWithEnvironment(
                view,
                size: CGSize(width: 1024, height: 768)
            )
        }
    }

    // MARK: - SongCard

    @Test("SongCard open-button accessibility identifier is unique per song")
    func testSongCardOpenButtonIdentifierIsUniquePerSong() async throws {
        try await TestSetup.withTestSetup {
            let songA = SwiftUICoverageFixtures.makeSong(title: "Unique Card A", genre: "DTX Import")
            let songB = SwiftUICoverageFixtures.makeSong(title: "Unique Card B", genre: "DTX Import")

            let idA = SongCard.cardOpenButtonID(for: songA)
            let idB = SongCard.cardOpenButtonID(for: songB)

            // Same prefix family, different per-song suffix → no shared target.
            #expect(idA.hasPrefix("downloadedSongCardOpenButton-"))
            #expect(idB.hasPrefix("downloadedSongCardOpenButton-"))
            #expect(idA != idB, "Open-button identifiers must differ per song")
        }
    }

    // MARK: - Private Helpers

    private func makeDownloadedSong(title: String) -> Song {
        let chart = SwiftUICoverageFixtures.makeChart(
            difficulty: .medium,
            notes: [
                SwiftUICoverageFixtures.makeNote(
                    interval: .quarter,
                    noteType: .bass,
                    measureNumber: 1,
                    measureOffset: 0.0
                )
            ]
        )
        let song = SwiftUICoverageFixtures.makeSong(
            title: title,
            genre: "DTX Import",
            charts: [chart]
        )
        return song
    }
}
