//
//  SongsPreviewTests.swift
//  VirgoTests
//
//  The Songs screen's preview rules: what each badge shows and what redraws.
//

import Combine
import Foundation
import SwiftData
import Testing
@testable import Virgo

@Suite("Songs preview", .serialized)
@MainActor
struct SongsPreviewTests {
    @Test("a playback-time change notifies the clock, not the service's observers")
    func playbackTimeNotifiesOnlyTheClock() {
        let service = AudioPlaybackService(startPlayback: { _ in false })
        var serviceChanges = 0
        var clockChanges = 0
        let watching = [
            service.objectWillChange.sink { _ in serviceChanges += 1 },
            service.clock.objectWillChange.sink { _ in clockChanges += 1 }
        ]

        service.currentTime = 1.5

        #expect(serviceChanges == 0)
        #expect(clockChanges == 1)
        #expect(service.clock.currentTime == 1.5)
        watching.forEach { $0.cancel() }
    }

    @Test("a song's preview badge is idle, playing or disabled")
    func previewStateFollowsTheSong() async throws {
        try await TestSetup.withTestSetup {
            let song = SwiftUICoverageFixtures.makeSong(title: "Clip", previewFilePath: "/tmp/clip.mp3")
            let silent = SwiftUICoverageFixtures.makeSong(title: "No clip")
            let local = SwiftUICoverageFixtures.makeSong(
                title: "Local", isServerImported: false, previewFilePath: "/tmp/clip.mp3"
            )
            for model in [song, silent, local] { TestContainer.shared.context.insert(model) }

            #expect(DownloadedSongsView.previewState(for: song, playing: nil) == .idle)
            #expect(DownloadedSongsView.previewState(for: song, playing: song.persistentModelID) == .playing)
            #expect(DownloadedSongsView.previewState(for: song, playing: silent.persistentModelID) == .idle)
            #expect(DownloadedSongsView.previewState(for: silent, playing: silent.persistentModelID) == .disabled)
            #expect(DownloadedSongsView.previewState(for: local, playing: local.persistentModelID) == .disabled)
        }
    }
}
