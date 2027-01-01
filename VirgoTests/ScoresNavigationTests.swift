//
//  ScoresNavigationTests.swift
//  VirgoTests
//
//  The ways into and out of Scores, in the whole app (`ContentView`).
//

#if os(macOS)
import SwiftData
import SwiftUI
import Testing
@testable import Virgo

@Suite("Scores in the app", .serialized)
@MainActor
struct ScoresNavigationTests {
    private typealias Run = ScoresFixtures.Run

    private static let wide = CGSize(width: 1280, height: 832)
    private static let narrow = CGSize(width: 390, height: 844)

    /// "One" holds its best score on Medium, so a shown Easy chart was asked for.
    private func insertSongs(into context: ModelContext) throws -> Song {
        try ScoresFixtures.insertSong("Two", charts: [.init(.easy, 20, [Run(score: 50)])], into: context)
        return try ScoresFixtures.insertSong(
            "One", charts: [.init(.easy, 30, [Run(score: 90)]), .init(.medium, 50, [Run(score: 120)])], into: context
        )
    }

    private func launch(_ context: ModelContext, size: CGSize) -> HostedAccessibilitySession {
        HostedAccessibilitySession(
            of: ContentView()
                .modelContainer(context.container)
                .environmentObject(MetronomeEngine(audioDriver: RecordingAudioDriver()))
                .environmentObject(PracticeSettingsService()),
            viewport: size
        )
    }

    private func wait(
        for label: String, enabled: Bool = false, in session: HostedAccessibilitySession,
        sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        let found = await SongSheetHostedSupport.waitUntil {
            session.frames().contains { $0.label == label && (!enabled || $0.isEnabled == true) }
        }
        try #require(found, "no “\(label)”: \(session.labels().labels)", sourceLocation: sourceLocation)
    }

    private func press(
        _ label: String, in session: HostedAccessibilitySession,
        sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        try await wait(for: label, enabled: true, in: session, sourceLocation: sourceLocation)
        let press = session.press(targetLabel: label)
        try #require(press.accepted, "cannot press “\(label)”", sourceLocation: sourceLocation)
    }

    private func pressInSheet(_ label: String, in session: HostedAccessibilitySession) async throws {
        let pressed = await SongSheetHostedSupport.waitUntil {
            session.pressInPresentedSheet(targetLabel: label).accepted
        }
        try #require(pressed, "cannot press “\(label)” in the sheet")
        #expect(await session.waitUntilSheetsDismissed(), "the song sheet stayed open")
    }

    /// A card has an open control; a narrow row is one button without an own label.
    private func openSheet(of title: String, in session: HostedAccessibilitySession) async throws {
        var label: String?
        _ = await SongSheetHostedSupport.waitUntil {
            label = session.frames().map(\.label).first {
                $0 == "Play \(title)" || $0.contains("\(title), Rock Masters · ")
            }
            return label != nil
        }
        try await press(try #require(label, "“\(title)” is not listed: \(session.labels().labels)"), in: session)
    }

    @Test("Pick a beat goes to Songs")
    func pickABeat() async throws {
        let context = try ScoresFixtures.makeContext()
        try ScoresFixtures.insertSong("One", charts: [.init(.easy, 30)], into: context)
        let session = launch(context, size: Self.wide)
        defer { session.close() }

        try await press("Scores", in: session)
        try await press("Pick a beat", in: session)
        try await wait(for: "Play One", in: session)
        #expect(!session.labels().labels.contains("No scores yet"))
    }

    @Test(
        "the song sheet's trophy shows exactly that chart in Scores",
        arguments: [wide, narrow], [false, true]
    )
    func trophy(size: CGSize, leftOnAnotherSong: Bool) async throws {
        let context = try ScoresFixtures.makeContext()
        _ = try insertSongs(into: context)
        let session = launch(context, size: size)
        defer { session.close() }

        if leftOnAnotherSong {
            try await press("Scores", in: session)
            try await press("Two, Rock Masters, Best score 50", in: session)
            try await wait(for: "Play Two, Easy, level 20", in: session)
            try await press("Songs", in: session)
        }
        try await openSheet(of: "One", in: session)
        try await pressInSheet("Best score 90. Show scores for Easy.", in: session)

        try await wait(for: "Play One, Easy, level 30", in: session)
        let labels = session.labels().labels
        #expect(labels.contains("Back to all songs") == (size == Self.narrow))
        #expect(!labels.contains("Play Two, Easy, level 20"))
        #expect(!labels.contains("Play One"), "Songs is still in front: \(labels)")
    }

    @Test("leaving gameplay returns to the chart in Scores and lists the new attempt", arguments: [wide, narrow])
    func backToScores(size: CGSize) async throws {
        let context = try ScoresFixtures.makeContext()
        let song = try insertSongs(into: context)
        let session = launch(context, size: size)
        defer { session.close() }

        try await press("Scores", in: session)
        try await press("One, Rock Masters, Best score 120", in: session)
        try await press("Easy, level 30", in: session)
        try await wait(for: "1 attempt, oldest first. Best 90.", in: session)
        try await press("Play One, Easy, level 30", in: session)
        try await wait(for: "Go back", in: session)
        #expect(!session.labels().labels.contains("Play One, Easy, level 30"))

        let easy = try #require(ScoresFixtures.chart(.easy, of: song))
        ScoresFixtures.record([Run(score: 95)], on: easy, in: context, now: Date())
        try await press("Go back", in: session)
        try await wait(for: "Play One, Easy, level 30", in: session)
        try await wait(for: "2 attempts, oldest first. Best 95.", in: session)
    }

    @Test("a window that gets narrow during gameplay still returns to the played chart")
    func backToScoresInANarrowerWindow() async throws {
        let context = try ScoresFixtures.makeContext()
        try ScoresFixtures.insertSong(
            "One", charts: [.init(.easy, 30, [Run(score: 90)]), .init(.medium, 50, [Run(score: 120)])], into: context
        )
        let session = launch(context, size: Self.wide)
        defer { session.close() }

        // No row is tapped: wide opens the first song with attempts by itself, on Medium.
        try await press("Scores", in: session)
        try await press("Easy, level 30", in: session)
        try await press("Play One, Easy, level 30", in: session)
        try await wait(for: "Go back", in: session)

        session.resize(to: CGSize(width: 600, height: 832))
        try await press("Go back", in: session)
        try await wait(for: "Play One, Easy, level 30", in: session)
        #expect(session.labels().labels.contains("Back to all songs"))
    }

    @Test("leaving gameplay started from Songs returns to Songs")
    func backToSongs() async throws {
        let context = try ScoresFixtures.makeContext()
        _ = try insertSongs(into: context)
        let session = launch(context, size: Self.wide)
        defer { session.close() }

        // Scores was open before, which must not matter.
        try await press("Scores", in: session)
        try await press("Songs", in: session)
        try await openSheet(of: "One", in: session)
        try await pressInSheet("Play Easy", in: session)
        try await press("Go back", in: session)
        try await wait(for: "Play One", in: session)
    }
}
#endif
