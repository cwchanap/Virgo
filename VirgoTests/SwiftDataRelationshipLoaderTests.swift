//
//  SwiftDataRelationshipLoaderTests.swift
//  VirgoTests
//
//  Created by Claude Code on 4/8/2025.
//

import Testing
import SwiftData
import SwiftUI
import Foundation
@testable import Virgo

@Suite("SwiftData Relationship Loader Tests", .serialized)
@MainActor
struct SwiftDataRelationshipLoaderTests {

    @Test("SongRelationshipData initializes with default values")
    func testSongRelationshipDataInitialization() {
        let data = SongRelationshipData(
            chartCount: 0,
            charts: [],
            availableDifficulties: []
        )

        #expect(data.chartCount == 0)
        #expect(data.charts.isEmpty)
        #expect(data.availableDifficulties.isEmpty)
    }

    @Test("Server song loader lists the levels a song has and counts its audio in the size")
    func testServerSongRelationshipDataLevelsAndSize() async throws {
        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context
            let serverSong = ServerSong(
                songId: "sized", title: "Sized", artist: "Artist", bpm: 120,
                charts: [
                    ServerChart(difficulty: "easy", difficultyLabel: "BASIC", level: 20,
                                filename: "bas.dtx", size: 100),
                    ServerChart(difficulty: "expert", difficultyLabel: "MASTER", level: 80,
                                filename: "mas.dtx", size: 200)
                ],
                hasBGM: true, hasPreview: false, bgmSize: 1000, previewSize: 50
            )
            context.insert(serverSong)
            try context.save()

            let data = ServerSongRelationshipLoader.relationshipData(for: serverSong)

            #expect(data.availableLevels == [.easy, .expert])
            #expect(data.totalSize == 1300, "A preview the song does not offer is not counted")
        }
    }

    @Test("ChartRelationshipData initializes with default values")
    func testChartRelationshipDataInitialization() {
        let data = ChartRelationshipData(
            notesCount: 0,
            notes: [],
            measureCount: 1
        )

        #expect(data.notesCount == 0)
        #expect(data.notes.isEmpty)
        #expect(data.measureCount == 1)
    }

    @Test("BaseSwiftDataRelationshipLoader initializes correctly")
    func testBaseLoaderInitialization() async throws {
        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context
            let mockSong = TestModelFactory.createSong(in: context)
            let defaultData = SongRelationshipData(
                chartCount: 0,
                charts: [],
                availableDifficulties: []
            )

            let loader = BaseSwiftDataRelationshipLoader(
                model: mockSong,
                defaultData: defaultData
            ) { _ in
                return defaultData
            }

            // Wait for loading to complete
            let loadingCompleted = await CombineTestUtilities.waitForLoading(
                object: loader,
                isLoadingKeyPath: \.isLoading,
                timeout: 1.0
            )

            #expect(loadingCompleted, "Loading should complete")
            #expect(loader.relationshipData.chartCount == 0)
            #expect(loader.isLoading == false)
        }
    }

    @Test("SongRelationshipLoader computes chart count and sorted difficulties")
    func testSongRelationshipLoaderComputedData() async throws {
        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context

            let song = TestModelFactory.createSong(in: context, title: "Loader Song", artist: "Loader Artist")
            let hardChart = TestModelFactory.createChart(in: context, difficulty: .hard, song: song)
            let easyChart = TestModelFactory.createChart(in: context, difficulty: .easy, song: song)
            let duplicateEasyChart = TestModelFactory.createChart(in: context, difficulty: .easy, song: song)

            let noteA = TestModelFactory.createNote(
                in: context,
                interval: .quarter,
                noteType: .snare,
                measureNumber: 2,
                measureOffset: 0.0,
                chart: hardChart
            )
            let noteB = TestModelFactory.createNote(
                in: context,
                interval: .eighth,
                noteType: .bass,
                measureNumber: 5,
                measureOffset: 0.5,
                chart: easyChart
            )

            hardChart.notes = [noteA]
            easyChart.notes = [noteB]
            duplicateEasyChart.notes = []
            song.charts = [hardChart, easyChart, duplicateEasyChart]
            try context.save()

            let loader = SongRelationshipLoader(song: song)
            await loader.loadRelationshipData()
            // The await alone does not prove publication: the queued
            // auto-start load can supersede this one (cancelling it before
            // it publishes and starting a replacement). Wait until a
            // populated snapshot has actually been published.
            let published = await TestHelpers.waitFor(
                condition: { loader.relationshipData.chartCount == 3 && loader.isLoading == false },
                timeout: 1.5,
                checkInterval: 0.01
            )
            #expect(published)

            #expect(loader.relationshipData.chartCount == 3)
            #expect(loader.relationshipData.charts.count == 3)
            #expect(loader.relationshipData.availableDifficulties == [.easy, .hard])
            #expect(loader.isLoading == false)
            loader.stopObserving()
        }
    }

    // A card can load while its song is deleted in the background. The song still looks
    // alive (`isDeleted == false`), and reading its charts ends the app.
    @Test("a song deleted by a background context loads nothing")
    func songDeletedInBackgroundLoadsNothing() async throws {
        try await TestSetup.withTestSetup {
            TestContainer.keepActiveStoreAlive()
            let context = TestContainer.shared.context
            let song = TestModelFactory.createSong(in: context)
            song.charts = [TestModelFactory.createChart(in: context, difficulty: .easy, song: song)]
            try context.save()
            #expect(SongRelationshipLoader.relationshipData(for: song).availableDifficulties == [.easy])

            #expect(await ServerSongStatusManager().deleteLocalSong(song, container: TestContainer.shared.container))

            #expect(SongRelationshipLoader.relationshipData(for: song).charts.isEmpty)
        }
    }

    @Test("ChartRelationshipLoader computes notes count and measure count")
    func testChartRelationshipLoaderComputedData() async throws {
        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context

            let song = TestModelFactory.createSong(in: context)
            let chart = TestModelFactory.createChart(in: context, difficulty: .medium, song: song)

            let note1 = TestModelFactory.createNote(
                in: context,
                interval: .quarter,
                noteType: .bass,
                measureNumber: 1,
                measureOffset: 0.0,
                chart: chart
            )
            let note2 = TestModelFactory.createNote(
                in: context,
                interval: .eighth,
                noteType: .snare,
                measureNumber: 4,
                measureOffset: 0.5,
                chart: chart
            )

            chart.notes = [note1, note2]
            song.charts = [chart]
            try context.save()

            let loader = ChartRelationshipLoader(chart: chart)
            await loader.loadRelationshipData()
            // See Song loader test: wait for the superseding replacement
            // load to publish, not just for the explicit await to return.
            let published = await TestHelpers.waitFor(
                condition: { loader.relationshipData.notesCount == 2 && loader.isLoading == false },
                timeout: 1.5,
                checkInterval: 0.01
            )
            #expect(published)

            #expect(loader.relationshipData.notesCount == 2)
            #expect(loader.relationshipData.measureCount == 4)
            #expect(loader.relationshipData.notes.count == 2)
            #expect(loader.isLoading == false)
            loader.stopObserving()
        }
    }

    @Test("BaseSwiftDataRelationshipLoader refresh reloads and replaces previous data")
    func testBaseLoaderRefreshReplacesData() async throws {
        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context
            let mockSong = TestModelFactory.createSong(in: context)

            var loadCount = 0
            let loader = BaseSwiftDataRelationshipLoader(
                model: mockSong,
                defaultData: 0
            ) { _ in
                try? await Task.sleep(nanoseconds: 20_000_000)
                loadCount += 1
                return loadCount
            }

            let initialLoaded = await TestHelpers.waitFor(
                condition: { loader.relationshipData >= 1 && loader.isLoading == false },
                timeout: 1.5,
                checkInterval: 0.01
            )

            #expect(initialLoaded)
            let firstValue = loader.relationshipData
            #expect(firstValue >= 1)

            loader.refresh()
            let refreshed = await TestHelpers.waitFor(
                condition: { loader.relationshipData > firstValue && loader.isLoading == false },
                timeout: 1.5,
                checkInterval: 0.01
            )

            #expect(refreshed)
            #expect(loader.relationshipData > firstValue)
            loader.stopObserving()
        }
    }

    @Test("BaseSwiftDataRelationshipLoader stopObserving cancels in-flight load")
    func testBaseLoaderStopObservingCancelsLoad() async throws {
        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context
            let mockSong = TestModelFactory.createSong(in: context)

            let loader = BaseSwiftDataRelationshipLoader(
                model: mockSong,
                defaultData: "default"
            ) { _ in
                try? await Task.sleep(nanoseconds: 300_000_000)
                return "loaded"
            }

            // Cancel any auto-started load first so we can control timing for this assertion.
            loader.stopObserving()

            let loadingTask = Task {
                await loader.loadRelationshipData()
            }

            try await Task.sleep(nanoseconds: 30_000_000)
            loader.stopObserving()
            await loadingTask.value

            #expect(loader.relationshipData == "default")
        }
    }

    @Test("Array removingDuplicates extension works correctly")
    func testRemovingDuplicates() {
        let array = [1, 2, 2, 3, 3, 3, 4]
        let uniqueArray = array.removingDuplicates()

        #expect(uniqueArray == [1, 2, 3, 4])
        #expect(uniqueArray.count == 4)
    }

    @Test("Array removingDuplicates preserves order")
    func testRemovingDuplicatesPreservesOrder() {
        let array = [3, 1, 4, 1, 5, 9, 2, 6, 5, 3, 5]
        let uniqueArray = array.removingDuplicates()

        #expect(uniqueArray == [3, 1, 4, 5, 9, 2, 6])
        #expect(uniqueArray.first == 3)
        #expect(uniqueArray.last == 6)
    }

    @Test("Array removingDuplicates handles empty array")
    func testRemovingDuplicatesEmptyArray() {
        let emptyArray: [Int] = []
        let result = emptyArray.removingDuplicates()

        #expect(result.isEmpty)
    }

    // MARK: - deleted-model exclusion (consolidated from ContentViewMIDILearnCoverageTests)

    @Test("displayedSongs filter excludes deleted models, mirroring ContentView.displayedSongs")
    func testDisplayedSongsFilterExcludesDeletedModels() async throws {
        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context
            let songA = TestModelFactory.createSong(in: context, title: "Alpha", artist: "A")
            let songB = TestModelFactory.createSong(in: context, title: "Beta", artist: "B")
            try context.save()

            // Reproduces ContentView.displayedSongs' availability filter.
            context.delete(songB)
            let displayed = [songA, songB].filter { SongRelationshipLoader.isModelAvailable($0) }

            #expect(displayed.count == 1)
            #expect(displayed.first?.title == "Alpha")
            #expect(SongRelationshipLoader.isModelAvailable(songB) == false)
        }
    }
}
