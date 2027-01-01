//
//  SongsTabViewFilteringAndRenderTests.swift
//  VirgoTests
//

import SwiftUI
import Testing
@testable import Virgo

/// Owns `SongsTabView`'s filtering and its rendered segments and counts.
@Suite("SongsTabView Filtering and Render Tests", .serialized)
@MainActor
struct SongsTabViewFilteringAndRenderTests {

    // MARK: - Helpers

    private func makeSUT(
        allSongs: [Song] = [],
        serverSongs: [ServerSong] = [],
        searchText: String = "",
        onChartSelect: @escaping (Chart) -> Void = { _ in }
    ) -> SongsTabView {
        var search = searchText
        let binding = Binding(get: { search }, set: { search = $0 })
        return SongsTabView(
            allSongs: allSongs,
            serverSongs: serverSongs,
            serverSongService: ServerSongService(),
            searchText: binding,
            audioPlaybackService: AudioPlaybackService(startPlayback: { _ in false }),
            onChartSelect: onChartSelect,
            onShowScores: { _ in }
        )
    }

    // MARK: - songs filtering

    @Test("songs returns all songs when searchText is empty")
    func testSongsReturnsAllWhenSearchEmpty() async throws {
        try await TestSetup.withTestSetup {
            let song1 = SwiftUICoverageFixtures.makeSong(title: "Alpha", artist: "Artist A")
            let song2 = SwiftUICoverageFixtures.makeSong(title: "Beta", artist: "Artist B")
            let sut = makeSUT(allSongs: [song1, song2], searchText: "")
            #expect(sut.songs.count == 2)
        }
    }

    @Test("songs filters by title match")
    func testSongsFiltersByTitle() async throws {
        try await TestSetup.withTestSetup {
            let song1 = SwiftUICoverageFixtures.makeSong(title: "Alpha Groove", artist: "Artist A")
            let song2 = SwiftUICoverageFixtures.makeSong(title: "Beta Blast", artist: "Artist B")
            let song3 = SwiftUICoverageFixtures.makeSong(title: "Alpha Night", artist: "Artist C")
            let sut = makeSUT(allSongs: [song1, song2, song3], searchText: "alpha")
            #expect(sut.songs.count == 2)
            #expect(sut.songs.allSatisfy { $0.title.lowercased().contains("alpha") })
        }
    }

    @Test("songs filters by artist match")
    func testSongsFiltersByArtist() async throws {
        try await TestSetup.withTestSetup {
            let song1 = SwiftUICoverageFixtures.makeSong(title: "Track 1", artist: "Neon Dreams")
            let song2 = SwiftUICoverageFixtures.makeSong(title: "Track 2", artist: "Pixel Beats")
            let sut = makeSUT(allSongs: [song1, song2], searchText: "Neon")
            #expect(sut.songs.count == 1)
            #expect(sut.songs.first?.artist == "Neon Dreams")
        }
    }

    @Test("songs returns empty when no title or artist match")
    func testSongsReturnsEmptyForNoMatch() async throws {
        try await TestSetup.withTestSetup {
            let song1 = SwiftUICoverageFixtures.makeSong(title: "Groove", artist: "Artist A")
            let sut = makeSUT(allSongs: [song1], searchText: "zzz-no-match")
            #expect(sut.songs.isEmpty)
        }
    }

    @Test("songs is case-insensitive")
    func testSongsCaseInsensitive() async throws {
        try await TestSetup.withTestSetup {
            let song = SwiftUICoverageFixtures.makeSong(title: "CaseSong", artist: "CaseArtist")
            let sut = makeSUT(allSongs: [song], searchText: "CASESONG")
            #expect(sut.songs.count == 1)
        }
    }

    // MARK: - filteredServerSongs filtering

    @Test("filteredServerSongs returns all when searchText is empty")
    func testFilteredServerSongsReturnsAllWhenEmpty() async throws {
        try await TestSetup.withTestSetup {
            let s1 = SwiftUICoverageFixtures.makeServerSong(title: "Server Alpha")
            let s2 = SwiftUICoverageFixtures.makeServerSong(title: "Server Beta")
            let sut = makeSUT(serverSongs: [s1, s2], searchText: "")
            #expect(sut.filteredServerSongs.count == 2)
        }
    }

    @Test("filteredServerSongs filters by server song title")
    func testFilteredServerSongsFiltersByTitle() async throws {
        try await TestSetup.withTestSetup {
            let s1 = SwiftUICoverageFixtures.makeServerSong(title: "Server Alpha")
            let s2 = SwiftUICoverageFixtures.makeServerSong(title: "Server Beta")
            let sut = makeSUT(serverSongs: [s1, s2], searchText: "alpha")
            #expect(sut.filteredServerSongs.count == 1)
            #expect(sut.filteredServerSongs.first?.title == "Server Alpha")
        }
    }

    @Test("filteredServerSongs filters by server song artist")
    func testFilteredServerSongsFiltersByArtist() async throws {
        try await TestSetup.withTestSetup {
            let s1 = SwiftUICoverageFixtures.makeServerSong(title: "Song A", artist: "CloudBand")
            let s2 = SwiftUICoverageFixtures.makeServerSong(title: "Song B", artist: "LocalCrew")
            let sut = makeSUT(serverSongs: [s1, s2], searchText: "CloudBand")
            #expect(sut.filteredServerSongs.count == 1)
            #expect(sut.filteredServerSongs.first?.artist == "CloudBand")
        }
    }

    @Test("filteredServerSongs returns empty for no match")
    func testFilteredServerSongsReturnsEmptyForNoMatch() async throws {
        try await TestSetup.withTestSetup {
            let s1 = SwiftUICoverageFixtures.makeServerSong(title: "Server Track")
            let sut = makeSUT(serverSongs: [s1], searchText: "zzz-no-match")
            #expect(sut.filteredServerSongs.isEmpty)
        }
    }

    @Test("filteredServerSongs is case-insensitive")
    func testFilteredServerSongsCaseInsensitive() async throws {
        try await TestSetup.withTestSetup {
            let s1 = SwiftUICoverageFixtures.makeServerSong(title: "ServerTitle", artist: "ServerArtist")
            let sut = makeSUT(serverSongs: [s1], searchText: "SERVERTITLE")
            #expect(sut.filteredServerSongs.count == 1)
        }
    }

    // MARK: - Render tests

    #if os(macOS)
    @Test("SongsTabView opens on Downloaded, with that segment selected")
    func testSongsTabViewRendersDownloadedTab() async throws {
        try await TestSetup.withTestSetup {
            let song1 = SwiftUICoverageFixtures.makeSong(
                title: "Downloaded Hit",
                artist: "Local Artist",
                charts: [SwiftUICoverageFixtures.makeChart(difficulty: .medium, level: 50)]
            )
            let song2 = SwiftUICoverageFixtures.makeSong(
                title: "Downloaded Track 2",
                artist: "Local Artist 2"
            )
            let serverSong = SwiftUICoverageFixtures.makeServerSong(title: "Remote Track")

            let view = makeSUT(allSongs: [song1, song2], serverSongs: [serverSong])
            try expectSelectedSegment("Downloaded 2", in: view)
            let labels = songsScreenLabels(view)
            #expect(labels.contains { $0.contains("Downloaded Hit") }, "got \(labels)")
            #expect(!labels.contains { $0.contains("Remote Track") }, "got \(labels)")
        }
    }
    #endif

    @Test("SongsTabView search filters the songs and leaves the count alone")
    func testSongsTabViewRendersWithSearchFilter() async throws {
        try await TestSetup.withTestSetup {
            let matchingSong = SwiftUICoverageFixtures.makeSong(title: "Searchable Song", artist: "Test Artist")
            let nonMatchingSong = SwiftUICoverageFixtures.makeSong(title: "Other Song", artist: "Other Artist")

            let view = makeSUT(
                allSongs: [matchingSong, nonMatchingSong],
                searchText: "Searchable"
            )

            #expect(view.songs.map(\.title) == ["Searchable Song"])
            #if os(macOS)
            try expectSelectedSegment("Downloaded 2", in: view)
            let labels = songsScreenLabels(view)
            #expect(labels.contains { $0.contains("Searchable Song") }, "got \(labels)")
            #expect(!labels.contains { $0.contains("Other Song") }, "got \(labels)")
            #endif
        }
    }

    @Test("SongsTabView renders empty downloaded-tab body")
    func testSongsTabViewRendersEmptyState() async throws {
        try await TestSetup.withTestSetup {
            let view = makeSUT()

            #expect(view.songs.isEmpty, "Expected filtered songs to be empty when no songs provided")
            #if os(macOS)
            try expectSelectedSegment("Downloaded 0", in: view)
            #endif
        }
    }

    #if os(macOS)
    private static let viewport = CGSize(width: 1280, height: 900)

    private func songsScreenLabels(_ view: SongsTabView) -> [String] {
        hostedAccessibilityLabels(
            of: view.frame(width: Self.viewport.width, height: Self.viewport.height),
            viewport: Self.viewport
        ).labels
    }

    private func expectSelectedSegment(_ label: String, in view: SongsTabView) throws {
        let node = try #require(
            hostedAccessibilityNode(
                of: view.frame(width: Self.viewport.width, height: Self.viewport.height),
                viewport: Self.viewport,
                targetLabel: label
            ),
            "no segment labelled \(label)"
        )
        #expect(node.isSelected == true, "\(label) should be the selected segment")
    }
    #endif
}
