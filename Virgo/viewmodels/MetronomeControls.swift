//
//  MetronomeControls.swift
//  Virgo
//
//  What the player chose on the Metronome screen, and when the engine hears about it.
//

import Combine
import Foundation

/// The controls own the choice and the engine only plays it, because gameplay uses the same
/// engine and leaves its own tempo in it. The app has one engine, so it also has one of these:
/// every window shows and changes the same choice, also a window opened while the metronome plays.
///
/// The engine starts the bar again, with an accented click, each time its tempo or time
/// signature is set while it plays. So a tempo change waits until the tempo has been still
/// for a moment, and a drag of the slider is heard once.
@MainActor
final class MetronomeControls: ObservableObject {
    static let tempoRange: ClosedRange<Int> = 60...200
    static let timeSignatures: [TimeSignature] = [.twoFour, .threeFour, .fourFour, .fiveFour]

    @Published private(set) var tempo = 120
    @Published private(set) var timeSignature: TimeSignature = .fourFour

    private let metronome: MetronomeEngine
    private let waitForStillness: @MainActor () async -> Void
    private var waitingTempoChange: Task<Void, Never>?
    private var playbackEnds: AnyCancellable?

    /// - Parameter waitForStillness: Tests pass their own, so that they decide when a wait ends.
    init(
        metronome: MetronomeEngine,
        waitForStillness: @escaping @MainActor () async -> Void = {
            try? await Task.sleep(for: .milliseconds(100))
        }
    ) {
        self.metronome = metronome
        self.waitForStillness = waitForStillness
        // Another start, such as a chart's in another window, also ends what played before.
        playbackEnds = metronome.$isEnabled.filter { !$0 }.sink { [weak self] _ in
            self?.dropWaitingTempoChange()
        }
    }

    /// The beat that plays now, or none while stopped.
    var litBeat: Int? {
        metronome.isEnabled ? metronome.currentBeat : nil
    }

    /// In whole percent. The engine's `Float` turns 0.7 into 0.69999999, and the slider's keyboard and
    /// VoiceOver steps would then end where they started.
    var volume: Double {
        (Double(metronome.volume) * 100).rounded() / 100
    }

    func togglePlayback() {
        dropWaitingTempoChange()
        if metronome.isEnabled {
            metronome.stop()
        } else {
            metronome.start(bpm: Double(tempo), timeSignature: timeSignature)
        }
    }

    func setTempo(_ newTempo: Int) {
        let newTempo = min(max(newTempo, Self.tempoRange.lowerBound), Self.tempoRange.upperBound)
        guard newTempo != tempo else { return }
        tempo = newTempo
        guard metronome.isEnabled else { return }

        dropWaitingTempoChange()
        let playingTempo = metronome.bpm
        waitingTempoChange = Task { [weak self, waitForStillness] in
            await waitForStillness()
            guard !Task.isCancelled else { return }
            self?.sendTempo(replacing: playingTempo)
        }
    }

    func setTimeSignature(_ newTimeSignature: TimeSignature) {
        guard newTimeSignature != timeSignature else { return }
        timeSignature = newTimeSignature
        guard metronome.isEnabled else { return }

        dropWaitingTempoChange()
        if metronome.bpm == Double(tempo) {
            metronome.updateTimeSignature(timeSignature)
        } else {
            // Setting both on a running engine would start the bar twice.
            metronome.stop()
            metronome.start(bpm: Double(tempo), timeSignature: timeSignature)
        }
    }

    func setVolume(_ volume: Double) {
        metronome.updateVolume(Float(volume))
    }

    func playTestClick() {
        metronome.testClick()
    }

    func dropWaitingTempoChange() {
        waitingTempoChange?.cancel()
        waitingTempoChange = nil
    }

    /// Sends nothing if the engine got another tempo during the wait: opening a chart sets the chart's.
    private func sendTempo(replacing playingTempo: Double) {
        guard metronome.isEnabled, metronome.bpm == playingTempo, playingTempo != Double(tempo) else { return }
        metronome.updateBPM(Double(tempo))
    }
}
