//
//  ScoresScreenRenderTests.swift
//  VirgoTests
//
//  Renders of the Scores screen for the boards of VIRGO-43, and that everything fits.
//  Sizes are the space above the dock.
//

#if os(macOS)
import SwiftData
import SwiftUI
import Testing
@testable import Virgo

@Suite("Scores screen renders", .serialized)
@MainActor
struct ScoresScreenRenderTests {
    private typealias Run = ScoresFixtures.Run

    private static let five = [
        Run(score: 58_640, combo: 87, accuracy: 78), Run(score: 96_870, combo: 120, accuracy: 84),
        Run(score: 74_200, speed: 0.75, combo: 141, accuracy: 93), Run(score: 121_300, combo: 164, accuracy: 89),
        Run(score: 128_450, combo: 198, accuracy: 91)
    ]
    /// The best run is older than the ten that are kept.
    private static let ten = [
        Run(score: 128_450 + 20_000, combo: 210, accuracy: 95),
        Run(score: 58_640, combo: 87, accuracy: 78), Run(score: 64_300, speed: 0.5, combo: 92, accuracy: 80),
        Run(score: 91_020, combo: 118, accuracy: 84), Run(score: 96_870, combo: 120, accuracy: 84),
        Run(score: 74_200, speed: 0.75, combo: 141, accuracy: 93), Run(score: 121_300, combo: 164, accuracy: 89),
        Run(score: 88_310, speed: 1.25, combo: 133, accuracy: 86), Run(score: 109_640, combo: 150, accuracy: 88),
        Run(score: 131_900, atFullSpeed: false, combo: 202, accuracy: 94),
        Run(score: 118_200, combo: 171, accuracy: 90)
    ]
    private static let practice = [
        Run(score: 40_310, speed: 0.5, combo: 66, accuracy: 79),
        Run(score: 71_050, speed: 0.75, combo: 102, accuracy: 85),
        Run(score: 96_420, speed: 0.75, combo: 131, accuracy: 88)
    ]

    /// The boards' songs, Thunder Beat with these runs on Medium.
    private static func boardSongs(medium: [Run]) throws -> [Song] {
        let context = try ScoresFixtures.makeContext()
        let now = Date()
        func song(
            _ title: String, _ artist: String, _ bpm: Double, _ charts: [ScoresFixtures.ChartRuns]
        ) throws -> Song {
            let song = try ScoresFixtures.insertSong(
                title, artist: artist, bpm: bpm, previewFilePath: "/tmp/preview.m4a",
                charts: charts, into: context, now: now
            )
            song.serverSongId = title
            return song
        }
        let songs = try [
            song("Thunder Beat", "Rock Masters", 140, [
                .init(.easy, 30, [Run(score: 90_000)]), .init(.medium, 50, medium), .init(.hard, 70), .init(.expert, 90)
            ]),
            song("Blast Beat Fury", "Metal Gods", 180, [.init(.hard, 75, [Run(score: 86_120)])]),
            song("Jazz Groove", "Smooth Collective", 120, [.init(.easy, 25, [Run(score: 204_900)])]),
            song("Electronic Pulse", "Digital Beats", 128, [.init(.easy, 35, [Run(score: 97_300)])]),
            song("Latin Rhythm", "Salsa Kings", 110, [.init(.medium, 45)]),
            song("Progressive Complex", "Time Masters", 160, [.init(.expert, 95, [Run(score: 61_780)])]),
            song("Hip Hop Foundation", "Beat Makers", 95, [.init(.easy, 20, [Run(score: 143_010)])])
        ]
        try context.save()
        return songs
    }

    private func selection(
        _ difficulty: Difficulty, of song: Song, showsDetail: Bool = true
    ) throws -> ScoresSelection {
        ScoresSelection(
            songID: song.persistentModelID,
            chartID: try #require(ScoresFixtures.chart(difficulty, of: song)).persistentModelID,
            showsDetail: showsDetail
        )
    }

    private func render(
        _ name: String, _ songs: [Song], _ size: CGSize, _ difficulty: Difficulty = .medium,
        showsDetail: Bool = true, isPlayable: Bool = true
    ) async throws {
        let rig = ScoresScreenRig(
            songs: songs, size: size,
            selection: try selection(difficulty, of: songs[0], showsDetail: showsDetail)
        )
        defer { rig.close() }
        if showsDetail, isPlayable { await rig.waitForPlay() }
        try rig.snapshot(name)
    }

    @Test("the boards at every size")
    func boards() async throws {
        let five = try Self.boardSongs(medium: Self.five)
        let ten = try Self.boardSongs(medium: Self.ten)
        let practice = try Self.boardSongs(medium: Self.practice)
        try await render("update-1280", five, ScoresScreenRig.wide)
        try await render("1-ten", ten, ScoresScreenRig.wide)
        try await render("2-practice", practice, ScoresScreenRig.wide)
        try await render("3-no-attempts", five, ScoresScreenRig.wide, .expert)
        let unplayable = try Self.boardSongs(medium: Self.five)
        try ScoresFixtures.makeUnplayable(#require(ScoresFixtures.chart(.medium, of: unplayable[0])))
        try await render("5-unplayable", unplayable, ScoresScreenRig.wide, isPlayable: false)
        try await render("6-mac-window", five, CGSize(width: 1024, height: 452))
        try await render("7-portrait", five, CGSize(width: 834, height: 1106))
        try await render("8-narrow-520", five, CGSize(width: 520, height: 744))
        try await render("9-list-390", five, ScoresScreenRig.narrow, showsDetail: false)
        try await render("10-ten-390", ten, ScoresScreenRig.narrow)
        try await render("11-no-attempts-390", five, ScoresScreenRig.narrow, .expert)
    }

    @Test("no scores at all")
    func noScores() throws {
        for (name, size) in [("4-no-scores", ScoresScreenRig.wide), ("12-no-scores-390", ScoresScreenRig.narrow)] {
            let rig = ScoresScreenRig(songs: [], size: size)
            defer { rig.close() }
            try rig.snapshot(name)
        }
    }

    @Test("in the default Mac window Play, the switch, the strip and the first attempt need no scrolling")
    func macWindowShowsTheFirstAttempt() async throws {
        let songs = try Self.boardSongs(medium: Self.five)
        let rig = ScoresScreenRig(
            songs: songs, size: CGSize(width: 1024, height: 452), selection: try selection(.medium, of: songs[0])
        )
        defer { rig.close() }
        let window = rig.session.hostingWindowFrame
        let elements = rig.session.frames()
        for name in ["Play Thunder Beat", "Medium, level 50", "5 attempts", "Best score 128,450, combo"] {
            let element = try #require(elements.first { $0.label.hasPrefix(name) }, "\(name) is missing")
            #expect(window.contains(element.frame), "\(name): \(element.frame) in \(window)")
        }
    }

    @Test("the best score lies over the card's edge only beside the list, where there is room for it")
    func arrangement() {
        func arrangement(_ width: CGFloat) -> ScoresLayout.Arrangement {
            ScoresLayout(size: CGSize(width: width, height: 744)).arrangement
        }
        #expect(arrangement(792) == .medium)
        #expect(arrangement(799) == .medium)
        #expect(arrangement(1280) == .wide)
    }

    @Test(
        "the four levels share one row in iPad portrait, and take two at 390pt",
        arguments: [(CGSize(width: 834, height: 1106), 1), (ScoresScreenRig.narrow, 2)]
    )
    func difficultyRows(size: CGSize, rows: Int) throws {
        let songs = try Self.boardSongs(medium: Self.five)
        let rig = ScoresScreenRig(songs: songs, size: size, selection: try selection(.medium, of: songs[0]))
        defer { rig.close() }
        let segments = rig.session.frames().filter { $0.identifier.hasPrefix("scoresDifficulty") }
        #expect(segments.count == 4)
        #expect(Set(segments.map { $0.frame.midY.rounded() }).count == rows, "\(segments.map(\.frame))")
    }

    /// The switch of `longContent` is too wide to have the sticker beside it, this one is not.
    @Test("the best score stays in the window", arguments: [390, 792, 799, 800, 1180, 1280] as [CGFloat])
    func bestScoreFits(width: CGFloat) async throws {
        let songs = try Self.boardSongs(medium: Self.five)
        let rig = ScoresScreenRig(
            songs: songs, size: CGSize(width: width, height: 744), selection: try selection(.medium, of: songs[0])
        )
        defer { rig.close() }
        let window = rig.session.hostingWindowFrame
        let sticker = try #require(rig.session.frames().first { $0.label == "Best score 128,450" })
        #expect(
            sticker.frame.minX >= window.minX && sticker.frame.maxX <= window.maxX, "\(sticker.frame) in \(window)"
        )
    }

    @Test("long content fits and nothing overlaps", arguments: [320, 700, 799, 800, 1180] as [CGFloat])
    func longContent(width: CGFloat) async throws {
        let context = try ScoresFixtures.makeContext()
        let runs = [
            Run(score: 9_876_543, combo: 9_999, accuracy: 100), Run(score: 8_765_432, atFullSpeed: false, combo: 1_234)
        ]
        let song = try ScoresFixtures.insertSong(
            SongSheetFixtures.longContentTitle, artist: SongSheetFixtures.longContentTitle,
            charts: [
                .init(.easy, 30), .init(.easy, 35), .init(.medium, 50), .init(.hard, 70), .init(.hard, 75),
                .init(.expert, 99, runs)
            ],
            into: context, now: Date()
        )
        let rig = ScoresScreenRig(
            songs: [song], size: CGSize(width: width, height: 744),
            selection: ScoresSelection(songID: song.persistentModelID, showsDetail: true)
        )
        defer { rig.close() }
        await rig.waitForPlay()
        try rig.snapshot("long-\(Int(width))")

        let window = rig.session.hostingWindowFrame
        let elements = rig.session.frames().filter { !$0.label.isEmpty && $0.label != "Difficulty" }
        for element in elements {
            #expect(
                element.frame.minX >= window.minX - 1 && element.frame.maxX <= window.maxX + 1,
                "\(element.label) is \(element.frame) in \(window)"
            )
        }
        for (index, element) in elements.enumerated() {
            for other in elements.dropFirst(index + 1) {
                let overlap = element.frame.intersection(other.frame)
                #expect(
                    overlap.isNull || min(overlap.width, overlap.height) <= 4,
                    "\(element.label) and \(other.label) overlap by \(overlap)"
                )
            }
        }
        let segments = elements.map(\.identifier).filter { $0.hasPrefix("scoresDifficulty") }
        #expect(segments.count == 6 && Set(segments).count == 6, "\(segments)")
    }
}
#endif
