//
//  RhythmImportTests.swift
//  VirgoTests
//

import Foundation
import SwiftData
import Testing
@testable import Virgo

@Suite("Rhythm Import", .serialized)
@MainActor
struct RhythmImportTests {
    @Test("failed local import rolls back the inserted graph before a later save")
    func failedLocalImportRollsBackInsertedGraph() throws {
        let testContainer = TestContainer.isolatedContainer()
        let context = testContainer.context
        let folder = try makeVoiceScopedDurationFixtureFolder()

        #expect(throws: TestFailure.saveFailed) {
            try LocalDTXFixtureImporter.importSongResult(
                from: folder,
                into: context,
                save: { _ in throw TestFailure.saveFailed }
            )
        }

        #expect(!context.hasChanges)
        context.insert(Song(
            title: "Unrelated", artist: "Tester", bpm: 120, duration: "1:00", genre: "Manual"
        ))
        try context.save()

        let reopened = ModelContext(testContainer.container)
        let songs = try reopened.fetch(FetchDescriptor<Song>())
        #expect(songs.map(\.title) == ["Unrelated"])
        #expect(try reopened.fetch(FetchDescriptor<Chart>()).isEmpty)
        #expect(try reopened.fetch(FetchDescriptor<Note>()).isEmpty)
        #expect(try reopened.fetch(FetchDescriptor<ChartControlEvent>()).isEmpty)
    }

    @Test("valid DTX projection carries exact metadata and canonical note/control timing")
    func validProjectionCarriesCanonicalTiming() throws {
        let chartData = try DTXFileParser.parseChartMetadata(from: """
        #TITLE: Variable Meter
        #ARTIST: Tester
        #BPM: 120
        #DLEVEL: 55
        #VIRGO_TIME_SIGNATURE: 6/8
        #VIRGO_CONTROL: 1
        #00102: 0.5
        #00001: 0001
        #00012: 01000000
        #00122: 00160000
        #00113: 00000100
        """)

        let projection = try chartData.persistenceProjection()

        #expect(projection.timeSignature == .sixEight)
        #expect(projection.chartMetadata.timeSignature == .sixEight)
        #expect(projection.chartMetadata.timingStatus == .valid)
        let expectedAnchor = try RhythmSourceAnchor(
            measureIndex: 0,
            gridPosition: 1,
            gridSize: 2
        )
        #expect(projection.chartMetadata.bgmStartAnchor == expectedAnchor)
        #expect(projection.warning == nil)

        #expect(projection.notes.count == 2)
        #expect(projection.notes[0].normalizedMeasureIndex == 0)
        #expect(projection.notes[0].normalizedAbsoluteTick == 0)
        #expect(projection.notes[0].normalizedTickWithinMeasure == 0)
        #expect(projection.notes[0].normalizedTicksPerMeasure == 12)
        // The only later playable onset is in the lower voice, so it cannot
        // provide duration evidence for this terminal upper-voice note.
        #expect(projection.notes[0].visualDurationCandidate == nil)
        #expect(projection.notes[1].normalizedMeasureIndex == 1)
        #expect(projection.notes[1].normalizedAbsoluteTick == 16)
        #expect(projection.notes[1].normalizedTickWithinMeasure == 4)
        #expect(projection.notes[1].normalizedTicksPerMeasure == 8)
        #expect(projection.notes[1].visualDurationCandidate == nil)

        #expect(projection.controls.count == 1)
        #expect(projection.controls[0].normalizedMeasureIndex == 1)
        #expect(projection.controls[0].normalizedAbsoluteTick == 14)
        #expect(projection.controls[0].normalizedTickWithinMeasure == 2)
        #expect(projection.controls[0].normalizedTicksPerMeasure == 8)
    }

    @Test("timing-fatal DTX projection retains identity and clears canonical timing")
    func fatalProjectionRetainsIdentityWithoutCanonicalTiming() throws {
        let chartData = try DTXFileParser.parseChartMetadata(from: """
        #TITLE: Fatal Timing
        #ARTIST: Tester
        #BPM: 120
        #DLEVEL: 55
        #VIRGO_CONTROL: 1
        #00102: 0
        #00112: 0100
        #00122: 0016
        """)

        let projection = try chartData.persistenceProjection()

        #expect(projection.chartMetadata.timingStatus == .fatal)
        #expect(projection.warning != nil)
        #expect(projection.notes.count == 1)
        #expect(projection.notes[0].sourceLaneID == "12")
        #expect(projection.notes[0].sourceNoteID == "01")
        #expect(projection.notes[0].sourceGridPosition == 0)
        #expect(projection.notes[0].sourceGridSize == 2)
        #expect(projection.notes[0].interval == .quarter)
        #expect(projection.notes[0].visualDurationCandidate == nil)
        #expect(projection.notes[0].normalizedMeasureIndex == nil)
        #expect(projection.notes[0].normalizedAbsoluteTick == nil)
        #expect(projection.notes[0].normalizedTickWithinMeasure == nil)
        #expect(projection.notes[0].normalizedTicksPerMeasure == nil)

        #expect(projection.controls.count == 1)
        #expect(projection.controls[0].sourceLaneID == "22")
        #expect(projection.controls[0].sourceNoteID == "16")
        #expect(projection.controls[0].normalizedMeasureIndex == nil)
        #expect(projection.controls[0].normalizedAbsoluteTick == nil)
        #expect(projection.controls[0].normalizedTickWithinMeasure == nil)
        #expect(projection.controls[0].normalizedTicksPerMeasure == nil)
    }

    @Test("cross-voice onset does not shorten an exact terminal upper-voice duration")
    func crossVoiceOnsetDoesNotShortenTerminalUpperVoiceDuration() async throws {
        let folder = try makeVoiceScopedDurationFixtureFolder()
        let testContainer = TestContainer.isolatedContainer()
        let context = testContainer.context
        let song = try LocalDTXFixtureImporter.importSong(from: folder, into: context)
        let chart = try #require(song.charts.first)

        let viewModel = GameplayViewModel(
            chart: chart,
            metronome: GameplayViewModelTestHarness.createTestMetronome()
        )
        defer { viewModel.cleanup() }
        await viewModel.loadChartData()
        let snapshot = try #require(viewModel.cachedRhythmRuntime.layoutSnapshot)
        let upperNotes = snapshot.notes.filter { $0.sourceLaneID == "12" || $0.sourceLaneID == "11" }

        #expect(upperNotes.count == 2)
        let measureDuration = try #require(snapshot.measures.first?.durationTicks)
        #expect(upperNotes.allSatisfy { $0.durationTicks == measureDuration })
        #expect(upperNotes.allSatisfy { $0.rhythm.baseInterval == .full })
        #expect(upperNotes.allSatisfy { $0.rhythm.support == .supported })
        guard case let .warning(warningCodes) = snapshot.measures.first?.engravingSupport else {
            Issue.record("Expected the unresolved lower voice to mark its measure warning-only")
            return
        }
        #expect(warningCodes.contains(.indeterminateTerminalDuration))

        await viewModel.setupGameplay(loadPersistedSpeed: false)
        let engraved = try #require(viewModel.cachedEngravedNotation)
        let expectedUpperEventIDs = Set(upperNotes.map(\.eventID))
        let upperHeads = engraved.noteHeads.filter {
            expectedUpperEventIDs.contains(RhythmEventID(rawValue: $0.noteID))
        }
        #expect(Set(upperHeads.map(\.noteID)) == Set(expectedUpperEventIDs.map(\.rawValue)))
        #expect(upperHeads.count == expectedUpperEventIDs.count)
        let upperHeadIDs = Set(upperHeads.map(\.noteID))
        #expect(engraved.stems.allSatisfy {
            upperHeadIDs.isDisjoint(with: $0.noteIDs)
        })
        #expect(engraved.beams.allSatisfy {
            upperHeadIDs.isDisjoint(with: $0.noteIDs)
        })
        #expect(engraved.flags.allSatisfy { !upperHeadIDs.contains($0.noteID) })
        #expect(engraved.rhythmDots.allSatisfy { dot in
            guard case let .note(noteID) = dot.source else { return true }
            return !upperHeadIDs.contains(noteID)
        })
        // Rhythm warnings are app-owned annotations now — built alongside
        // the engraving, never inside it.
        let warnings = viewModel.notationPresentation?.annotations.rhythmWarnings ?? []
        #expect(warnings.count == 1)
        #expect(warnings.first?.codes == [.indeterminateTerminalDuration])
        #expect(engraved.tuplets.allSatisfy { tuplet in
            Set(tuplet.memberNoteIDs).isDisjoint(with: upperHeadIDs)
        })
    }

    @Test("malformed explicit feel remains visible but disables practice")
    func malformedExplicitFeelDisablesPractice() async throws {
        let chartData = try DTXFileParser.parseChartMetadata(from: """
        #TITLE: Malformed Feel
        #ARTIST: Tester
        #BPM: 120
        #DLEVEL: 70
        #VIRGO_TIME_SIGNATURE: 6/8
        #VIRGO_FEEL: swing-ish
        #00012: 01
        """)
        let projection = try chartData.persistenceProjection()
        let chart = Chart(difficulty: .hard, level: 70, timeSignature: projection.timeSignature)
        try chart.setRhythmMetadata(projection.chartMetadata)
        chart.notes = projection.notes.map { $0.makeNote(for: chart) }

        #expect(projection.timeline == nil)
        #expect(projection.chartMetadata.timingStatus == .fatal)
        #expect(projection.chartMetadata.diagnostics.map(\.code) == [.malformedFeel])
        #expect(projection.notes.first?.normalizedMeasureIndex == nil)

        // The imported chart reaches the song sheet as a row that cannot
        // start: no Play action, the chip wording, the long reason unchanged.
        let state = ChartPracticeState.resolve(chart: chart)
        #expect(!state.isPracticeEnabled)
        #expect(state.chipText?.hasPrefix("Can't play: ") == true)
        #expect(state.reason?.contains("feel declaration is malformed") == true)
        #expect(state.accessibilityExplanation.contains("Practice unavailable"))

        #if os(macOS)
        #expect(try await hostedRowCannotStart(chart: chart))
        #endif
    }

    #if os(macOS)
    /// Mounts the sheet row for an unplayable chart and clicks everything
    /// that is not Play; returns true when `onPlay` was never reached.
    private func hostedRowCannotStart(chart: Chart) async throws -> Bool {
        try await TestSetup.withTestSetup { () -> Bool in
            TestContainer.keepActiveStoreAlive()
            var played: [Chart] = []
            let inserted = try SongSheetFixtures.insertSong(charts: [chart])
            let content = SongSheetContent(song: inserted.song)
            let entry = try #require(content.charts.first { $0.difficulty == .hard })
            let viewport = CGSize(width: 560, height: 96)
            let canvas = SongSheetChartRow(
                entry: entry,
                chart: chart,
                onPlay: { played.append(chart) },
                onScores: {}
            )
            .frame(width: viewport.width, height: viewport.height)
            .toyboxSurface()
            let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: viewport)
            defer { window.orderOut(nil) }

            let frames = SongSheetHostedSupport.waitFor(window: window, hostingView: hostingView) { frames in
                frames.contains { $0.label.hasPrefix("Practice unavailable") }
            }
            try #require(
                frames.contains { $0.label.hasPrefix("Practice unavailable") },
                "the unavailable-practice row never rendered"
            )
            #expect(!frames.contains { $0.label == "Play Hard" })
            let level = try #require(
                frames.first(where: { $0.label == "Level 70" }),
                "missing row element Level 70"
            )
            let difficulty = try #require(
                frames.first(where: { $0.value == "Hard" }),
                "missing row element Hard"
            )
            for element in [level, difficulty] {
                SongSheetHostedSupport.click(element.frame, in: window, viewport: viewport)
            }
            return played.isEmpty
        }
    }
    #endif

    private enum TestFailure: Error, Equatable {
        case saveFailed
    }

    private func makeVoiceScopedDurationFixtureFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("virgo-rhythm-voice-duration-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try """
        #TITLE: Voice-scoped durations
        #L1LABEL: BASIC
        #L1FILE: first.dtx
        """.write(to: folder.appendingPathComponent("SET.def"), atomically: true, encoding: .utf8)
        try """
        #TITLE: Voice-scoped durations
        #ARTIST: Tester
        #BPM: 120
        #DLEVEL: 40
        #00012: 0100000000000000
        #00011: 0200000000000000
        #00013: 0003000000000000
        """.write(to: folder.appendingPathComponent("first.dtx"), atomically: true, encoding: .utf8)
        return folder
    }
}
