//
//  GameplayViewModelSessionResultsTests.swift
//  VirgoTests
//
//  What a finished run hands to the results screen, and what Play again does.
//

import Testing
import SwiftData
import Foundation
@testable import Virgo

@Suite("GameplayViewModel session results", .serialized)
@MainActor
struct GameplayViewModelSessionResultsTests {
    private struct SaveRefused: Error {}

    private func makeViewModel(
        best: Int = 1_000,
        settings: PracticeSettingsService? = nil,
        canSave: Bool = true
    ) async throws -> GameplayViewModel {
        let context = TestContainer.shared.context
        let song = Song(title: "Thunder Beat", artist: "Rock Masters", bpm: 140, duration: "1:00", genre: "Rock")
        context.insert(song)
        let chart = Chart(difficulty: .medium, song: song)
        for index in 0..<4 {
            chart.notes.append(Note(
                interval: .quarter,
                noteType: .snare,
                measureNumber: 1,
                measureOffset: Double(index) * 0.25
            ))
        }
        chart.bestScore = best
        context.insert(chart)
        try context.save()

        let viewModel = GameplayViewModel(
            chart: chart,
            metronome: GameplayViewModelTestSupport.makeMetronome(),
            practiceSettings: settings ?? GameplayViewModelTestSupport.makeSettings(),
            scorePersistence: ScorePersistenceService(modelContext: context) { context in
                guard canSave else { throw SaveRefused() }
                try context.save()
            }
        )
        await viewModel.loadChartData()
        await viewModel.setupGameplay(loadPersistedSpeed: false)
        return viewModel
    }

    private func finish(_ viewModel: GameplayViewModel, hits: Int) throws -> SessionResultsContent {
        (0..<hits).forEach { _ in viewModel.scoreEngine.processHit(accuracy: .perfect, timingError: 0) }
        viewModel.handlePlaybackCompletion()
        return try #require(viewModel.sessionResults)
    }

    // 20 perfect hits score 2,550 and four score 400.

    @Test("a better full-speed run is a new best", arguments: [(1_000, "Previous best \(1_000.formatted())"), (0, nil)])
    func newBest(best: Int, line: String?) async throws {
        try await TestSetup.withTestSetup {
            let viewModel = try await makeViewModel(best: best)
            defer { viewModel.cleanup() }
            viewModel.startPlayback()
            let results = try finish(viewModel, hits: 20)

            #expect(results.isNewBest)
            #expect(results.bestLine == line)
            #expect(results.speedText == "100% speed")
            #expect(viewModel.chart.bestScore == results.score.score)
            #expect(results.score.score > best)
        }
    }

    @Test("a lower and an equal score are not a new best")
    func notABest() async throws {
        try await TestSetup.withTestSetup {
            for (best, hits) in [(1_000, 4), (400, 4)] {
                let viewModel = try await makeViewModel(best: best)
                defer { viewModel.cleanup() }
                viewModel.startPlayback()
                let results = try finish(viewModel, hits: hits)

                #expect(!results.isNewBest)
                #expect(results.bestLine == "Best \(best.formatted())")
                #expect(viewModel.chart.bestScore == best)
            }
        }
    }

    @Test("a run at another speed is a practice run, also with a better score", arguments: [
        (0.75, "75% speed · 105 BPM"),
        (1.25, "125% speed · 175 BPM")
    ])
    func practiceRun(speed: Double, chip: String) async throws {
        try await TestSetup.withTestSetup {
            let settings = GameplayViewModelTestSupport.makeSettings()
            settings.setSpeed(speed)
            let viewModel = try await makeViewModel(settings: settings)
            defer { viewModel.cleanup() }
            viewModel.startPlayback()
            let results = try finish(viewModel, hits: 20)

            #expect(!results.isNewBest)
            #expect(results.practiceText == "Practice run · best stays \(1_000.formatted())")
            #expect(results.speedText == chip)
            #expect(results.bpmText == "140")
            #expect(viewModel.chart.bestScore == 1_000)
        }
    }

    @Test("a run that starts at 75% and ends at 100% says its speed changed")
    func mixedSpeed() async throws {
        try await TestSetup.withTestSetup {
            let settings = GameplayViewModelTestSupport.makeSettings()
            settings.setSpeed(0.75)
            let viewModel = try await makeViewModel(settings: settings)
            defer { viewModel.cleanup() }
            viewModel.startPlayback()
            settings.setSpeed(1)
            viewModel.lastAppliedSpeedMultiplier = 1
            let results = try finish(viewModel, hits: 20)

            #expect(results.practiceText == "Practice run · best stays \(1_000.formatted())")
            #expect(results.speedText == "Speed changed")
        }
    }

    @Test("a slider ahead of the applied speed does not change the results or the history")
    func sliderAheadOfAppliedSpeed() async throws {
        try await TestSetup.withTestSetup {
            let settings = GameplayViewModelTestSupport.makeSettings()
            settings.setSpeed(0.75)
            let viewModel = try await makeViewModel(settings: settings)
            defer { viewModel.cleanup() }
            viewModel.startPlayback()
            settings.setSpeed(1)
            #expect(viewModel.lastAppliedSpeedMultiplier == 0.75)
            let results = try finish(viewModel, hits: 4)

            #expect(results.speedText == "75% speed · 105 BPM")
            #expect(viewModel.chart.scoreRecords.map(\.speedMultiplier) == [0.75])
        }
    }

    @Test("a run that could not be saved keeps the old best and can be played again", arguments: [1, 0.75])
    func notSaved(speed: Double) async throws {
        try await TestSetup.withTestSetup {
            let settings = GameplayViewModelTestSupport.makeSettings()
            settings.setSpeed(speed)
            let viewModel = try await makeViewModel(settings: settings, canSave: false)
            defer { viewModel.cleanup() }
            viewModel.startPlayback()
            let results = try finish(viewModel, hits: 20)

            #expect(!results.isSaved)
            #expect(!results.isNewBest)
            #expect(results.bestLine == (speed == 1 ? "Best \(1_000.formatted())" : nil))
            #expect(results.practiceText == (speed == 1 ? nil : "Practice run · best stays \(1_000.formatted())"))

            viewModel.playAgain()
            #expect(viewModel.isPlaying)
            #expect(viewModel.sessionResults == nil)
        }
    }

    @Test("Play again starts a new run from the beginning")
    func playAgain() async throws {
        try await TestSetup.withTestSetup {
            let viewModel = try await makeViewModel()
            defer { viewModel.cleanup() }
            viewModel.startPlayback()
            viewModel.scoreEngine.processHit(accuracy: .perfect, timingError: 0)
            viewModel.skipToEnd()
            #expect(viewModel.sessionResults?.score.score == 100)
            #expect(viewModel.playbackProgress == 1)

            viewModel.playAgain()

            #expect(viewModel.isPlaying)
            #expect(viewModel.sessionResults == nil)
            #expect(viewModel.liveScoreSnapshot == .empty)
            #expect(viewModel.playbackProgress == 0)
            #expect(viewModel.currentMeasureIndex == 0)
            #expect(viewModel.currentRow == 0)
        }
    }

    @Test("Play again without the required MIDI kit goes back to the start and shows the alert")
    func playAgainWithoutKit() async throws {
        try await TestSetup.withTestSetup {
            let viewModel = try await makeViewModel()
            defer { viewModel.cleanup() }
            viewModel.startPlayback()
            viewModel.skipToEnd()
            let (settings, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
                suiteName: "GameplayViewModelSessionResultsTests.playAgainWithoutKit"
            )
            defer { userDefaults.removePersistentDomain(forName: suiteName) }
            viewModel.inputManager = .missingRequiredKit(settingsManager: settings)

            viewModel.playAgain()

            #expect(!viewModel.isPlaying)
            #expect(viewModel.isShowingMIDIDeviceAlert)
            #expect(viewModel.sessionResults == nil)
            #expect(viewModel.playbackProgress == 0)
            #expect(viewModel.currentMeasureIndex == 0)
        }
    }
}

extension InputManager {
    /// Requires a chosen MIDI kit that is not connected, as on iPad after the kit is unplugged.
    @MainActor
    static func missingRequiredKit(settingsManager: InputSettingsManager) -> InputManager {
        settingsManager.setSelectedMIDISource(id: "coremidi:2", displayName: "TD-17")
        let manager = InputManager(
            settingsManager: settingsManager,
            deviceRegistry: MIDIDeviceRegistry(
                settingsManager: settingsManager,
                sourceProvider: GameplayMIDIDisconnectTests.StubMIDISourceProvider([]),
                sourceChangeListener: GameplayMIDIDisconnectTests.StubMIDISourceChangeListener()
            ),
            diagnosticsStore: MIDIDiagnosticsStore(),
            learnSession: MIDILearnSession(settingsManager: settingsManager)
        )
        manager.requiresMIDISourceForGameplay = true
        return manager
    }
}
