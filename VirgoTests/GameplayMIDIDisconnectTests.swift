import Testing
import Foundation
@testable import Virgo

@Suite("Gameplay MIDI Disconnect Tests", .serialized)
@MainActor
struct GameplayMIDIDisconnectTests {
    private func createTestPracticeSettings() -> PracticeSettingsService {
        let (userDefaults, _) = TestUserDefaults.makeIsolated()
        return PracticeSettingsService(userDefaults: userDefaults)
    }

    private func createTestChart(noteCount: Int = 4) -> Chart {
        let chart = Chart(difficulty: .medium)

        for index in 0..<noteCount {
            let note = Note(
                interval: .quarter,
                noteType: index.isMultiple(of: 2) ? .bass : .snare,
                measureNumber: (index / 4) + 1,
                measureOffset: Double(index % 4) * 0.25
            )
            chart.notes.append(note)
        }

        return chart
    }

    private func createTestMetronome() -> MetronomeEngine {
        MetronomeEngine(audioDriver: RecordingAudioDriver())
    }

    final class StubMIDISourceProvider: MIDISourceProviding {
        var sources: [MIDISourceDescriptor]

        init(_ sources: [MIDISourceDescriptor]) {
            self.sources = sources
        }

        func currentSources() -> [MIDISourceDescriptor] {
            sources
        }
    }

    final class StubMIDISourceChangeListener: MIDISourceChangeListening {
        func start(_ onChange: @escaping () -> Void) -> Bool { true }
        func stop() {}
    }

    private func makeInputManagerForTest(
        settingsManager: InputSettingsManager,
        selectedSourceID: String?,
        midiMapping: [UInt8: DrumType],
        requiresMIDISourceForGameplay: Bool,
        selectedSourceAvailable: Bool
    ) -> InputManager {
        makeInputManagerAndProvider(
            settingsManager: settingsManager,
            selectedSourceID: selectedSourceID,
            midiMapping: midiMapping,
            requiresMIDISourceForGameplay: requiresMIDISourceForGameplay,
            selectedSourceAvailable: selectedSourceAvailable
        ).manager
    }

    private func makeInputManagerAndProvider(
        settingsManager: InputSettingsManager,
        selectedSourceID: String?,
        midiMapping: [UInt8: DrumType],
        requiresMIDISourceForGameplay: Bool,
        selectedSourceAvailable: Bool
    ) -> (manager: InputManager, provider: StubMIDISourceProvider) {
        if let selectedSourceID {
            settingsManager.setSelectedMIDISource(id: selectedSourceID, displayName: "TD-17")
        }

        for (note, drumType) in midiMapping {
            settingsManager.setMidiMapping(note, for: drumType)
        }

        let sources: [MIDISourceDescriptor]
        if selectedSourceAvailable, let selectedSourceID {
            sources = [
                MIDISourceDescriptor(id: selectedSourceID, displayName: "TD-17", isConnected: true)
            ]
        } else {
            sources = []
        }

        let provider = StubMIDISourceProvider(sources)
        let registry = MIDIDeviceRegistry(
            settingsManager: settingsManager,
            sourceProvider: provider,
            sourceChangeListener: StubMIDISourceChangeListener()
        )
        let manager = InputManager(
            settingsManager: settingsManager,
            deviceRegistry: registry,
            diagnosticsStore: MIDIDiagnosticsStore(),
            learnSession: MIDILearnSession(settingsManager: settingsManager)
        )
        manager.requiresMIDISourceForGameplay = requiresMIDISourceForGameplay
        manager.reloadMappingsFromSettings()
        return (manager, provider)
    }

    private func setCoreMIDISourceAvailable(
        _ available: Bool,
        provider: StubMIDISourceProvider
    ) {
        provider.sources = available
            ? [MIDISourceDescriptor(id: "coremidi:2", displayName: "TD-17", isConnected: true)]
            : []
    }

    private func makeGatedViewModel(
        settingsManager: InputSettingsManager,
        selectedSourceAvailable: Bool
    ) async -> (viewModel: GameplayViewModel, provider: StubMIDISourceProvider) {
        let viewModel = GameplayViewModel(
            chart: createTestChart(),
            metronome: createTestMetronome(),
            practiceSettings: createTestPracticeSettings()
        )
        let pair = makeInputManagerAndProvider(
            settingsManager: settingsManager,
            selectedSourceID: "coremidi:2",
            midiMapping: [38: .snare],
            requiresMIDISourceForGameplay: true,
            selectedSourceAvailable: selectedSourceAvailable
        )
        viewModel.inputManager = pair.manager
        await viewModel.loadChartData()
        await viewModel.setupGameplay()
        return (viewModel, pair.provider)
    }

    @Test("startPlayback refuses MIDI gameplay when a selected source is unavailable")
    func testStartPlaybackRequiresAvailableMIDISource() async throws {
        let (settingsManager, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "GameplayMIDIDisconnectTests.testStartPlaybackRequiresAvailableMIDISource"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let chart = createTestChart()
        let metronome = createTestMetronome()
        let viewModel = GameplayViewModel(
            chart: chart,
            metronome: metronome,
            practiceSettings: createTestPracticeSettings()
        )
        defer { viewModel.cleanup() }

        viewModel.inputManager = makeInputManagerForTest(
            settingsManager: settingsManager,
            selectedSourceID: "coremidi:2",
            midiMapping: [38: .snare],
            requiresMIDISourceForGameplay: true,
            selectedSourceAvailable: false
        )
        await viewModel.loadChartData()
        await viewModel.setupGameplay()

        viewModel.startPlayback()

        #expect(viewModel.isPlaying == false)
        #expect(viewModel.isShowingMIDIDeviceAlert == true)
        #expect(viewModel.midiDeviceAlertMessage.contains("Reconnect"))
    }

    @Test("startPlayback prompts for source selection when no MIDI source is selected")
    func testStartPlaybackPromptsForSourceSelection() async throws {
        let (settingsManager, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "GameplayMIDIDisconnectTests.testStartPlaybackPromptsForSourceSelection"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let chart = createTestChart()
        let metronome = createTestMetronome()
        let viewModel = GameplayViewModel(
            chart: chart,
            metronome: metronome,
            practiceSettings: createTestPracticeSettings()
        )
        defer { viewModel.cleanup() }

        viewModel.inputManager = makeInputManagerForTest(
            settingsManager: settingsManager,
            selectedSourceID: nil,
            midiMapping: [:],
            requiresMIDISourceForGameplay: true,
            selectedSourceAvailable: false
        )
        await viewModel.loadChartData()
        await viewModel.setupGameplay()

        viewModel.startPlayback()

        #expect(viewModel.isPlaying == false)
        #expect(viewModel.isShowingMIDIDeviceAlert == true)
        #expect(viewModel.midiDeviceAlertMessage.contains("Select"))
    }

    @Test("startPlayback reloads a newly persisted selected source before gating MIDI gameplay")
    func testStartPlaybackReloadsPersistedSelectedSourceBeforeGatingGameplay() async throws {
        let (staleSettingsManager, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "GameplayMIDIDisconnectTests.testStartPlaybackReloadsPersistedSelectedSourceBeforeGatingGameplay"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let chart = createTestChart()
        let metronome = createTestMetronome()
        let viewModel = GameplayViewModel(
            chart: chart,
            metronome: metronome,
            practiceSettings: createTestPracticeSettings()
        )
        defer { viewModel.cleanup() }

        let registry = MIDIDeviceRegistry(
            settingsManager: staleSettingsManager,
            sourceProvider: StubMIDISourceProvider([
                MIDISourceDescriptor(id: "coremidi:2", displayName: "TD-17", isConnected: true)
            ]),
            sourceChangeListener: StubMIDISourceChangeListener()
        )
        let manager = InputManager(
            settingsManager: staleSettingsManager,
            deviceRegistry: registry,
            diagnosticsStore: MIDIDiagnosticsStore(),
            learnSession: MIDILearnSession(settingsManager: staleSettingsManager)
        )
        manager.requiresMIDISourceForGameplay = true

        let settingsViewManager = InputSettingsManager(userDefaults: userDefaults)
        settingsViewManager.setSelectedMIDISource(id: "coremidi:2", displayName: "TD-17")

        viewModel.inputManager = manager
        await viewModel.loadChartData()
        await viewModel.setupGameplay()

        viewModel.startPlayback()

        #expect(viewModel.isShowingMIDIDeviceAlert == false)
        #expect(viewModel.midiDeviceAlertMessage.isEmpty)
        #expect(viewModel.isPlaying == true)
    }

    @Test("resume playback reloads persisted keyboard and MIDI mappings before resuming")
    func testResumePlaybackReloadsPersistedMappingsBeforeResuming() async throws {
        let (staleSettingsManager, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "GameplayMIDIDisconnectTests.testResumePlaybackReloadsPersistedMappingsBeforeResuming"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        staleSettingsManager.setKeyBinding("x", for: .snare)

        let chart = createTestChart()
        let metronome = createTestMetronome()
        let viewModel = GameplayViewModel(
            chart: chart,
            metronome: metronome,
            practiceSettings: createTestPracticeSettings()
        )
        defer { viewModel.cleanup() }

        viewModel.inputManager = makeInputManagerForTest(
            settingsManager: staleSettingsManager,
            selectedSourceID: "coremidi:2",
            midiMapping: [38: .snare],
            requiresMIDISourceForGameplay: true,
            selectedSourceAvailable: true
        )
        await viewModel.loadChartData()
        await viewModel.setupGameplay()

        #expect(viewModel.inputManager.getKeyboardMapping()["x"] == .snare)
        #expect(viewModel.inputManager.getMIDIMapping()[38] == .snare)

        viewModel.startPlayback()
        viewModel.pausePlayback()
        viewModel.pausedElapsedTime = 0.5

        let settingsViewManager = InputSettingsManager(userDefaults: userDefaults)
        settingsViewManager.setKeyBinding("k", for: .snare)
        settingsViewManager.setMidiMapping(60, for: .snare)

        viewModel.startPlayback()

        #expect(viewModel.isPlaying == true)
        #expect(viewModel.inputManager.getKeyboardMapping()["k"] == .snare)
        #expect(viewModel.inputManager.getKeyboardMapping()["x"] == nil)
        #expect(viewModel.inputManager.getMIDIMapping()[60] == .snare)
        #expect(viewModel.inputManager.getMIDIMapping()[38] == nil)
    }

    @Test("selected source disconnect auto-pauses active gameplay")
    func testSelectedSourceDisconnectAutoPausesGameplay() async throws {
        let (settingsManager, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "GameplayMIDIDisconnectTests.testSelectedSourceDisconnectAutoPausesGameplay"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let chart = createTestChart()
        let metronome = createTestMetronome()
        let viewModel = GameplayViewModel(
            chart: chart,
            metronome: metronome,
            practiceSettings: createTestPracticeSettings()
        )
        defer { viewModel.cleanup() }

        viewModel.inputManager = makeInputManagerForTest(
            settingsManager: settingsManager,
            selectedSourceID: "coremidi:2",
            midiMapping: [38: .snare],
            requiresMIDISourceForGameplay: true,
            selectedSourceAvailable: true
        )
        await viewModel.loadChartData()
        await viewModel.setupGameplay()
        viewModel.startPlayback()

        viewModel.handleSelectedMIDISourceDisconnect()

        #expect(viewModel.isPlaying == false)
        #expect(viewModel.isShowingMIDIDeviceAlert == true)
    }

    @Test("macOS playback proceeds ungated when a source preference exists but device is unavailable")
    func testMacOSPlaybackUngatedWhenPreferenceExistsButDeviceUnavailable() async throws {
        let (settingsManager, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "GameplayMIDIDisconnectTests.testMacOSPlaybackUngatedWhenPreferenceExistsButDeviceUnavailable"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let chart = createTestChart()
        let metronome = createTestMetronome()
        let viewModel = GameplayViewModel(
            chart: chart,
            metronome: metronome,
            practiceSettings: createTestPracticeSettings()
        )
        defer { viewModel.cleanup() }

        viewModel.inputManager = makeInputManagerForTest(
            settingsManager: settingsManager,
            selectedSourceID: "coremidi:2",
            midiMapping: [38: .snare],
            requiresMIDISourceForGameplay: false,
            selectedSourceAvailable: false
        )
        await viewModel.loadChartData()
        await viewModel.setupGameplay()

        viewModel.startPlayback()

        #expect(viewModel.isPlaying == true)
        #expect(viewModel.isShowingMIDIDeviceAlert == false)
    }

    @Test("wireInputHandler routes selected-source disconnects through the input manager delegate")
    func testWireInputHandlerRoutesSelectedSourceDisconnects() async throws {
        let (settingsManager, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "GameplayMIDIDisconnectTests.testWireInputHandlerRoutesSelectedSourceDisconnects"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let chart = createTestChart()
        let metronome = createTestMetronome()
        let viewModel = GameplayViewModel(
            chart: chart,
            metronome: metronome,
            practiceSettings: createTestPracticeSettings()
        )
        defer { viewModel.cleanup() }

        viewModel.inputManager = makeInputManagerForTest(
            settingsManager: settingsManager,
            selectedSourceID: "coremidi:2",
            midiMapping: [38: .snare],
            requiresMIDISourceForGameplay: true,
            selectedSourceAvailable: true
        )
        viewModel.inputManager.delegate = viewModel.inputHandler
        viewModel.wireInputHandler()
        await viewModel.loadChartData()
        await viewModel.setupGameplay()
        viewModel.startPlayback()

        viewModel.inputManager.handleSelectedSourceDisconnect(sourceID: "coremidi:2")

        #expect(viewModel.isPlaying == false)
        #expect(viewModel.isShowingMIDIDeviceAlert == true)
    }

    @Test("selected-source disconnect is ignored on macOS when keyboard input is available")
    func testSelectedSourceDisconnectIgnoredOnMacOSWhenKeyboardAvailable() async throws {
        let (settingsManager, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "GameplayMIDIDisconnectTests.testSelectedSourceDisconnectIgnoredOnMacOSWhenKeyboardAvailable"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let chart = createTestChart()
        let metronome = createTestMetronome()
        let viewModel = GameplayViewModel(
            chart: chart,
            metronome: metronome,
            practiceSettings: createTestPracticeSettings()
        )
        defer { viewModel.cleanup() }

        viewModel.inputManager = makeInputManagerForTest(
            settingsManager: settingsManager,
            selectedSourceID: "coremidi:2",
            midiMapping: [38: .snare],
            requiresMIDISourceForGameplay: false,
            selectedSourceAvailable: true
        )
        viewModel.inputManager.delegate = viewModel.inputHandler
        viewModel.wireInputHandler()
        await viewModel.loadChartData()
        await viewModel.setupGameplay()
        viewModel.startPlayback()

        viewModel.inputManager.handleSelectedSourceDisconnect(sourceID: "coremidi:2")

        #expect(viewModel.isPlaying == true)
        #expect(viewModel.isShowingMIDIDeviceAlert == false)
    }

    @Test("keyboard-first macOS playback remains ungated when no MIDI source is selected")
    func testKeyboardFirstMacOSPlaybackRemainsUngatedWithoutSelectedSource() async throws {
        let (settingsManager, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "GameplayMIDIDisconnectTests.testKeyboardFirstMacOSPlaybackRemainsUngatedWithoutSelectedSource"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let chart = createTestChart()
        let metronome = createTestMetronome()
        let viewModel = GameplayViewModel(
            chart: chart,
            metronome: metronome,
            practiceSettings: createTestPracticeSettings()
        )
        defer { viewModel.cleanup() }

        viewModel.inputManager = makeInputManagerForTest(
            settingsManager: settingsManager,
            selectedSourceID: nil,
            midiMapping: [:],
            requiresMIDISourceForGameplay: false,
            selectedSourceAvailable: false
        )
        await viewModel.loadChartData()
        await viewModel.setupGameplay()

        viewModel.startPlayback()

        #expect(viewModel.isPlaying == true)
        #expect(viewModel.isShowingMIDIDeviceAlert == false)
    }

    @Test("handleSelectedMIDISourceDisconnect shows reselect message when not playing")
    func disconnectMessageWhenNotPlaying() async throws {
        let vm = GameplayViewModelTestSupport.makeViewModel(noteCount: 4)
        await vm.loadChartData()
        await vm.setupGameplay(loadPersistedSpeed: false)
        defer { vm.cleanup() }

        vm.inputManager.requiresMIDISourceForGameplay = true
        vm.handleSelectedMIDISourceDisconnect()

        #expect(vm.isShowingMIDIDeviceAlert == true)
        #expect(vm.midiDeviceAlertMessage == "Reconnect or reselect your MIDI device before starting.")
    }

    @Test("disconnect while playing offers Resume through a refused retry until playback resumes")
    func testDisconnectOffersResumeThroughRefusedRetryUntilResumed() async throws {
        let (settingsManager, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "GameplayMIDIDisconnectTests.testDisconnectOffersResumeThroughRefusedRetry"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let (viewModel, provider) = await makeGatedViewModel(
            settingsManager: settingsManager,
            selectedSourceAvailable: true
        )
        defer { viewModel.cleanup() }

        viewModel.startPlayback()
        #expect(viewModel.isPlaying)
        let resumeMessage = "Your selected MIDI device disconnected. Reconnect it, then resume when ready."

        // (a) Disconnect while playing marks the interrupted run.
        viewModel.handleSelectedMIDISourceDisconnect()
        #expect(viewModel.isPlaying == false)
        #expect(viewModel.isShowingMIDIDeviceAlert == true)
        #expect(viewModel.midiAlertOffersResume == true)
        #expect(viewModel.midiDeviceAlertMessage == resumeMessage)

        // (b) A source-unavailable retry is refused but keeps Resume offered.
        setCoreMIDISourceAvailable(false, provider: provider)
        viewModel.togglePlayback()
        #expect(viewModel.isPlaying == false)
        #expect(viewModel.isShowingMIDIDeviceAlert == true)
        #expect(viewModel.midiAlertOffersResume == true)
        #expect(viewModel.midiDeviceAlertMessage == resumeMessage)

        // (c) Reconnecting and resuming clears the alert and Resume offer.
        setCoreMIDISourceAvailable(true, provider: provider)
        viewModel.togglePlayback()
        #expect(viewModel.isPlaying == true)
        #expect(viewModel.isShowingMIDIDeviceAlert == false)
        #expect(viewModel.midiDeviceAlertMessage.isEmpty)
        #expect(viewModel.midiAlertOffersResume == false)
    }

    @Test("restart after a disconnect clears the alert, message and Resume offer")
    func testRestartAfterDisconnectClearsResumeOffer() async throws {
        let (settingsManager, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "GameplayMIDIDisconnectTests.testRestartAfterDisconnectClearsResumeOffer"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let (viewModel, provider) = await makeGatedViewModel(
            settingsManager: settingsManager,
            selectedSourceAvailable: true
        )
        defer { viewModel.cleanup() }

        viewModel.startPlayback()
        viewModel.handleSelectedMIDISourceDisconnect()
        #expect(viewModel.isShowingMIDIDeviceAlert == true)
        #expect(viewModel.midiAlertOffersResume == true)

        viewModel.restartPlayback()

        #expect(viewModel.isPlaying == false)
        #expect(viewModel.isShowingMIDIDeviceAlert == false)
        #expect(viewModel.midiDeviceAlertMessage.isEmpty)
        #expect(viewModel.midiAlertOffersResume == false)

        // Still unavailable: the next Play hits the start gate and shows
        // fresh-start guidance without a stale Resume offer.
        setCoreMIDISourceAvailable(false, provider: provider)
        viewModel.togglePlayback()
        #expect(viewModel.isPlaying == false)
        #expect(viewModel.isShowingMIDIDeviceAlert == true)
        #expect(viewModel.midiAlertOffersResume == false)
        #expect(viewModel.midiDeviceAlertMessage == "Reconnect or select your MIDI device before starting.")
    }

    @Test("a fresh blocked start shows the alert without offering Resume")
    func testFreshBlockedStartDoesNotOfferResume() async throws {
        let (settingsManager, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "GameplayMIDIDisconnectTests.testFreshBlockedStartDoesNotOfferResume"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let (viewModel, _) = await makeGatedViewModel(
            settingsManager: settingsManager,
            selectedSourceAvailable: false
        )
        defer { viewModel.cleanup() }

        viewModel.startPlayback()

        #expect(viewModel.isPlaying == false)
        #expect(viewModel.isShowingMIDIDeviceAlert == true)
        #expect(viewModel.midiAlertOffersResume == false)
    }

    @Test("cleanup clears the Resume offer")
    func testCleanupClearsResumeOffer() async throws {
        let (settingsManager, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "GameplayMIDIDisconnectTests.testCleanupClearsResumeOffer"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let (viewModel, _) = await makeGatedViewModel(
            settingsManager: settingsManager,
            selectedSourceAvailable: true
        )
        viewModel.startPlayback()
        viewModel.handleSelectedMIDISourceDisconnect()
        #expect(viewModel.midiAlertOffersResume == true)
        #expect(viewModel.isShowingMIDIDeviceAlert == true)

        viewModel.cleanup()

        #expect(viewModel.midiAlertOffersResume == false)
        #expect(viewModel.isShowingMIDIDeviceAlert == false)
        #expect(viewModel.midiDeviceAlertMessage.isEmpty)
    }
}
