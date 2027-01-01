//
//  ScoresScreenTests.swift
//  VirgoTests
//
//  How the Scores screen behaves in a live window.
//

#if os(macOS)
import SwiftData
import SwiftUI
import Testing
@testable import Virgo

@Suite("Scores screen", .serialized)
@MainActor
struct ScoresScreenTests {
    private typealias Run = ScoresFixtures.Run

    private func list(_ rig: ScoresScreenRig) -> Bool { rig.labels.contains("Scores") }
    private func isOpen(_ title: String, _ rig: ScoresScreenRig) -> Bool {
        let badges = ["Preview \(title)", "Pause preview of \(title)", "No preview for \(title)"]
        return rig.labels.contains(where: badges.contains)
    }

    private func delete(_ song: Song, from context: ModelContext) async {
        #expect(await ServerSongStatusManager().deleteLocalSong(song, container: context.container))
    }

    // MARK: - Selection

    @Test("wide opens the first song with attempts; a row opens its song on the chart with the best score")
    func wideSelection() throws {
        let context = try ScoresFixtures.makeContext()
        let untouched = try ScoresFixtures.insertSong("Untouched", charts: [.init(.easy, 30)], into: context)
        let first = try ScoresFixtures.insertSong(
            "First", charts: [.init(.easy, 30, [Run(score: 90)])], into: context
        )
        let second = try ScoresFixtures.insertSong(
            "Second", charts: [.init(.easy, 30, [Run(score: 90)]), .init(.hard, 70, [Run(score: 120)])], into: context
        )
        let rig = ScoresScreenRig(songs: [untouched, first, second])
        defer { rig.close() }
        #expect(rig.model.selection.songID == first.persistentModelID)
        #expect(!rig.model.selection.showsDetail)

        try rig.press("Second, Rock Masters, Best score 120")
        #expect(rig.model.selection.songID == second.persistentModelID)
        #expect(rig.model.selection.chartID == ScoresFixtures.chart(.hard, of: second)?.persistentModelID)

        try rig.press("Easy, level 30")
        #expect(rig.model.selection.chartID == ScoresFixtures.chart(.easy, of: second)?.persistentModelID)
        #expect(rig.labels.contains("Best score 90"))
    }

    @Test("narrow shows the list, a row opens its detail, and back returns to the list")
    func narrowNavigation() throws {
        let context = try ScoresFixtures.makeContext()
        let song = try ScoresFixtures.insertSong("Song", charts: [.init(.easy, 30, [Run(score: 90)])], into: context)
        let rig = ScoresScreenRig(songs: [song], size: ScoresScreenRig.narrow)
        defer { rig.close() }
        #expect(list(rig) && !isOpen("Song", rig))

        try rig.press("Song, Rock Masters, Best score 90")
        #expect(isOpen("Song", rig) && !list(rig))

        try rig.press("Back to all songs")
        #expect(list(rig) && !isOpen("Song", rig))
    }

    @Test("a selection made outside opens that song and chart, also when another song was open")
    func outsideSelection() throws {
        let context = try ScoresFixtures.makeContext()
        let first = try ScoresFixtures.insertSong("First", charts: [.init(.easy, 30, [Run(score: 90)])], into: context)
        let second = try ScoresFixtures.insertSong(
            "Second", charts: [.init(.easy, 30, [Run(score: 90)]), .init(.hard, 70, [Run(score: 50)])], into: context
        )
        let hard = try #require(ScoresFixtures.chart(.hard, of: second))
        let wanted = ScoresSelection(
            songID: second.persistentModelID, chartID: hard.persistentModelID, showsDetail: true
        )
        for size in [ScoresScreenRig.wide, ScoresScreenRig.narrow] {
            let rig = ScoresScreenRig(songs: [first, second], size: size)
            defer { rig.close() }
            try rig.press("First, Rock Masters, Best score 90")
            rig.model.isActive = false
            _ = rig.labels

            rig.model.selection = wanted
            rig.model.isActive = true
            #expect(isOpen("Second", rig))
            #expect(rig.labels.contains("Best score 50"))
            #expect(rig.model.selection == wanted)
        }
    }

    // MARK: - States

    @Test("without attempts anywhere there is only the card, and Pick a beat asks for Songs")
    func noScores() throws {
        let context = try ScoresFixtures.makeContext()
        let untouched = try ScoresFixtures.insertSong("Untouched", charts: [.init(.easy, 30)], into: context)
        for songs in [[], [untouched]] {
            let rig = ScoresScreenRig(songs: songs)
            defer { rig.close() }
            #expect(rig.labels.contains("No scores yet"))
            #expect(!rig.labels.contains { $0.hasPrefix("Untouched") })
            try rig.press("Pick a beat")
            #expect(rig.beatPicks == 1)
        }
    }

    @Test("one practice run gives the list, and a chart without attempts offers exactly one Play")
    func noAttempts() async throws {
        let context = try ScoresFixtures.makeContext()
        let song = try ScoresFixtures.insertSong(
            "Song", charts: [.init(.easy, 30, [Run(score: 90, speed: 0.75)]), .init(.hard, 70)], into: context
        )
        let rig = ScoresScreenRig(songs: [song])
        defer { rig.close() }
        #expect(rig.labels.contains("Song, Rock Masters, No best score yet"))
        #expect(!rig.labels.contains { $0.hasPrefix("Best score") })

        try rig.press("Hard, level 70")
        #expect(rig.labels.contains("No attempts yet"))
        await rig.waitForPlay()
        #expect(rig.plays.map(\.label) == ["Play Song, Hard, level 70"])
    }

    @Test("Play passes the open chart")
    func play() async throws {
        let context = try ScoresFixtures.makeContext()
        let song = try ScoresFixtures.insertSong(
            "Song", charts: [.init(.easy, 30, [Run(score: 90)]), .init(.hard, 70, [Run(score: 50)])], into: context
        )
        let rig = ScoresScreenRig(songs: [song])
        defer { rig.close() }
        try rig.press("Hard, level 70")
        await rig.waitForPlay()
        try rig.press("Play Song, Hard, level 70")
        #expect(rig.played.map(\.persistentModelID) == [ScoresFixtures.chart(.hard, of: song)?.persistentModelID])
    }

    @Test("an unplayable chart gives its reason and its attempts, but no Play")
    func unplayable() throws {
        let context = try ScoresFixtures.makeContext()
        let song = try ScoresFixtures.insertSong(
            "Song", charts: [.init(.easy, 30, [Run(score: 90)]), .init(.hard, 70)], into: context
        )
        for chart in song.charts { try ScoresFixtures.makeUnplayable(chart) }
        try context.save()
        let rig = ScoresScreenRig(songs: [song])
        defer { rig.close() }
        #expect(rig.labels.contains(SongSheetFixtures.unplayableExplanation))
        #expect(rig.labels.contains { $0.hasPrefix("Best score 90, combo") })
        #expect(rig.plays.isEmpty)

        try rig.press("Hard, level 70")
        #expect(rig.labels.contains("No attempts yet"))
        #expect(rig.plays.isEmpty)
    }

    @Test("Play is disabled while the chart's timing is being checked", arguments: [0, 1])
    func checkingTiming(attempts: Int) throws {
        let context = try ScoresFixtures.makeContext()
        // Without an attempt anywhere no song would be open.
        let song = try ScoresFixtures.insertSong("Song", charts: [
            .init(.easy, 30, Array(repeating: Run(score: 90), count: attempts)), .init(.hard, 70, [Run(score: 9)])
        ], into: context)
        let easy = try #require(ScoresFixtures.chart(.easy, of: song))
        let selection = ScoresSelection(songID: song.persistentModelID, chartID: easy.persistentModelID)
        let content = ScoresContent(songs: [song], selection: selection, selectsDefault: false)
        let session = HostedAccessibilitySession(
            of: ScoresDetailView(
                detail: try #require(content.detail), practiceState: .loading,
                layout: ScoresLayout(size: ScoresScreenRig.wide), audioPlaybackService: AudioPlaybackService(),
                onSelectChart: { _ in }, onPlay: {}, onPreview: {}, onBack: {}
            ),
            viewport: CGSize(width: 774, height: 744)
        )
        defer { session.close() }
        let plays = session.frames().filter { $0.label == "Play Song, Easy, level 30" }
        #expect(plays.map(\.isEnabled) == [false])
    }

    // MARK: - Changes in the store

    @Test("an attempt saved while Scores is open is listed, and so is one saved before it returns")
    func newAttempt() async throws {
        let context = try ScoresFixtures.makeContext()
        let song = try ScoresFixtures.insertSong("Song", charts: [.init(.easy, 30, [Run(score: 90)])], into: context)
        let chart = try #require(song.charts.first)
        let rig = ScoresScreenRig(songs: [song])
        ScoresFixtures.record([Run(score: 120)], on: chart, in: context, now: Date())
        await rig.wait(for: "the new attempt is missing") { rig.labels.contains { $0.hasPrefix("2 attempts") } }
        let selection = rig.model.selection
        rig.close()

        // Gameplay replaced the whole screen in the meantime.
        ScoresFixtures.record([Run(score: 150)], on: chart, in: context, now: Date())
        let returned = ScoresScreenRig(songs: [song], selection: selection)
        defer { returned.close() }
        #expect(returned.labels.contains("3 attempts, oldest first. Best 150."))
        #expect(returned.model.selection == selection)
    }

    @Test("deleting the open song behind another screen falls back to the default, or to the list when narrow")
    func deletedBehindAnotherScreen() async throws {
        for size in [ScoresScreenRig.wide, ScoresScreenRig.narrow] {
            let context = try ScoresFixtures.makeContext()
            let kept = try ScoresFixtures.insertSong("Kept", charts: [.init(.easy, 30, [Run(score: 9)])], into: context)
            let gone = try ScoresFixtures.insertSong("Gone", charts: [.init(.easy, 30, [Run(score: 8)])], into: context)
            let rig = ScoresScreenRig(songs: [gone, kept], size: size)
            defer { rig.close() }
            try rig.press("Gone, Rock Masters, Best score 8")
            rig.model.isActive = false
            _ = rig.labels

            await delete(gone, from: context)
            rig.model.songs = [kept]
            _ = rig.labels
            rig.model.isActive = true
            let labels = rig.labels
            #expect(!labels.contains { $0.contains("Gone") })
            if size == ScoresScreenRig.wide {
                #expect(isOpen("Kept", rig))
                #expect(rig.model.selection.songID == kept.persistentModelID)
            } else {
                #expect(list(rig) && !isOpen("Kept", rig))
                #expect(rig.model.selection == ScoresSelection())
            }
        }
    }

    @Test("deleting the last song with attempts while it is open shows No scores yet, without a new song list")
    func deletedWhileOpen() async throws {
        let context = try ScoresFixtures.makeContext()
        let song = try ScoresFixtures.insertSong("Song", charts: [.init(.easy, 30, [Run(score: 9)])], into: context)
        let rig = ScoresScreenRig(songs: [song])
        defer { rig.close() }
        #expect(isOpen("Song", rig))
        await delete(song, from: context)
        await rig.wait(for: "the deleted song stayed") { rig.labels.contains("No scores yet") }
    }

    @Test("a deleted song never reaches Play or preview")
    func deletedSongIsNotPlayed() async throws {
        let context = try ScoresFixtures.makeContext()
        let song = try ScoresFixtures.insertSong(
            "Song", previewFilePath: "/tmp/none.wav", charts: [.init(.easy, 30, [Run(score: 9)])], into: context
        )
        let rig = ScoresScreenRig(songs: [song])
        defer { rig.close() }
        await rig.waitForPlay()
        // Behind another screen nothing reloads, so the old values stay drawn.
        rig.model.isActive = false
        _ = rig.labels
        await delete(song, from: context)
        try rig.press("Play Song, Easy, level 30")
        #expect(rig.played.isEmpty)
        try rig.press("Preview Song")
        #expect(rig.clipStarts == 0 && rig.audio.currentlyPlaying == nil)
    }

    @Test("a deleted chart never reaches Play; the song goes on with the others")
    func deletedChartIsNotPlayed() async throws {
        let context = try ScoresFixtures.makeContext()
        let song = try ScoresFixtures.insertSong(
            "Song", charts: [.init(.easy, 30, [Run(score: 9)]), .init(.hard, 70, [Run(score: 8)])], into: context
        )
        let rig = ScoresScreenRig(songs: [song])
        defer { rig.close() }
        await rig.waitForPlay()
        rig.model.isActive = false
        _ = rig.labels
        context.delete(try #require(ScoresFixtures.chart(.easy, of: song)))
        try context.save()
        try rig.press("Play Song, Easy, level 30")
        #expect(rig.played.isEmpty)

        rig.model.isActive = true
        let labels = rig.labels
        #expect(labels.contains("Play Song, Hard, level 70"))
        #expect(!labels.contains { $0.contains("Easy") }, "got \(labels)")
    }
}

// MARK: - While a delete is being saved

extension ScoresScreenTests {
    @Test("a slow delete does not block Scores, which shows a change once the delete is saved")
    func slowDelete() async throws {
        let context = try ScoresFixtures.makeContext()
        let gone = try ScoresFixtures.insertSong("Gone", charts: [.init(.easy, 30, [Run(score: 9)])], into: context)
        let kept = try ScoresFixtures.insertSong("Kept", charts: [.init(.easy, 30, [Run(score: 8)])], into: context)
        let rig = ScoresScreenRig(songs: [gone, kept])
        defer { rig.close() }
        #expect(isOpen("Gone", rig))

        try await whileDeleting(gone) {
            try rig.press("Kept, Rock Masters, Best score 8")
            #expect(isOpen("Gone", rig), "a song was read during the delete")
        }
        await rig.wait(for: "the reload never came") { self.isOpen("Kept", rig) }
        #expect(!rig.labels.contains { $0.contains("Gone") })
    }

    @Test("narrow keeps the list during a slow delete, and then opens the chosen song")
    func slowDeleteWhenNarrow() async throws {
        let context = try ScoresFixtures.makeContext()
        let songs = try [("First", 9), ("Second", 8), ("Third", 7)].map { title, score in
            try ScoresFixtures.insertSong(title, charts: [.init(.easy, 30, [Run(score: score)])], into: context)
        }
        let rig = ScoresScreenRig(songs: songs, size: ScoresScreenRig.narrow)
        defer { rig.close() }
        try rig.press("First, Rock Masters, Best score 9")
        #expect(isOpen("First", rig))
        try rig.press("Back to all songs")

        try await whileDeleting(songs[2]) {
            try rig.press("Second, Rock Masters, Best score 8")
            #expect(list(rig) && !isOpen("First", rig), "the previous song is shown")
        }
        await rig.wait(for: "the chosen song never opened") { self.isOpen("Second", rig) }
        #expect(!list(rig))
    }

    enum Reentry: CaseIterable {
        case row, trophyAfterBack, trophyWithOpenDetail
    }

    @Test("narrow keeps the list during a slow delete until the chosen chart is ready", arguments: Reentry.allCases)
    func slowDeleteWhenReopening(by reentry: Reentry) async throws {
        let context = try ScoresFixtures.makeContext()
        let song = try ScoresFixtures.insertSong(
            "Song", charts: [.init(.easy, 30, [Run(score: 20)]), .init(.hard, 70, [Run(score: 80)])], into: context
        )
        let other = try ScoresFixtures.insertSong("Other", charts: [.init(.easy, 30, [Run(score: 9)])], into: context)
        let hard = try #require(ScoresFixtures.chart(.hard, of: song)).persistentModelID
        let rig = ScoresScreenRig(songs: [song, other], size: ScoresScreenRig.narrow)
        defer { rig.close() }
        try rig.press("Song, Rock Masters, Best score 80")
        try rig.press("Easy, level 30")
        #expect(rig.labels.contains("Play Song, Easy, level 30"))
        if reentry != .trophyWithOpenDetail { try rig.press("Back to all songs") }
        if reentry != .row {
            rig.model.isActive = false
            _ = rig.labels
        }

        try await whileDeleting(other) {
            if reentry == .row {
                try rig.press("Song, Rock Masters, Best score 80")
            } else {
                rig.model.selection = ScoresSelection(songID: song.persistentModelID, chartID: hard, showsDetail: true)
                rig.model.isActive = true
            }
            #expect(list(rig) && !isOpen("Song", rig), "the previous chart is shown")
        }
        await rig.wait(for: "the chosen chart never opened") { rig.labels.contains("Play Song, Hard, level 70") }
        #expect(!list(rig))
    }

    @Test("narrow keeps the detail and its clip when the difficulty changes during a slow delete")
    func difficultyDuringSlowDelete() async throws {
        try await withClip(size: ScoresScreenRig.narrow) { rig, clip in
            try await rig.loadClip(clip)
            try await whileDeleting(rig.model.songs[1]) {
                try rig.press("Hard, level 70")
                #expect(isOpen("Clip", rig) && !list(rig), "the detail closed")
                #expect(rig.audio.isPlaying)
            }
            await rig.wait(for: "the other chart never opened") {
                rig.labels.contains { $0.hasPrefix("Play Clip, Hard") }
            }
            #expect(rig.audio.isPlaying && rig.clipStarts == 1)
        }
    }

    @Test("a playing clip can be paused while another song is being deleted")
    func pauseDuringSlowDelete() async throws {
        try await withClip(size: ScoresScreenRig.wide) { rig, clip in
            try await rig.loadClip(clip)
            #expect(rig.audio.isPlaying)
            try await whileDeleting(rig.model.songs[1]) {
                try rig.press("Pause preview of Clip")
                #expect(!rig.audio.isPlaying)
            }
            #expect(!rig.audio.isPlaying && rig.clipStarts == 1)
        }
    }

    @Test("Scores opened during a slow delete fills once the delete ends, also a failed one", arguments: [false, true])
    func openedDuringSlowDelete(fails: Bool) async throws {
        let context = try ScoresFixtures.makeContext()
        let song = try ScoresFixtures.insertSong("Song", charts: [.init(.easy, 30, [Run(score: 9)])], into: context)
        let other = try ScoresFixtures.insertSong("Other", charts: [.init(.easy, 30, [Run(score: 8)])], into: context)
        let rig = try await whileDeleting(other, fails: fails) { () -> ScoresScreenRig in
            let rig = ScoresScreenRig(songs: [song, other])
            #expect(!isOpen("Song", rig), "a song was read during the delete")
            // The tasks of the first render have to run while the delete still lasts.
            try await Task.sleep(for: .milliseconds(100))
            return rig
        }
        defer { rig.close() }
        await rig.wait(for: "the screen stayed empty") { self.isOpen("Song", rig) }
    }

    @Test("a difficulty tapped after another song's row during a slow delete keeps its song")
    func difficultyAfterAnotherRow() async throws {
        let context = try ScoresFixtures.makeContext()
        let songs = try [("First", 9), ("Second", 8), ("Third", 7)].map { title, score in
            try ScoresFixtures.insertSong(
                title, charts: [.init(.easy, 30, [Run(score: score)]), .init(.hard, 70, [Run(score: 1)])], into: context
            )
        }
        let rig = ScoresScreenRig(songs: songs)
        defer { rig.close() }
        try await whileDeleting(songs[2]) {
            try rig.press("Second, Rock Masters, Best score 8")
            try rig.press("Hard, level 70")
        }
        await rig.wait(for: "the last tap was lost") { rig.labels.contains("Play First, Hard, level 70") }
    }

    /// Runs `body` while the background delete of `song` is being saved.
    @discardableResult
    private func whileDeleting<Value>(
        _ song: Song,
        fails: Bool = false,
        _ body: () async throws -> Value
    ) async throws -> Value {
        let container = try #require(song.modelContext).container
        let (started, permission) = (DispatchSemaphore(value: 0), DispatchSemaphore(value: 0))
        let manager = ServerSongStatusManager(saveContext: { context in
            started.signal()
            _ = permission.wait(timeout: .now() + 10)
            if fails { throw CocoaError(.fileWriteUnknown) }
            try context.save()
        })
        let deletion = Task { await manager.deleteLocalSong(song, container: container) }
        let hasStarted = await SongSheetHostedSupport.waitUntil { started.wait(timeout: .now()) == .success }
        #expect(hasStarted, "the delete never started")
        let result: Result<Value, Error>
        do { result = .success(try await body()) } catch { result = .failure(error) }
        permission.signal()
        #expect(await deletion.value != fails)
        return try result.get()
    }
}

// MARK: - Preview

extension ScoresScreenTests {
    enum LeavingTheBadge: CaseIterable {
        case anotherSong, backToTheList, anotherScreen
    }

    @Test(
        "a clip, playing or still loading, stops when its badge goes",
        arguments: LeavingTheBadge.allCases, [false, true]
    )
    func previewStops(reason: LeavingTheBadge, loaded: Bool) async throws {
        let size = reason == .backToTheList ? ScoresScreenRig.narrow : ScoresScreenRig.wide
        try await withClip(size: size) { rig, clip in
            if loaded {
                try await rig.loadClip(clip)
                #expect(rig.audio.isPlaying)
            }
            switch reason {
            case .anotherSong: try rig.press("Other, Rock Masters, Best score 9")
            case .backToTheList: try rig.press("Back to all songs")
            case .anotherScreen: rig.model.isActive = false
            }
            _ = rig.labels
            if !loaded { try await rig.loadClip(clip) }
            #expect(!rig.audio.isPlaying && rig.audio.currentlyPlaying == nil)
            #expect(rig.clipStarts == (loaded ? 1 : 0))
        }
    }

    @Test(
        "a clip, playing or still loading, stops when the last song with attempts is deleted",
        arguments: [ScoresScreenRig.wide, ScoresScreenRig.narrow], [false, true]
    )
    func previewStopsWithoutScores(size: CGSize, loaded: Bool) async throws {
        try await withClip(size: size, attempts: []) { rig, clip in
            if loaded {
                try await rig.loadClip(clip)
                #expect(rig.audio.isPlaying)
            }
            let other = rig.model.songs[1]
            await delete(other, from: try #require(other.modelContext))
            await rig.wait(for: "the detail stayed") { rig.labels.contains("No scores yet") }
            if !loaded { try await rig.loadClip(clip) }
            #expect(list(rig), "the heading is gone")
            #expect(!rig.audio.isPlaying && rig.audio.currentlyPlaying == nil)
            #expect(rig.clipStarts == (loaded ? 1 : 0))
        }
    }

    @Test("a clip goes on when the difficulty changes", arguments: [false, true])
    func previewGoesOn(loaded: Bool) async throws {
        try await withClip(size: ScoresScreenRig.wide) { rig, clip in
            if loaded { try await rig.loadClip(clip) }
            try rig.press("Hard, level 70")
            if !loaded { try await rig.loadClip(clip) }
            #expect(rig.audio.isPlaying && rig.clipStarts == 1)
            #expect(rig.labels.contains("Pause preview of Clip"))
        }
    }

    /// Scores with the clip of its open song requested, but not loaded yet.
    private func withClip(
        size: CGSize,
        attempts: [Run] = [Run(score: 90)],
        _ body: (ScoresScreenRig, _ path: String) async throws -> Void
    ) async throws {
        let clip = try AudioPlaybackServiceTests().makeTemporaryWAVPath(durationSeconds: 1)
        defer { try? FileManager.default.removeItem(atPath: clip) }
        let context = try ScoresFixtures.makeContext()
        let song = try ScoresFixtures.insertSong(
            "Clip", previewFilePath: clip, charts: [.init(.easy, 30, attempts), .init(.hard, 70)], into: context
        )
        let other = try ScoresFixtures.insertSong("Other", charts: [.init(.easy, 30, [Run(score: 9)])], into: context)
        let rig = ScoresScreenRig(
            songs: [song, other], size: size,
            selection: ScoresSelection(songID: song.persistentModelID, showsDetail: true)
        )
        defer { rig.close() }
        try rig.press("Preview Clip")
        await rig.waitForClipRequest(clip)
        try await body(rig, clip)
    }

    // MARK: - Accessibility

    @Test("the strip and each attempt are one element, and icon buttons have their name as tooltip")
    func accessibility() async throws {
        let context = try ScoresFixtures.makeContext()
        let song = try ScoresFixtures.insertSong(
            "Song", previewFilePath: "/tmp/none.wav",
            charts: [.init(.easy, 30, [Run(score: 128_450), Run(score: 96_420, speed: 0.75)])],
            into: context, now: Date()
        )
        let rig = ScoresScreenRig(
            songs: [song], size: ScoresScreenRig.narrow,
            selection: ScoresSelection(songID: song.persistentModelID, showsDetail: true)
        )
        defer { rig.close() }
        await rig.waitForPlay()
        let elements = rig.session.frames()
        #expect(elements.filter { $0.label == "2 attempts, oldest first. Best 128,450. 1 practice run." }.count == 1)
        #expect(elements.filter { $0.label.contains(", combo ") }.map(\.label) == [
            "Score 96,420, combo 100×, accuracy 90%, practice, speed 75%, 1 hour ago",
            "Best score 128,450, combo 100×, accuracy 90%, speed 100%, Yesterday"
        ])
        for name in ["Play Song, Easy, level 30", "Preview Song", "Back to all songs"] {
            #expect(elements.first { $0.label == name }?.help == name)
        }
    }
}
#endif
