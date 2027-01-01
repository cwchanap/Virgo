//
//  SongsEmptyStateTests.swift
//  VirgoTests
//
//  The Songs screen's first run and no-matches states.
//

import Foundation
import SwiftUI
import Testing
@testable import Virgo

#if os(macOS)
@MainActor
private final class SearchModel: ObservableObject {
    @Published var searchText: String
    let serverSongService = ServerSongService()

    init(searchText: String) {
        self.searchText = searchText
    }
}

private struct SongsScreenHost: View {
    @ObservedObject var model: SearchModel
    let songs: [Song]
    var serverSongs: [ServerSong] = []

    var body: some View {
        SongsTabView(
            allSongs: songs,
            serverSongs: serverSongs,
            serverSongService: model.serverSongService,
            searchText: $model.searchText,
            audioPlaybackService: AudioPlaybackService(startPlayback: { _ in false }),
            onChartSelect: { _ in },
            onShowScores: { _ in }
        )
    }
}

@Suite("Songs empty states", .serialized)
@MainActor
struct SongsEmptyStateTests {
    private static let viewport = CGSize(width: 1280, height: 832)

    private func mount(_ host: SongsScreenHost) -> HostedAccessibilitySession {
        HostedAccessibilitySession(of: host, viewport: Self.viewport)
    }

    /// Everything the screen says: button and container labels, and plain text.
    private func spoken(_ session: HostedAccessibilitySession) -> [String] {
        let dump = session.labels()
        return dump.labels + dump.values
    }

    @Test("with nothing downloaded, first run wins over search text and Browse server opens Server")
    func firstRun() async throws {
        try await TestSetup.withTestSetup {
            let server = SwiftUICoverageFixtures.makeServerSong(title: "Polka Nights")
            let session = mount(SongsScreenHost(
                model: SearchModel(searchText: "polka"), songs: [], serverSongs: [server]
            ))
            defer { session.close() }

            var texts = spoken(session)
            #expect(texts.contains("No songs yet"), "got \(texts)")
            #expect(!texts.contains { $0.hasPrefix("No songs match") }, "got \(texts)")
            #expect(!texts.contains { $0.contains("Polka Nights") }, "got \(texts)")

            #expect(session.press(targetLabel: "Browse server").accepted)

            texts = spoken(session)
            #expect(texts.contains { $0.contains("Polka Nights") }, "got \(texts)")
            #expect(!texts.contains("No songs yet"), "got \(texts)")
        }
    }

    @Test("a search that matches nothing offers Clear search, which brings the songs back")
    func noMatches() async throws {
        try await TestSetup.withTestSetup {
            let songs = [
                SwiftUICoverageFixtures.makeSong(title: "Thunder Beat"),
                SwiftUICoverageFixtures.makeSong(title: "Jazz Groove")
            ]
            let model = SearchModel(searchText: "polka")
            let session = mount(SongsScreenHost(model: model, songs: songs))
            defer { session.close() }

            var texts = spoken(session)
            #expect(texts.contains("No songs match “polka”"), "got \(texts)")
            #expect(texts.contains("Check the spelling, or look on the server."), "got \(texts)")
            #expect(texts.contains("Downloaded 2"), "got \(texts)")
            #expect(!texts.contains { $0.contains("Thunder Beat") }, "got \(texts)")

            #expect(session.press(targetLabel: "Clear search").accepted)

            texts = spoken(session)
            #expect(model.searchText.isEmpty)
            #expect(texts.contains { $0.contains("Thunder Beat") }, "got \(texts)")
            #expect(texts.contains { $0.contains("Jazz Groove") }, "got \(texts)")
        }
    }
}
#endif
