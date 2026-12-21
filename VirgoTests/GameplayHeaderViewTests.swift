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
    // MARK: - Pure state

    @Test("header renders fractional and out-of-range chart BPM without trapping")
    func headerRendersOutOfRangeChartBPM() async throws {
        try await TestSetup.withTestSetup {
            for bpm in [140.4, 1e20, Double.greatestFiniteMagnitude] {
                let chart = Chart(difficulty: .medium, level: 50)
                let song = Song(
                    title: "Tempo Song",
                    artist: "Tempo Artist",
                    bpm: bpm,
                    duration: "2:00",
                    genre: "Render Test",
                    charts: [chart]
                )
                chart.song = song
                let header = GameplayHeaderView(
                    track: DrumTrack(chart: chart),
                    viewModel: nil,
                    onDismiss: {}
                )
                #if os(macOS)
                let frames = hostedAccessibilityFramesAndWindow(
                    of: header,
                    viewport: CGSize(width: 1_280, height: 120)
                ).frames
                let labels = frames.map(\.label)
                let expected = "\(PracticeSettingsService.roundedBPMText(bpm)) BPM"
                #expect(labels.contains(expected), "missing tempo label '\(expected)'; got \(labels)")
                #else
                _ = header
                #endif
            }
        }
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
                onDismiss: {}
            )
            .toyboxSurface()

#if os(macOS)
            let mounted = SwiftUITestUtilities.assertViewWithEnvironment(
                header,
                size: CGSize(width: 1_280, height: 120)
            )
            let texts = SwiftUITestUtilities.renderedTexts(from: mounted.root)
            for string in [
                "Header Song", "Header Artist", "Hard 70",
                "SCORE", "ACCURACY", "TIMING", "0", "0%"
            ] {
                #expect(texts.contains(string), "Expected header texts to include '\(string)', got \(texts)")
            }
            #expect(!texts.contains("QLTY"))

            let labels = hostedAccessibilityLabels(of: header, viewport: CGSize(width: 1_280, height: 120)).labels
            #expect(labels.contains("Score, 0"))
            #expect(labels.contains("0× Combo"))
#else
            _ = header
#endif
        }
    }

    @Test("header shows no tempo chip")
    func headerShowsNoTempoChip() async throws {
        try await TestSetup.withTestSetup {
            let vm = await GameplayViewModelTestSupport.makePreparedViewModel()
            defer { vm.cleanup() }
            vm.practiceSettings.setSpeed(0.75)
            #expect(vm.practiceSettings.speedMultiplier == 0.75)

            let track = try #require(vm.track)
            let header = GameplayHeaderView(
                track: track,
                viewModel: vm,
                onDismiss: {}
            )
#if os(macOS)
            let labels = hostedAccessibilityLabels(
                of: header,
                viewport: CGSize(width: 1_280, height: 120)
            ).labels
            #expect(labels.contains("Medium 50"), "Expected difficulty chip; got \(labels)")
            let bpmLabels = labels.filter { $0.contains("BPM") }
            let ringLabel = "\(PracticeSettingsService.roundedBPMText(track.chart.bpm)) BPM"
            #expect(
                bpmLabels == [ringLabel],
                "Expected only the drum ring BPM label '\(ringLabel)'; got \(labels)"
            )
            #expect(!labels.contains { $0.contains("BPM at") || $0.contains(" · ") })
#else
            _ = header
#endif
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
                onDismiss: {}
            )

#if os(macOS)
            let before = SwiftUITestUtilities.assertViewWithEnvironment(
                header,
                size: CGSize(width: 1_280, height: 120)
            )
            let beforeTexts = SwiftUITestUtilities.renderedTexts(from: before.root)
            #expect(beforeTexts.contains("0×"))
            #expect(beforeTexts.contains("COMBO"))
            #expect(!beforeTexts.contains("COMBO BREAK"))
            let beforeLabels = hostedAccessibilityLabels(
                of: header,
                viewport: CGSize(width: 1_280, height: 120)
            ).labels
            #expect(beforeLabels.contains("0× Combo"))
            #expect(!beforeLabels.contains("0× Combo break"))
#else
            _ = header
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

#if os(macOS)
            let after = SwiftUITestUtilities.assertViewWithEnvironment(
                header,
                size: CGSize(width: 1_280, height: 120)
            )
            let afterTexts = SwiftUITestUtilities.renderedTexts(from: after.root)
            #expect(afterTexts.contains("0×"))
            #expect(afterTexts.contains("COMBO BREAK"))
            let labels = hostedAccessibilityLabels(of: header, viewport: CGSize(width: 1_280, height: 120)).labels
            #expect(labels.contains("0× Combo break"))
#endif
        }
    }
}
