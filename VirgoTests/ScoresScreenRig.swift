//
//  ScoresScreenRig.swift
//  VirgoTests
//
//  The Scores screen in a live offscreen window, with what it was asked to do.
//

#if os(macOS)
import AVFoundation
import SwiftData
import SwiftUI
import Testing
@testable import Virgo

@MainActor
final class ScoresScreenRig {
    final class Model: ObservableObject {
        @Published var songs: [Song]
        @Published var selection: ScoresSelection
        @Published var isActive = true

        init(songs: [Song], selection: ScoresSelection) {
            self.songs = songs
            self.selection = selection
        }
    }

    private struct Host: View {
        @ObservedObject var model: Model
        let audioPlaybackService: AudioPlaybackService
        let onPlay: (Chart) -> Void
        let onPickBeat: () -> Void

        var body: some View {
            ScoresView(
                songs: model.songs,
                selection: $model.selection,
                audioPlaybackService: audioPlaybackService,
                onPlay: onPlay,
                onPickBeat: onPickBeat
            )
            .environment(\.isDestinationActive, model.isActive)
        }
    }

    static let wide = CGSize(width: 1280, height: 744)
    static let narrow = CGSize(width: 390, height: 756)

    let model: Model
    private(set) var played: [Chart] = []
    private(set) var beatPicks = 0
    private(set) var clipStarts = 0
    private(set) var audio: AudioPlaybackService!
    private(set) var session: HostedAccessibilitySession!
    private let loader = ControlledPlayerLoader()

    init(songs: [Song], size: CGSize = wide, selection: ScoresSelection = ScoresSelection()) {
        model = Model(songs: songs, selection: selection)
        audio = AudioPlaybackService(
            loadPlayer: { [loader] in try await loader.load($0) },
            startPlayback: { [weak self] _ in
                self?.clipStarts += 1
                return true
            }
        )
        session = HostedAccessibilitySession(
            of: Host(
                model: model,
                audioPlaybackService: audio,
                onPlay: { [weak self] in self?.played.append($0) },
                onPickBeat: { [weak self] in self?.beatPicks += 1 }
            ),
            viewport: size
        )
    }

    func close() {
        audio.stop()
        session.close()
    }

    var labels: [String] { session.labels().labels }

    func press(_ label: String) throws {
        let press = session.press(targetLabel: label)
        try #require(press.found && press.accepted, "cannot press “\(label)”: \(labels)")
        _ = labels
    }

    /// Lets hosted tasks run until `condition` holds.
    func wait(for what: Comment, until condition: @escaping () -> Bool) async {
        #expect(await SongSheetHostedSupport.waitUntil(condition), what)
    }

    /// The timing check behind Play is done.
    func waitForPlay() async {
        await wait(for: "Play was never enabled") { self.plays.contains { $0.isEnabled == true } }
    }

    /// Every button that plays a chart.
    var plays: [HostedAccessibilityElementFrameInfo] {
        session.frames().filter { $0.label.hasPrefix("Play ") && $0.label.contains(", level") }
    }

    func waitForClipRequest(_ path: String) async {
        await loader.waitForRequest(path: path)
    }

    func loadClip(_ path: String) async throws {
        await loader.succeed(path: path, player: try AVAudioPlayer(contentsOf: URL(fileURLWithPath: path)))
    }

    /// Light and Dark PNGs in `TOYBOX_ARTIFACT_DIR`.
    func snapshot(_ name: String) throws {
        for (scheme, suffix) in [(ColorScheme.light, "light"), (.dark, "dark")] {
            let url = SongSheetHostedSupport.artifactDirectory().appendingPathComponent("scores-\(name)-\(suffix).png")
            try session.snapshot(to: url, colorScheme: scheme)
        }
    }
}
#endif
