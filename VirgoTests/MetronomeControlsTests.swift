//
//  MetronomeControlsTests.swift
//  VirgoTests
//
//  What the engine is told, and when, while the player changes tempo and time signature.
//

import Foundation
import Testing
@testable import Virgo

/// Holds each wait until the test ends it, so no check races a clock.
@MainActor
final class HeldWaits {
    private var held: [CheckedContinuation<Void, Never>?] = []

    var count: Int { held.count }
    var isEmpty: Bool { held.isEmpty }

    func wait() async {
        await withCheckedContinuation { held.append($0) }
    }

    func end(_ index: Int) {
        held[index]?.resume()
        held[index] = nil
    }

    func endAll() {
        held.indices.forEach(end)
    }
}

/// Records every tempo written to the engine, also a repeated one: each write restarts the bar.
@MainActor
private final class TempoWriteSpy: MetronomeEngine {
    private(set) var tempoWrites: [Double] = []

    override var bpm: Double {
        didSet { tempoWrites.append(bpm) }
    }

    func forgetWrites() { tempoWrites = [] }
}

extension MetronomeControls {
    /// For hosted views that need the controls but never play.
    static func silent() -> MetronomeControls {
        MetronomeControls(metronome: MetronomeEngine(audioDriver: RecordingAudioDriver()))
    }
}

/// The controls on an engine whose audio, waits and lit beat the test holds.
@MainActor
final class MetronomeTestRig {
    let driver = RecordingAudioDriver()
    let timing = MetronomeTimingEngine()
    let waits = HeldWaits()
    let metronome: MetronomeEngine
    let controls: MetronomeControls

    convenience init(tempo: Int = 120, timeSignature: TimeSignature = .fourFour) {
        self.init(tempo: tempo, timeSignature: timeSignature) { MetronomeEngine(audioDriver: $0, timingEngine: $1) }
    }

    init(
        tempo: Int = 120,
        timeSignature: TimeSignature = .fourFour,
        makeEngine: (RecordingAudioDriver, MetronomeTimingEngine) -> MetronomeEngine
    ) {
        metronome = makeEngine(driver, timing)
        controls = MetronomeControls(metronome: metronome, waitForStillness: waits.wait)
        controls.setTempo(tempo)
        controls.setTimeSignature(timeSignature)
    }

    /// Plays and leaves `beat` lit. In tests, a start moves on to beat 2 by itself and stays there.
    func play(beat: Int = 2) async throws {
        controls.togglePlayback()
        try await waitUntil("playback settles") { self.metronome.isEnabled && self.metronome.currentBeat == 2 }
        timing.currentBeat = beat
        try await waitUntil("beat \(beat) is lit") { self.controls.litBeat == beat }
    }

    /// Every running test ends with this: a change while running starts a real timer.
    func finish() {
        controls.dropWaitingTempoChange()
        metronome.stop()
        waits.endAll()
    }

    func waitUntil(_ what: Comment, _ condition: @escaping () -> Bool) async throws {
        try #require(await TestHelpers.waitFor(condition: condition, checkInterval: 0.005), what)
    }

    /// Ends one wait and lets what follows it run.
    func endWait(_ index: Int) async {
        waits.end(index)
        await settle()
    }

    func settle() async {
        for _ in 0..<10 { await Task.yield() }
        try? await Task.sleep(for: .milliseconds(10))
    }
}

@Suite("Metronome controls", .serialized)
@MainActor
struct MetronomeControlsTests {
    private func spyRig() throws -> (rig: MetronomeTestRig, spy: TempoWriteSpy) {
        let rig = MetronomeTestRig { TempoWriteSpy(audioDriver: $0, timingEngine: $1) }
        return (rig, try #require(rig.metronome as? TempoWriteSpy))
    }

    // MARK: - A chart in another window

    /// Plays the way a chart without a rhythm schedule does. 270 BPM is 180 at 150% speed.
    private func playChart(on metronome: MetronomeEngine, bpm: Double = 270) {
        metronome.startAtTime(
            bpm: bpm, timeSignature: .sixEight, startTime: CFAbsoluteTimeGetCurrent(), totalBeatsElapsed: 0
        )
    }

    @Test("a chart's tempo and signature stay out of the controls and of the next Play")
    func chartSettingsStayOut() async throws {
        let rig = MetronomeTestRig()
        defer { rig.finish() }
        playChart(on: rig.metronome)
        try await rig.waitUntil("the chart plays") { rig.metronome.isEnabled }

        let controls = MetronomeControls(metronome: rig.metronome)
        #expect(controls.tempo == 120)
        #expect(controls.timeSignature == .fourFour)

        rig.metronome.stop()
        try await rig.waitUntil("the chart stops") { !rig.metronome.isEnabled }
        controls.togglePlayback()
        #expect(rig.metronome.bpm == 120)
        #expect(rig.metronome.timeSignature == .fourFour)
    }

    @Test("a waiting tempo does not reach a chart that starts during the wait", arguments: [120.0, 270.0])
    func waitingTempoStaysOutOfChart(chartBPM: Double) async throws {
        let (rig, spy) = try spyRig()
        defer { rig.finish() }
        try await rig.play()
        rig.controls.setTempo(130)
        try await rig.waitUntil("the wait starts") { rig.waits.count == 1 }

        playChart(on: spy, bpm: chartBPM)
        await rig.settle()
        try await rig.waitUntil("the chart plays") { spy.isEnabled }
        spy.forgetWrites()
        await rig.endWait(0)
        #expect(spy.tempoWrites.isEmpty)
    }

    @Test("tempo and signature changes leave a playing chart and its clock alone", arguments: [false, true])
    func changesLeaveChartAlone(metronomePlaysFirst: Bool) async throws {
        let (rig, spy) = try spyRig()
        defer { rig.finish() }
        rig.controls.setTempo(130)
        if metronomePlaysFirst { try await rig.play() }

        let schedule = try oneBarSchedule()
        spy.startAtTime(schedule: schedule, speed: 1, startTime: CFAbsoluteTimeGetCurrent() - 2, elapsedTime: 0)
        await rig.settle()
        try await rig.waitUntil("the chart plays") { spy.isEnabled }
        spy.forgetWrites()
        let stops = rig.driver.stopCallCount
        let clock = try #require(spy.getCurrentPlaybackTime())
        #expect(clock >= 2)

        rig.controls.setTimeSignature(.threeFour)
        rig.controls.setTempo(140)
        await rig.settle()
        #expect(rig.driver.stopCallCount == stops)
        let laterClock = try #require(spy.getCurrentPlaybackTime())
        #expect(laterClock >= clock, "the chart's clock must not go back")
        #expect(spy.tempoWrites.isEmpty)
        #expect(spy.timeSignature == .fourFour)
        #expect(rig.waits.isEmpty)
        #expect(rig.controls.tempo == 140)
        #expect(rig.controls.timeSignature == .threeFour)
    }

    /// One bar of 4/4 at 120 BPM.
    private func oneBarSchedule() throws -> RhythmMetronomeSchedule {
        let bar = RhythmMeasure(
            measureIndex: 0,
            startTick: 0,
            durationTicks: 4,
            timeSignature: .fourFour,
            beatGroups: (0..<4).map {
                RhythmBeatGroup(groupIndex: $0, startTick: $0, durationTicks: 1, isResidual: false)
            },
            engravingSupport: .supported
        )
        return try RhythmMetronomeSchedule(
            timeline: RhythmTimeline(
                ticksPerWholeNote: 4, measures: [bar], eventPositions: [:], bgmStartPosition: nil
            ),
            bpm: 120
        )
    }

    // MARK: - Tempo

    @Test("a running engine gets only the last tempo, once, when its own wait ends")
    func tempoWaitsForStillness() async throws {
        let (rig, spy) = try spyRig()
        defer { rig.finish() }
        try await rig.play()
        spy.forgetWrites()

        for step in 1...3 {
            rig.controls.setTempo(rig.controls.tempo + 1)
            try await rig.waitUntil("wait \(step) starts") { rig.waits.count == step }
        }
        #expect(rig.controls.tempo == 123)
        #expect(spy.bpm == 120)

        await rig.endWait(0)
        await rig.endWait(1)
        #expect(spy.tempoWrites.isEmpty, "an outdated wait must not write")
        await rig.endWait(2)
        #expect(spy.tempoWrites == [123])
    }

    @Test("going back to the engine's tempo before the wait ends writes nothing")
    func tempoAndBackWritesNothing() async throws {
        let (rig, spy) = try spyRig()
        defer { rig.finish() }
        try await rig.play()
        spy.forgetWrites()

        rig.controls.setTempo(123)
        rig.controls.setTempo(120)
        try await rig.waitUntil("both waits start") { rig.waits.count == 2 }
        await rig.endWait(1)
        await rig.endWait(0)
        #expect(spy.tempoWrites.isEmpty)
    }

    @Test("Stop drops a waiting tempo, and the next Play uses it")
    func stopDropsWaitingTempo() async throws {
        let (rig, spy) = try spyRig()
        defer { rig.finish() }
        try await rig.play()
        spy.forgetWrites()

        rig.controls.setTempo(123)
        try await rig.waitUntil("the wait starts") { rig.waits.count == 1 }
        rig.controls.togglePlayback()
        try await rig.waitUntil("playback stops") { !spy.isEnabled }
        await rig.endWait(0)
        #expect(spy.tempoWrites.isEmpty)

        rig.controls.togglePlayback()
        #expect(spy.tempoWrites == [123])
    }

    @Test("steps stop at 60 and 200, and nothing reaches a stopped engine before Play")
    func limitsAndStoppedChanges() async throws {
        let (rig, spy) = try spyRig()
        defer { rig.finish() }

        rig.controls.setTempo(65)
        rig.controls.setTempo(rig.controls.tempo - 10)
        #expect(rig.controls.tempo == 60)
        rig.controls.setTempo(195)
        rig.controls.setTempo(rig.controls.tempo + 10)
        #expect(rig.controls.tempo == 200)
        rig.controls.setTimeSignature(.fiveFour)
        await rig.settle()
        #expect(spy.tempoWrites.isEmpty)
        #expect(spy.timeSignature == .fourFour)
        #expect(rig.waits.isEmpty)

        try await rig.play()
        #expect(spy.tempoWrites == [200])
        #expect(spy.timeSignature == .fiveFour)
    }

    // MARK: - Time signature

    @Test("tempo and signature together stop and start the engine exactly once")
    func combinedChangeRestartsOnce() async throws {
        let (rig, spy) = try spyRig()
        defer { rig.finish() }
        try await rig.play()
        spy.forgetWrites()
        let stops = rig.driver.stopCallCount
        let resumes = rig.driver.resumeCallCount

        rig.controls.setTempo(123)
        try await rig.waitUntil("the wait starts") { rig.waits.count == 1 }
        rig.controls.setTimeSignature(.twoFour)
        #expect(spy.tempoWrites == [123])
        #expect(spy.timeSignature == .twoFour)

        await rig.endWait(0)
        #expect(spy.tempoWrites == [123], "the old wait must not write again")
        #expect(rig.driver.stopCallCount == stops + 1)
        #expect(rig.driver.resumeCallCount == resumes + 1)
        #expect(spy.isEnabled)
    }

    @Test("a signature change alone keeps the engine running, and the selected one does nothing")
    func signatureAlone() async throws {
        let (rig, spy) = try spyRig()
        defer { rig.finish() }
        try await rig.play(beat: 3)
        spy.forgetWrites()
        let stops = rig.driver.stopCallCount

        rig.controls.setTimeSignature(.fourFour)
        await rig.settle()
        #expect(rig.controls.litBeat == 3, "the bar must not start again")

        rig.controls.setTimeSignature(.threeFour)
        #expect(spy.timeSignature == .threeFour)
        #expect(spy.tempoWrites.isEmpty)
        #expect(rig.driver.stopCallCount == stops)
    }

    // MARK: - Volume and Test click

    @Test("keyboard and VoiceOver steps move the volume all the way up and down")
    func volumeSteps() {
        let rig = MetronomeTestRig()
        func steps(_ direction: Int) -> [Int] {
            (1...10).map { _ in
                let next = ToyboxSliderMath.adjusted(rig.controls.volume, direction: direction, in: 0...1, step: nil)
                rig.controls.setVolume(next)
                return Int((rig.metronome.volume * 100).rounded())
            }
        }
        #expect(rig.controls.volume == 0.7)
        #expect(steps(1) == [80, 90, 100, 100, 100, 100, 100, 100, 100, 100])
        #expect(steps(-1) == [90, 80, 70, 60, 50, 40, 30, 20, 10, 0])
    }

    @Test("Test plays one accented click at the current volume, stopped or running")
    func testClick() async throws {
        let rig = MetronomeTestRig()
        defer { rig.finish() }
        rig.controls.setVolume(0.4)

        rig.controls.playTestClick()
        try await rig.play()
        rig.controls.playTestClick()

        let ticks = zip(rig.driver.playedTicksSnapshot, rig.driver.scheduledAudioTimesSnapshot)
        let clicks = ticks.filter { $0.1 == nil }.map(\.0)
        #expect(clicks.count == 2)
        #expect(clicks.allSatisfy { $0.isAccented && $0.volume == 0.4 })
    }
}
