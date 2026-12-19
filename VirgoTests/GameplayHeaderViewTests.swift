//
//  GameplayHeaderViewTests.swift
//  VirgoTests
//

import SwiftUI
import Testing
@testable import Virgo

@Suite("Gameplay header", .serialized)
@MainActor
struct GameplayHeaderViewTests {
    // MARK: - Pure formatting and state

    @Test("tempoText keeps full speed bare and names slower or faster runs")
    func tempoTextFormatsFullAndScaledTempos() {
        #expect(GameplayHeaderView.tempoText(baseBPM: 140, speed: 1.0) == "140 BPM")
        #expect(GameplayHeaderView.tempoText(baseBPM: 140, speed: 0.75) == "105 BPM at 75%")
        #expect(GameplayHeaderView.tempoText(baseBPM: 140, speed: 1.25) == "175 BPM at 125%")
    }

    @Test("combo break requires a miss; zero combo with no misses is active")
    func comboBreakDerivation() {
        #expect(!GameplayHeaderView.isComboBroken(combo: 0, missCount: 0))
        #expect(GameplayHeaderView.isComboBroken(combo: 0, missCount: 1))
        #expect(!GameplayHeaderView.isComboBroken(combo: 3, missCount: 1))
    }

    // MARK: - Rendered header states

    @Test("header without a view model renders chart metadata and an empty score")
    func headerWithoutViewModelRendersEmptySnapshot() async throws {
        try await TestSetup.withTestSetup {
            let chart = Chart(difficulty: .hard, level: 70)
            let song = Song(
                title: "Header Song",
                artist: "Header Artist",
                bpm: 160,
                duration: "2:34",
                genre: "Render Test",
                charts: [chart]
            )
            chart.song = song
            let header = GameplayHeaderView(
                track: DrumTrack(chart: chart),
                viewModel: nil,
                practiceSettings: GameplayViewModelTestSupport.makeSettings(),
                onDismiss: {}
            )
            .toyboxSurface()

            let mounted = SwiftUITestUtilities.assertViewWithEnvironment(
                header,
                size: CGSize(width: 1_280, height: 120)
            )
            let texts = SwiftUITestUtilities.renderedTexts(from: mounted.root)
            for string in [
                "Header Song", "Header Artist", "Hard 70", "160 BPM",
                "SCORE", "ACCURACY", "TIMING", "0", "0%"
            ] {
                #expect(texts.contains(string), "Expected header texts to include '\(string)', got \(texts)")
            }
            #expect(!texts.contains("QLTY"))

#if os(macOS)
            let labels = hostedAccessibilityLabels(of: header, viewport: CGSize(width: 1_280, height: 120)).labels
            #expect(labels.contains("Score, 0"))
            #expect(labels.contains("0× Combo"))
#endif
        }
    }

    @Test("header tempo chip reflects the slowed practice speed")
    func headerTempoChipReflectsSlowedSpeed() async throws {
        try await TestSetup.withTestSetup {
            let chart = Chart(difficulty: .medium, level: 50)
            let song = Song(
                title: "Slowed Song",
                artist: "Slowed Artist",
                bpm: 140,
                duration: "2:00",
                genre: "Render Test",
                charts: [chart]
            )
            chart.song = song
            let practiceSettings = GameplayViewModelTestSupport.makeSettings()
            practiceSettings.setSpeed(0.75)

            let header = GameplayHeaderView(
                track: DrumTrack(chart: chart),
                viewModel: nil,
                practiceSettings: practiceSettings,
                onDismiss: {}
            )
            let mounted = SwiftUITestUtilities.assertViewWithEnvironment(
                header,
                size: CGSize(width: 1_280, height: 120)
            )
            let texts = SwiftUITestUtilities.renderedTexts(from: mounted.root)
            #expect(texts.contains("105 BPM at 75%"), "Expected slowed tempo chip; got \(texts)")
        }
    }

    @Test("header exposes combo break only after a miss")
    func comboBreakStickerStates() async throws {
        try await TestSetup.withTestSetup {
            let vm = await GameplayViewModelTestSupport.makePreparedViewModel()
            defer { vm.cleanup() }
            vm.isPlaying = true
            let track = try #require(vm.track)
            let header = GameplayHeaderView(
                track: track,
                viewModel: vm,
                practiceSettings: vm.practiceSettings,
                onDismiss: {}
            )

            let before = SwiftUITestUtilities.assertViewWithEnvironment(
                header,
                size: CGSize(width: 1_280, height: 120)
            )
            let beforeTexts = SwiftUITestUtilities.renderedTexts(from: before.root)
            #expect(beforeTexts.contains("0×"))
            #expect(beforeTexts.contains("COMBO"))
            #expect(!beforeTexts.contains("COMBO BREAK"))
#if os(macOS)
            let beforeLabels = hostedAccessibilityLabels(
                of: header,
                viewport: CGSize(width: 1_280, height: 120)
            ).labels
            #expect(beforeLabels.contains("0× Combo"))
            #expect(!beforeLabels.contains("0× Combo break"))
#endif

            let note = try #require(vm.cachedNotes.first)
            vm.recordHit(result: NoteMatchResult(
                hitInput: InputHit(drumType: .kick, velocity: 1.0, timestamp: Date()),
                matchedNote: note,
                timingAccuracy: .miss,
                measureNumber: note.measureNumber,
                measureOffset: note.measureOffset,
                timingError: 0.0
            ))

            let after = SwiftUITestUtilities.assertViewWithEnvironment(
                header,
                size: CGSize(width: 1_280, height: 120)
            )
            let afterTexts = SwiftUITestUtilities.renderedTexts(from: after.root)
            #expect(afterTexts.contains("0×"))
            #expect(afterTexts.contains("COMBO BREAK"))
#if os(macOS)
            let labels = hostedAccessibilityLabels(of: header, viewport: CGSize(width: 1_280, height: 120)).labels
            #expect(labels.contains("0× Combo break"))
#endif
        }
    }
}
