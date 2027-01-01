//
//  GameplayViewModelFullSpeedScoringTests.swift
//  VirgoTests
//
//  Verifies that completed runs are recorded and that only full-speed runs
//  set the all-time best.
//

import Testing
import SwiftData
import Foundation
@testable import Virgo

@Suite("GameplayViewModel Full-Speed Scoring", .serialized)
@MainActor
struct GameplayViewModelFullSpeedScoringTests {

    private func makeChartInContext() throws -> Chart {
        let context = TestContainer.shared.context
        let song = Song(title: "S", artist: "A", bpm: 120, duration: "1:00", genre: "Rock")
        context.insert(song)
        let chart = Chart(difficulty: .medium, song: song)
        for i in 0..<4 {
            chart.notes.append(Note(
                interval: .quarter,
                noteType: .snare,
                measureNumber: 1,
                measureOffset: Double(i) * 0.1
            ))
        }
        context.insert(chart)
        try context.save()
        return chart
    }

    @Test("Full-speed completion records an attempt and sets best")
    func testFullSpeedCompletionSetsBest() async throws {
        try await TestSetup.withTestSetup {
            let chart = try makeChartInContext()
            let service = ScorePersistenceService(modelContext: TestContainer.shared.context)
            let vm = GameplayViewModel(
                chart: chart,
                metronome: MetronomeEngine(audioDriver: RecordingAudioDriver()),
                practiceSettings: GameplayViewModelTestSupport.makeSettings(),
                scorePersistence: service
            )
            await vm.loadChartData()
            await vm.setupGameplay(loadPersistedSpeed: false)
            vm.sessionAtFullSpeed = true
            for _ in 0..<4 { vm.scoreEngine.processHit(accuracy: .perfect, timingError: 0) }

            vm.handlePlaybackCompletion()

            #expect(vm.sessionResults?.outcome == .newBest(previousBest: nil))
            #expect(service.bestScore(for: chart) > 0)
            #expect(chart.scoreRecords.count == 1)
            #expect(chart.scoreRecords.first?.atFullSpeed == true)
        }
    }

    @Test("Slowed completion records history but does not set best")
    func testSlowedCompletionDoesNotSetBest() async throws {
        try await TestSetup.withTestSetup {
            let chart = try makeChartInContext()
            let service = ScorePersistenceService(modelContext: TestContainer.shared.context)
            let vm = GameplayViewModel(
                chart: chart,
                metronome: MetronomeEngine(audioDriver: RecordingAudioDriver()),
                practiceSettings: GameplayViewModelTestSupport.makeSettings(),
                scorePersistence: service
            )
            await vm.loadChartData()
            await vm.setupGameplay(loadPersistedSpeed: false)
            vm.sessionAtFullSpeed = false
            for _ in 0..<4 { vm.scoreEngine.processHit(accuracy: .perfect, timingError: 0) }

            vm.handlePlaybackCompletion()

            #expect(vm.sessionResults?.outcome == .practice(best: nil, saved: true))
            #expect(service.bestScore(for: chart) == 0)
            #expect(chart.scoreRecords.count == 1)
        }
    }

    @Test("A run that changed speed and ended at 100% is saved as not full speed")
    func testChangedSpeedRunIsSavedAsNotFullSpeed() async throws {
        try await TestSetup.withTestSetup {
            let chart = try makeChartInContext()
            let service = ScorePersistenceService(modelContext: TestContainer.shared.context)
            let vm = GameplayViewModel(
                chart: chart,
                metronome: MetronomeEngine(audioDriver: RecordingAudioDriver()),
                practiceSettings: GameplayViewModelTestSupport.makeSettings(),
                scorePersistence: service
            )
            await vm.loadChartData()
            await vm.setupGameplay(loadPersistedSpeed: false)
            vm.startPlayback()
            vm.updateSpeed(0.75)
            vm.updateSpeed(1)
            for _ in 0..<4 { vm.scoreEngine.processHit(accuracy: .perfect, timingError: 0) }

            vm.handlePlaybackCompletion()

            let attempt = try #require(service.recentAttempts(for: chart).first)
            #expect(attempt.speedMultiplier == 1)
            #expect(!attempt.atFullSpeed)
            #expect(service.bestScore(for: chart) == 0)
            vm.cleanup()
        }
    }

    @Test("Fresh start at a slowed speed marks the run not best-eligible")
    func testFreshStartAtSlowedSpeedIsNotFullSpeed() async throws {
        try await TestSetup.withTestSetup {
            let chart = try makeChartInContext()
            let settings = GameplayViewModelTestSupport.makeSettings()
            settings.setSpeed(0.75)
            let vm = GameplayViewModel(
                chart: chart,
                metronome: MetronomeEngine(audioDriver: RecordingAudioDriver()),
                practiceSettings: settings,
                scorePersistence: ScorePersistenceService(modelContext: TestContainer.shared.context)
            )
            await vm.loadChartData()
            await vm.setupGameplay(loadPersistedSpeed: false)

            vm.startPlayback()

            #expect(vm.sessionAtFullSpeed == false)
            vm.cleanup()
        }
    }

    @Test("Slowing down mid-run clears full-speed eligibility")
    func testMidRunSlowDownClearsFullSpeed() async throws {
        try await TestSetup.withTestSetup {
            let chart = try makeChartInContext()
            let settings = GameplayViewModelTestSupport.makeSettings() // 1.0x default
            let vm = GameplayViewModel(
                chart: chart,
                metronome: MetronomeEngine(audioDriver: RecordingAudioDriver()),
                practiceSettings: settings,
                scorePersistence: ScorePersistenceService(modelContext: TestContainer.shared.context)
            )
            await vm.loadChartData()
            await vm.setupGameplay(loadPersistedSpeed: false)

            vm.startPlayback()
            #expect(vm.sessionAtFullSpeed == true) // fresh start at full speed

            vm.updateSpeed(0.75)
            #expect(vm.sessionAtFullSpeed == false) // cleared by mid-run slow-down

            vm.cleanup()
        }
    }

    @Test("A speed change made while paused disqualifies the resumed run from best")
    func testPausedSlowDownThenResumeClearsFullSpeed() async throws {
        try await TestSetup.withTestSetup {
            let chart = try makeChartInContext()
            let settings = GameplayViewModelTestSupport.makeSettings() // 1.0x
            let vm = GameplayViewModel(
                chart: chart,
                metronome: MetronomeEngine(audioDriver: RecordingAudioDriver()),
                practiceSettings: settings,
                scorePersistence: ScorePersistenceService(modelContext: TestContainer.shared.context)
            )
            await vm.loadChartData()
            await vm.setupGameplay(loadPersistedSpeed: false)
            vm.startPlayback()
            #expect(vm.sessionAtFullSpeed == true)

            // Pause, then slow down while paused (the clear in applySpeedChangeInternal
            // is skipped because isPlaying is false), then resume.
            vm.pausePlayback()
            // Force the resume path on the next start.
            vm.pausedElapsedTime = 1.0
            vm.updateSpeed(0.75)

            vm.startPlayback() // resume

            #expect(vm.sessionAtFullSpeed == false)
            vm.cleanup()
        }
    }
}
