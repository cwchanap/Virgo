//
//  GameplayPlaybackControls.swift
//  Virgo
//
//  Created by Claude Code on 9/8/2025.
//

import SwiftUI

extension GameplayView {
    func controlsView(verticalSpaceConstrained: Bool) -> some View {
        let isPlayingBinding = Binding(
            get: { self.viewModel?.isPlaying ?? false },
            set: { self.viewModel?.isPlaying = $0 }
        )
        let playbackProgressBinding = Binding(
            get: { self.viewModel?.playbackProgress ?? 0.0 },
            set: { self.viewModel?.playbackProgress = $0 }
        )
        // Before the view model exists the bar still renders (disabled) with
        // constant bindings, the fallback track and the environment settings.
        let track = viewModel?.track ?? viewModel.map { DrumTrack(chart: $0.chart) } ?? cachedFallbackTrack
        return GameplayControlsView(
            track: track,
            isPlaying: isPlayingBinding,
            playbackProgress: playbackProgressBinding,
            metronome: viewModel?.metronome ?? metronome,
            practiceSettings: viewModel?.practiceSettings ?? practiceSettings,
            cachedTrackDuration: viewModel?.cachedTrackDuration ?? 0,
            verticalSpaceConstrained: verticalSpaceConstrained,
            onPlayPause: { self.viewModel?.togglePlayback() },
            onRestart: { self.viewModel?.restartPlayback() },
            onSkipToEnd: { self.viewModel?.skipToEnd() },
            onSpeedChange: { self.viewModel?.updateSpeed($0) }
        )
        .disabled(!isGameplayReady)
        .padding(.bottom, verticalSpaceConstrained ? 8 : 26)
    }
}
