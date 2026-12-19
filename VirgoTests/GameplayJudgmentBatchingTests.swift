//
//  GameplayJudgmentBatchingTests.swift
//  VirgoTests
//
//  HPA-1018 Step 3 — judgment batching and pop. Hits and auto-misses stage a
//  pending judgment; each continuous-visual tick publishes once and expires
//  after 0.8 s, so the static notation sheet never invalidates on hits.
//

import Testing
import Foundation
import SwiftUI
@testable import Virgo

@Suite("Gameplay judgment batching", .serialized)
@MainActor
struct GameplayJudgmentBatchingTests {
    private func timelineResult(
        target: RhythmNoteTarget,
        accuracy: TimingAccuracy,
        hitSeconds: Double = 0
    ) -> NoteMatchResult {
        NoteMatchResult(
            hitInput: InputHit(
                drumType: target.drumType,
                velocity: 1.0,
                timestamp: Date(timeIntervalSinceReferenceDate: 1_000)
            ),
            timingAccuracy: accuracy,
            timingError: 0,
            matchedEventID: target.eventID,
            matchedTargetPosition: target.position,
            matchedTargetSeconds: target.targetSecondsAtOneX,
            hitSongSeconds: hitSeconds,
            hitPosition: target.position
        )
    }

    /// A single timeline-valid note far enough ahead that ticks used to
    /// publish and expire a judgment never trigger a miss scan.
    private func makeFarNoteViewModel() async throws -> GameplayViewModel {
        let chart = Chart(difficulty: .medium)
        chart.notes.append(Note(
            interval: .quarter,
            noteType: .bass,
            measureNumber: 10,
            measureOffset: 0.0
        ))
        let viewModel = GameplayViewModelTestSupport.makeViewModel(chart: chart)
        await viewModel.loadChartData()
        await viewModel.setupGameplay(loadPersistedSpeed: false)
        #expect(viewModel.cachedRhythmRuntime.availability == .valid)
        return viewModel
    }

    @Test("recordHit leaves latestJudgment nil until a visual tick")
    func recordHitLeavesLatestJudgmentNilUntilTick() async throws {
        let viewModel = await GameplayViewModelTestSupport.makePreparedViewModel()
        defer { viewModel.cleanup() }
        viewModel.isPlaying = true
        let target = try #require(viewModel.cachedRhythmNoteTargets.first)

        viewModel.recordHit(result: timelineResult(target: target, accuracy: .perfect))

        #expect(viewModel.latestJudgment == nil)
        #expect(viewModel.pendingJudgment != nil)
    }

    @Test("one tick publishes the most recent of several pending hits")
    func oneTickPublishesMostRecentPendingHit() async throws {
        let viewModel = await GameplayViewModelTestSupport.makePreparedViewModel()
        defer { viewModel.cleanup() }
        viewModel.isPlaying = true
        let targets = viewModel.cachedRhythmNoteTargets
        try #require(targets.count >= 3)
        viewModel.recordHit(result: timelineResult(target: targets[0], accuracy: .perfect))
        viewModel.recordHit(result: timelineResult(target: targets[1], accuracy: .great))
        viewModel.recordHit(result: timelineResult(target: targets[2], accuracy: .good))
        #expect(viewModel.latestJudgment == nil)

        viewModel.updateContinuousVisualsForTesting(elapsedTime: 0)

        #expect(viewModel.latestJudgment?.toyboxLabel == "Good")
        #expect(viewModel.pendingJudgment == nil)
    }

    @Test("an auto-miss found by a tick's miss scan publishes on that same tick")
    func autoMissPublishesOnSameTick() async throws {
        let viewModel = await GameplayViewModelTestSupport.makePreparedViewModel()
        defer { viewModel.cleanup() }
        viewModel.isPlaying = true
        let target = try #require(viewModel.cachedRhythmNoteTargets.first)
        let elapsed = target.targetSecondsAtOneX + TimingAccuracy.good.toleranceMs / 1_000 + 0.01

        #expect(viewModel.latestJudgment == nil)
        viewModel.updateContinuousVisualsForTesting(elapsedTime: elapsed)

        #expect(viewModel.scoreEngine.missCount >= 1)
        #expect(viewModel.latestJudgment?.toyboxLabel == "Miss")
        #expect(viewModel.pendingJudgment == nil)
    }

    @Test("the judgment clears after 0.8 seconds of song time")
    func judgmentClearsAfterWindow() async throws {
        let viewModel = try await makeFarNoteViewModel()
        defer { viewModel.cleanup() }
        viewModel.isPlaying = true
        let target = try #require(viewModel.cachedRhythmNoteTargets.first)
        viewModel.recordHit(result: timelineResult(target: target, accuracy: .perfect))
        viewModel.updateContinuousVisualsForTesting(elapsedTime: 0)
        #expect(viewModel.latestJudgment?.toyboxLabel == "Perfect")

        viewModel.updateContinuousVisualsForTesting(elapsedTime: 0.8)
        #expect(
            viewModel.latestJudgment?.toyboxLabel == "Perfect",
            "exactly 0.8 s is not past the window"
        )

        viewModel.updateContinuousVisualsForTesting(elapsedTime: 0.81)
        #expect(viewModel.latestJudgment == nil)
    }

    @Test("resetScoring clears pending and shown judgments")
    func resetScoringClearsJudgment() async throws {
        let viewModel = await GameplayViewModelTestSupport.makePreparedViewModel()
        defer { viewModel.cleanup() }
        viewModel.isPlaying = true
        let targets = viewModel.cachedRhythmNoteTargets
        try #require(targets.count >= 2)
        viewModel.recordHit(result: timelineResult(target: targets[0], accuracy: .perfect))
        viewModel.updateContinuousVisualsForTesting(elapsedTime: 0)
        #expect(viewModel.latestJudgment?.toyboxLabel == "Perfect")
        viewModel.recordHit(result: timelineResult(target: targets[1], accuracy: .great))
        #expect(viewModel.pendingJudgment != nil)

        viewModel.resetScoring()

        #expect(viewModel.latestJudgment == nil)
        #expect(viewModel.pendingJudgment == nil)
    }

    @Test("100 hits leave notationLayoutGeneration and staticNotationInput unchanged")
    func hitsDoNotInvalidateStaticNotation() async throws {
        let viewModel = await GameplayViewModelTestSupport.makePreparedViewModel()
        defer { viewModel.cleanup() }
        viewModel.isPlaying = true
        let gameplayView = GameplayView(
            chart: viewModel.chart,
            metronome: viewModel.metronome,
            initialViewModel: viewModel
        )
        let generationBefore = viewModel.notationLayoutGeneration
        let inputBefore = gameplayView.staticNotationInput(viewModel: viewModel, colors: .dark)
        let hit = NoteMatchResult(
            hitInput: InputHit(drumType: .kick, velocity: 1.0, timestamp: Date()),
            timingAccuracy: .perfect,
            timingError: 0
        )

        for _ in 0..<100 {
            viewModel.recordHit(result: hit)
        }

        #expect(viewModel.notationLayoutGeneration == generationBefore)
        #expect(gameplayView.staticNotationInput(viewModel: viewModel, colors: .dark) == inputBefore)
        #expect(viewModel.latestJudgment == nil)
    }

    @Test("a tick with elapsedTime earlier than shownAt clears the judgment")
    func rewindClearsJudgment() async throws {
        let viewModel = try await makeFarNoteViewModel()
        defer { viewModel.cleanup() }
        viewModel.isPlaying = true
        let target = try #require(viewModel.cachedRhythmNoteTargets.first)
        viewModel.recordHit(result: timelineResult(target: target, accuracy: .perfect))
        viewModel.updateContinuousVisualsForTesting(elapsedTime: 1.0)
        #expect(viewModel.latestJudgment?.toyboxLabel == "Perfect")

        viewModel.updateContinuousVisualsForTesting(elapsedTime: 0.5)

        #expect(viewModel.latestJudgment == nil)
    }

    @Test("a discarded duplicate hit does not overwrite the pending judgment")
    func duplicateHitDoesNotOverwritePendingJudgment() async throws {
        let viewModel = await GameplayViewModelTestSupport.makePreparedViewModel()
        defer { viewModel.cleanup() }
        viewModel.isPlaying = true
        let target = try #require(viewModel.cachedRhythmNoteTargets.first)
        viewModel.recordHit(result: timelineResult(target: target, accuracy: .perfect))
        viewModel.recordHit(result: timelineResult(target: target, accuracy: .miss))

        #expect(viewModel.pendingJudgment?.toyboxLabel == "Perfect")
    }

    @Test("a legacy-position miss scan stages a miss judgment")
    func legacyMissScanStagesMiss() async throws {
        let chart = GameplayViewModelTestSupport.makeChart(noteCount: 4)
        chart.notes.forEach { $0.originKind = .dtx }
        let viewModel = GameplayViewModelTestSupport.makeViewModel(chart: chart)
        await viewModel.loadChartData()
        await viewModel.setupGameplay(loadPersistedSpeed: false)
        defer { viewModel.cleanup() }
        viewModel.isPlaying = true

        viewModel.scanForMissedNotes(upToTimePosition: 20.0)

        #expect(viewModel.scoreEngine.missCount >= 1)
        #expect(viewModel.pendingJudgment?.toyboxLabel == "Miss")
    }

    #if os(macOS)
    @Test("the judgment pop renders its label beside the playhead and clears on reset")
    func judgmentPopRendersBesidePlayhead() async throws {
        try await TestSetup.withTestSetup {
            let viewModel = await GameplayViewModelTestSupport.makePreparedViewModel()
            defer { viewModel.cleanup() }
            viewModel.isPlaying = true
            let target = try #require(viewModel.cachedRhythmNoteTargets.first)
            let gameplayView = GameplayView(
                chart: viewModel.chart,
                metronome: viewModel.metronome,
                initialViewModel: viewModel
            )
            let viewport = CGSize(width: 1_024, height: 768)
            viewModel.updateRowWidth(viewport.width)
            let sheet = GeometryReader { proxy in
                gameplayView.sheetMusicView(
                    geometry: proxy,
                    colors: .dark,
                    cardColor: ToyboxTheme.dark.card
                )
            }
            viewModel.recordHit(result: timelineResult(target: target, accuracy: .perfect))
            viewModel.updateContinuousVisualsForTesting(elapsedTime: 0)

            let shown = hostedAccessibilityFramesAndWindow(of: sheet, viewport: viewport)
            let pop = try #require(
                shown.frames.first { $0.identifier == "gameplayJudgment" },
                "no gameplayJudgment: \(shown.frames.map { "\($0.identifier)|\($0.label)" })"
            )
            #expect(pop.label == "Perfect")
            #expect(abs(pop.frame.height - 28) <= 1)
            #expect(pop.frame.width > 28)
            let position = try #require(viewModel.purpleBarPosition)
            let contentWidth = gameplayView.sheetContentWidth(viewModel: viewModel, colors: .dark)
            let expectedLeading = max(
                0,
                min(CGFloat(position.x) + 17, contentWidth - pop.frame.width)
            )
            let leading = pop.frame.minX - shown.windowFrame.minX
            #expect(abs(leading - expectedLeading) <= 2)
            #expect(pop.frame.maxX - shown.windowFrame.minX <= contentWidth + 1.5)

            viewModel.resetScoring()
            let cleared = hostedAccessibilityFramesAndWindow(of: sheet, viewport: viewport)
            #expect(!cleared.frames.contains { $0.identifier == "gameplayJudgment" })
        }
    }
    #endif
}
