//
//  GameplayHeaderTransitionTests.swift
//  VirgoTests
//
//  HPA-1018 — header layout stays stable across combo active → break →
//  rebuilt states at an intermediate width, so the sheet card never jumps.
//

#if os(macOS)
import SwiftUI
import Testing
@testable import Virgo

@Suite("Gameplay header transition stability", .serialized)
@MainActor
struct GameplayHeaderTransitionTests {
    /// 540pt sits in the old responsive breakpoint window: without a stable
    /// sticker reservation the active sticker fits the regular header while
    /// "Combo break" falls back to compact (card top 229 → 299).
    private let intermediateViewport = CGSize(width: 540, height: 832)

    private func hit(_ note: Note, accuracy: TimingAccuracy) -> NoteMatchResult {
        NoteMatchResult(
            hitInput: InputHit(drumType: .snare, velocity: 1.0, timestamp: Date()),
            matchedNote: note,
            timingAccuracy: accuracy,
            measureNumber: note.measureNumber,
            measureOffset: note.measureOffset,
            timingError: 0.0
        )
    }

    private struct CardSnapshot {
        let top: CGFloat
        let bottom: CGFloat
        let labels: [String]
        let scoreWidth: CGFloat?
    }

    private func captureCard<Content: View>(_ view: Content) throws -> CardSnapshot {
        let result = hostedAccessibilityFramesAndWindow(
            of: view,
            viewport: intermediateViewport
        )
        let card = try #require(
            result.frames.first { $0.identifier == "gameplaySheetCard" },
            "no gameplaySheetCard: \(result.frames.map(\.identifier))"
        )
        return CardSnapshot(
            top: result.windowFrame.maxY - card.frame.maxY,
            bottom: result.windowFrame.maxY - card.frame.minY,
            labels: result.frames.map(\.label),
            scoreWidth: result.frames.first { $0.label.hasPrefix("Score, ") }?.frame.width
        )
    }

    @Test("sheet card edges stay fixed across active combo, break and rebuild")
    func sheetCardDoesNotJumpAcrossComboStates() async throws {
        try await TestSetup.withTestSetup {
            let viewModel = await GameplayViewModelTestSupport.makePreparedViewModel()
            defer { viewModel.cleanup() }
            viewModel.isPlaying = true
            let notes = viewModel.cachedNotes
            try #require(notes.count >= 3)
            let view = GameplayView(
                chart: viewModel.chart,
                metronome: viewModel.metronome,
                initialViewModel: viewModel
            )
            .environmentObject(viewModel.practiceSettings)

            viewModel.recordHit(result: hit(notes[0], accuracy: .perfect))
            let active = try captureCard(view)
            #expect(active.labels.contains("1× Combo"))

            viewModel.recordHit(result: hit(notes[1], accuracy: .miss))
            let broken = try captureCard(view)
            #expect(broken.labels.contains("0× Combo break"))

            viewModel.recordHit(result: hit(notes[2], accuracy: .perfect))
            let rebuilt = try captureCard(view)
            #expect(rebuilt.labels.contains("1× Combo"))

            for (name, state) in [("break", broken), ("rebuilt", rebuilt)] {
                #expect(
                    abs(state.top - active.top) <= 1,
                    "card top jumped on \(name): \(active.top) → \(state.top)"
                )
                #expect(
                    abs(state.bottom - active.bottom) <= 1,
                    "card bottom jumped on \(name): \(active.bottom) → \(state.bottom)"
                )
            }
        }
    }

    @Test("sheet card edges and Score tile width stay fixed across score growth")
    func sheetCardDoesNotJumpWithScoreGrowth() async throws {
        try await TestSetup.withTestSetup {
            let viewModel = await GameplayViewModelTestSupport.makePreparedViewModel()
            defer { viewModel.cleanup() }
            viewModel.isPlaying = true
            let notes = viewModel.cachedNotes
            try #require(!notes.isEmpty)
            let view = GameplayView(
                chart: viewModel.chart,
                metronome: viewModel.metronome,
                initialViewModel: viewModel
            )
            .environmentObject(viewModel.practiceSettings)

            viewModel.recordHit(result: hit(notes[0], accuracy: .perfect))
            let smallScore = viewModel.liveScoreSnapshot.score
            let small = try captureCard(view)
            #expect(small.labels.contains("Score, \(smallScore.formatted())"))

            for _ in 0..<5_000 {
                viewModel.scoreEngine.processHit(accuracy: .perfect)
            }
            let largeScore = viewModel.liveScoreSnapshot.score
            #expect(largeScore > smallScore)
            #expect(largeScore.formatted().count > smallScore.formatted().count)
            let large = try captureCard(view)
            #expect(large.labels.contains("Score, \(largeScore.formatted())"))

            #expect(abs(large.top - small.top) <= 1, "card top jumped: \(small.top) → \(large.top)")
            #expect(
                abs(large.bottom - small.bottom) <= 1,
                "card bottom jumped: \(small.bottom) → \(large.bottom)"
            )
            let smallWidth = try #require(small.scoreWidth)
            let largeWidth = try #require(large.scoreWidth)
            #expect(abs(smallWidth - 124) <= 1, "default Score tile width \(smallWidth) != 124")
            #expect(
                abs(largeWidth - 124) <= 1,
                "Score tile widened with score growth: \(largeWidth) != 124"
            )
        }
    }
}
#endif
