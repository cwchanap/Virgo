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
    /// Whether these controls started what plays. A chart, also one in another window, plays on the same
    /// engine and reads its clock. So its tempo and time signature are not theirs to change.
    private var ownsPlayback = false

    /// - Parameter waitForStillness: Tests pass their own, so that they decide when a wait ends.
    init(
        metronome: MetronomeEngine,
        waitForStillness: @escaping @MainActor () async -> Void = {
            try? await Task.sleep(for: .milliseconds(100))
        }
    ) {
        self.metronome = metronome
        self.waitForStillness = waitForStillness
        // A chart that starts while the metronome plays stops it first.
        playbackEnds = metronome.$isEnabled.filter { !$0 }.sink { [weak self] _ in
            self?.ownsPlayback = false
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
            startPlayback()
        }
    }

    func setTempo(_ newTempo: Int) {
        let newTempo = min(max(newTempo, Self.tempoRange.lowerBound), Self.tempoRange.upperBound)
        guard newTempo != tempo else { return }
        tempo = newTempo
        guard ownsPlayback else { return }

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
        guard ownsPlayback else { return }

        dropWaitingTempoChange()
        if metronome.bpm == Double(tempo) {
            metronome.updateTimeSignature(timeSignature)
        } else {
            // Setting both on a running engine would start the bar twice.
            metronome.stop()
            startPlayback()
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

    private func startPlayback() {
        metronome.start(bpm: Double(tempo), timeSignature: timeSignature)
        // The engine publishes `isEnabled` through the main queue. Behind that, this follows the stop
        // before a restart and comes ahead of a chart that starts later.
        DispatchQueue.main.async { [weak self] in
            self?.ownsPlayback = true
        }
    }

    /// Sends nothing if the engine got another tempo during the wait: opening a chart sets the chart's.
    private func sendTempo(replacing playingTempo: Double) {
        guard ownsPlayback, metronome.bpm == playingTempo, playingTempo != Double(tempo) else { return }
        metronome.updateBPM(Double(tempo))
    }
}
