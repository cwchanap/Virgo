import Testing
import Foundation
@testable import Virgo

@Suite("InputSettingsManager Tests", .serialized)
@MainActor
struct InputSettingsManagerTests {
    private enum TestCodingError: Error {
        case encodeFailure
    }

    private struct FailingSelectedSourceCoder: InputSettingsCoding {
        func encode<T>(_ value: T) throws -> Data where T: Encodable {
            if value is SelectedMIDISource {
                throw TestCodingError.encodeFailure
            }
            return try JSONEncoder().encode(value)
        }

        func decode<T>(_ type: T.Type, from data: Data) throws -> T where T: Decodable {
            try JSONDecoder().decode(type, from: data)
        }
    }

    private func makeUserDefaults(
        _ name: String
    ) -> (UserDefaults, String) {
        TestUserDefaults.makeIsolated(suiteName: "InputSettingsManagerTests.\(name)")
    }

    @Test("Initialization uses the defaults when nothing is stored, and writes nothing")
    func testInitializationSeedsDefaults() {
        let (userDefaults, suiteName) = makeUserDefaults("testInitializationSeedsDefaults")
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let manager = InputSettingsManager(userDefaults: userDefaults)

        let keyboard = manager.getKeyboardMappings()
        #expect(keyboard.count == 9)
        #expect(keyboard["space"] == .kick)
        #expect(keyboard["f"] == .snare)
        #expect(keyboard["semicolon"] == .ride)

        let midi = manager.getMidiMappings()
        #expect(midi.count == 10)
        #expect(midi[36] == .kick)
        #expect(midi[44] == .hiHatPedal)
        #expect(midi[56] == .cowbell)

        // A write here would reach every other manager, and each of them would load and write again.
        #expect(userDefaults.data(forKey: "InputSettingsKeyboardMappings") == nil)
        #expect(userDefaults.data(forKey: "InputSettingsMidiMappings") == nil)
    }

    @Test("Initialization loads persisted keyboard and MIDI mappings")
    func testInitializationLoadsPersistedMappings() throws {
        let (userDefaults, suiteName) = makeUserDefaults("testInitializationLoadsPersistedMappings")
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let encodedKeyboard = try JSONEncoder().encode([
            "q": "snare",
            "w": "kick",
            "e": "invalid-drum"
        ])
        let persistedMidi: [UInt8: String] = [
            UInt8(10): "ride",
            UInt8(11): "tom1",
            UInt8(12): "unknown"
        ]
        let encodedMidi = try JSONEncoder().encode(persistedMidi)

        userDefaults.set(encodedKeyboard, forKey: "InputSettingsKeyboardMappings")
        userDefaults.set(encodedMidi, forKey: "InputSettingsMidiMappings")

        let manager = InputSettingsManager(userDefaults: userDefaults)

        let keyboard = manager.getKeyboardMappings()
        #expect(keyboard.count == 2)
        #expect(keyboard["q"] == .snare)
        #expect(keyboard["w"] == .kick)
        #expect(keyboard["e"] == nil)

        let midi = manager.getMidiMappings()
        #expect(midi.count == 2)
        #expect(midi[10] == .ride)
        #expect(midi[11] == .tom1)
        #expect(midi[12] == nil)
    }

    @Test("Invalid persisted payload falls back to defaults")
    func testInvalidPersistedDataFallsBackToDefaults() {
        let (userDefaults, suiteName) = makeUserDefaults("testInvalidPersistedDataFallsBackToDefaults")
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        userDefaults.set(Data("not-json".utf8), forKey: "InputSettingsKeyboardMappings")
        userDefaults.set(Data("still-not-json".utf8), forKey: "InputSettingsMidiMappings")

        let manager = InputSettingsManager(userDefaults: userDefaults)

        #expect(manager.getKeyboardMappings()["space"] == .kick)
        #expect(manager.getMidiMappings()[36] == .kick)
    }

    @Test("setKeyBinding enforces unique key and unique drum mapping")
    func testSetKeyBindingConflictResolution() {
        let (userDefaults, suiteName) = makeUserDefaults("testSetKeyBindingConflictResolution")
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let manager = InputSettingsManager(userDefaults: userDefaults)

        manager.setKeyBinding("x", for: .kick)
        #expect(manager.getKeyBinding(for: .kick) == "x")
        #expect(manager.getKeyboardMappings()["space"] == nil)

        manager.setKeyBinding("x", for: .snare)
        #expect(manager.getKeyBinding(for: .snare) == "x")
        #expect(manager.getKeyBinding(for: .kick) == nil)
    }

    @Test("removeKeyBinding persists removal across manager instances")
    func testRemoveKeyBindingPersistence() {
        let (userDefaults, suiteName) = makeUserDefaults("testRemoveKeyBindingPersistence")
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let manager = InputSettingsManager(userDefaults: userDefaults)
        manager.setKeyBinding("z", for: .ride)
        #expect(manager.getKeyBinding(for: .ride) == "z")

        manager.removeKeyBinding(for: .ride)
        #expect(manager.getKeyBinding(for: .ride) == nil)

        let reloadedManager = InputSettingsManager(userDefaults: userDefaults)
        #expect(reloadedManager.getKeyBinding(for: .ride) == nil)
    }

    @Test("setMidiMapping and removeMidiMapping enforce uniqueness and persist")
    func testMidiMappingLifecycle() {
        let (userDefaults, suiteName) = makeUserDefaults("testMidiMappingLifecycle")
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let manager = InputSettingsManager(userDefaults: userDefaults)

        manager.setMidiMapping(60, for: .snare)
        #expect(manager.getMidiMapping(for: .snare) == 60)
        #expect(manager.getMidiMappings()[38] == nil)

        manager.setMidiMapping(60, for: .kick)
        #expect(manager.getMidiMapping(for: .kick) == 60)
        #expect(manager.getMidiMapping(for: .snare) == nil)

        manager.removeMidiMapping(for: .kick)
        #expect(manager.getMidiMapping(for: .kick) == nil)

        let reloadedManager = InputSettingsManager(userDefaults: userDefaults)
        #expect(reloadedManager.getMidiMapping(for: .kick) == nil)
    }

    @Test("resetToDefaults restores default keyboard and MIDI values")
    func testResetToDefaults() {
        let (userDefaults, suiteName) = makeUserDefaults("testResetToDefaults")
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let manager = InputSettingsManager(userDefaults: userDefaults)
        manager.setKeyBinding("x", for: .kick)
        manager.setMidiMapping(10, for: .snare)

        manager.resetToDefaults()

        #expect(manager.getKeyBinding(for: .kick) == "space")
        #expect(manager.getKeyBinding(for: .snare) == "f")
        #expect(manager.getMidiMapping(for: .kick) == 36)
        #expect(manager.getMidiMapping(for: .snare) == 38)
    }

    @Test("Each change is written in the stored format")
    func testChangesWritePersistedData() throws {
        let (userDefaults, suiteName) = makeUserDefaults("testChangesWritePersistedData")
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let manager = InputSettingsManager(userDefaults: userDefaults)
        manager.setKeyBinding("x", for: .kick)
        manager.setMidiMapping(99, for: .ride)
        manager.setSelectedMIDISource(id: "device-123", displayName: "Test Device")

        let keyboardData = userDefaults.data(forKey: "InputSettingsKeyboardMappings")
        let midiData = userDefaults.data(forKey: "InputSettingsMidiMappings")
        let sourceData = userDefaults.data(forKey: "InputSettingsSelectedMIDISource")

        #expect(keyboardData != nil)
        #expect(midiData != nil)
        #expect(sourceData != nil)

        guard let keyboardData, let midiData, let sourceData else {
            return
        }

        let keyboardPayload = try JSONDecoder().decode([String: String].self, from: keyboardData)
        let midiPayload = try JSONDecoder().decode([UInt8: String].self, from: midiData)
        let sourcePayload = try JSONDecoder().decode(SelectedMIDISource.self, from: sourceData)

        #expect(keyboardPayload["x"] == "kick")
        #expect(midiPayload[99] == "ride")
        #expect(sourcePayload.id == "device-123")
        #expect(sourcePayload.displayName == "Test Device")
    }

    @Test("DrumType.fromString converts known values and rejects unknown values")
    func testDrumTypeFromStringMapping() {
        #expect(DrumType.fromString("kick") == .kick)
        #expect(DrumType.fromString("snare") == .snare)
        #expect(DrumType.fromString("hiHat") == .hiHat)
        #expect(DrumType.fromString("hiHatPedal") == .hiHatPedal)
        #expect(DrumType.fromString("crash") == .crash)
        #expect(DrumType.fromString("ride") == .ride)
        #expect(DrumType.fromString("tom1") == .tom1)
        #expect(DrumType.fromString("tom2") == .tom2)
        #expect(DrumType.fromString("tom3") == .tom3)
        #expect(DrumType.fromString("cowbell") == .cowbell)
        #expect(DrumType.fromString("unknown") == nil)
    }

    @Test("Selected MIDI source persists across manager instances")
    func testSelectedMIDISourcePersistence() {
        let (userDefaults, suiteName) = makeUserDefaults("testSelectedMIDISourcePersistence")
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let manager = InputSettingsManager(userDefaults: userDefaults)
        manager.setSelectedMIDISource(id: "device-123", displayName: "USB MIDI Device")

        #expect(manager.getSelectedMIDISource()?.id == "device-123")
        #expect(manager.getSelectedMIDISource()?.displayName == "USB MIDI Device")

        let reloadedManager = InputSettingsManager(userDefaults: userDefaults)
        #expect(reloadedManager.getSelectedMIDISource()?.id == "device-123")
        #expect(reloadedManager.getSelectedMIDISource()?.displayName == "USB MIDI Device")
    }

    @Test("failed selected-source encoding does not delete the previously persisted value")
    func failedSelectedSourceEncodingDoesNotDeletePersistedValue() {
        let (userDefaults, suiteName) = makeUserDefaults("failedSelectedSourceEncodingDoesNotDeletePersistedValue")
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let persistedValue = SelectedMIDISource(id: "device-123", displayName: "USB MIDI Device")
        userDefaults.set(try! JSONEncoder().encode(persistedValue), forKey: "InputSettingsSelectedMIDISource")

        let manager = InputSettingsManager(
            userDefaults: userDefaults,
            coding: FailingSelectedSourceCoder()
        )

        manager.setSelectedMIDISource(id: "device-456", displayName: "New Device")

        let reloadedManager = InputSettingsManager(userDefaults: userDefaults)
        #expect(reloadedManager.getSelectedMIDISource()?.id == "device-123")
        #expect(reloadedManager.getSelectedMIDISource()?.displayName == "USB MIDI Device")
    }

    @Test("resetToDefaults keeps the chosen MIDI source")
    func testResetToDefaultsKeepsSelectedMIDISource() {
        let (userDefaults, suiteName) = makeUserDefaults("testResetToDefaultsKeepsSelectedMIDISource")
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let manager = InputSettingsManager(userDefaults: userDefaults)
        manager.setSelectedMIDISource(id: "device-456", displayName: "Another Device")

        manager.resetToDefaults()

        #expect(manager.getSelectedMIDISource()?.id == "device-456")
        #expect(InputSettingsManager(userDefaults: userDefaults).getSelectedMIDISource()?.id == "device-456")
    }

    /// Two windows have a manager each, for the same settings.
    @Test("A change made through one manager appears in another, and both changes are kept")
    func managersShareTheMappings() async throws {
        let (userDefaults, suiteName) = makeUserDefaults("managersShareTheMappings")
        defer { userDefaults.removePersistentDomain(forName: suiteName) }
        let first = InputSettingsManager(userDefaults: userDefaults)
        let second = InputSettingsManager(userDefaults: userDefaults)

        first.setKeyBinding("x", for: .kick)
        first.setMidiMapping(60, for: .cowbell)
        // Straight away, before the second one has heard of the first change.
        second.setKeyBinding("y", for: .snare)
        second.setMidiMapping(61, for: .ride)
        second.setSelectedMIDISource(id: "device-1", displayName: "TD-17")
        #expect(second.getKeyBinding(for: .kick) == "x")
        #expect(second.getMidiMapping(for: .cowbell) == 60)

        for _ in 0..<100 where first.getSelectedMIDISource() == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(first.getSelectedMIDISource()?.id == "device-1")
        #expect(first.getKeyBinding(for: .snare) == "y")
        #expect(first.getMidiMapping(for: .ride) == 61)
    }

    @Test("clearSelectedMIDISource persists removal across manager instances")
    func testClearSelectedMIDISourcePersistence() {
        let (userDefaults, suiteName) = makeUserDefaults("testClearSelectedMIDISourcePersistence")
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let manager = InputSettingsManager(userDefaults: userDefaults)
        manager.setSelectedMIDISource(id: "device-789", displayName: "Test Device")
        #expect(manager.getSelectedMIDISource() != nil)

        manager.clearSelectedMIDISource()
        #expect(manager.getSelectedMIDISource() == nil)

        let reloadedManager = InputSettingsManager(userDefaults: userDefaults)
        #expect(reloadedManager.getSelectedMIDISource() == nil)
    }

    @Test("A corrupt MIDI source counts as none, and a new choice replaces it")
    func testCorruptSelectedMIDISourceIsReplaced() {
        let (userDefaults, suiteName) = makeUserDefaults("testCorruptSelectedMIDISourceIsReplaced")
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        // Plant corrupt data that will fail to decode
        userDefaults.set(Data("not-json".utf8), forKey: "InputSettingsSelectedMIDISource")

        let manager = InputSettingsManager(userDefaults: userDefaults)
        #expect(manager.getSelectedMIDISource() == nil)

        manager.setSelectedMIDISource(id: "device-1", displayName: "TD-17")
        #expect(InputSettingsManager(userDefaults: userDefaults).getSelectedMIDISource()?.id == "device-1")
    }

    @Test("Injected user defaults keep settings isolated between stores")
    func testInjectedUserDefaultsIsolation() {
        let (firstDefaults, firstSuiteName) = makeUserDefaults("testInjectedUserDefaultsIsolation.first")
        defer { firstDefaults.removePersistentDomain(forName: firstSuiteName) }
        let (secondDefaults, secondSuiteName) = makeUserDefaults("testInjectedUserDefaultsIsolation.second")
        defer { secondDefaults.removePersistentDomain(forName: secondSuiteName) }

        let firstManager = InputSettingsManager(userDefaults: firstDefaults)
        let secondManager = InputSettingsManager(userDefaults: secondDefaults)

        firstManager.setMidiMapping(60, for: .snare)
        firstManager.setSelectedMIDISource(id: "device-1", displayName: "First Device")

        #expect(secondManager.getMidiMapping(for: .snare) == 38)
        #expect(secondManager.getSelectedMIDISource() == nil)
    }

    // MARK: - DrumNotationSettingsManager
    // (consolidated from InputNotationCoverageTests — the notation settings
    // manager's persistence contract had no non-campaign owner)

    @Test("DrumNotationSettingsManager seeds notePositions in init without calling loadSettings")
    func drumNotationSettingsManagerInitSeedsPositions() async throws {
        try await TestSetup.withTestSetup {
            let (userDefaults, _) = TestUserDefaults.makeIsolated()

            // Do NOT call loadSettings() — positions should be seeded from init
            let manager = DrumNotationSettingsManager(userDefaults: userDefaults)

            for drumType in DrumType.allCases {
                #expect(
                    manager.getNotePosition(for: drumType) == drumType.notePosition,
                    "Expected default position for \(drumType) from init-seeded dictionary"
                )
            }
        }
    }

    @Test("DrumNotationSettingsManager seeds persisted overrides in init")
    func drumNotationSettingsManagerInitSeedsPersistedOverrides() async throws {
        try await TestSetup.withTestSetup {
            let (userDefaults, _) = TestUserDefaults.makeIsolated()

            // Persist a custom override, then create a fresh manager
            let firstManager = DrumNotationSettingsManager(userDefaults: userDefaults)
            firstManager.setNotePosition(.belowLine6, for: .snare)

            let freshManager = DrumNotationSettingsManager(userDefaults: userDefaults)
            // Must pick up the persisted override without needing loadSettings()
            #expect(
                freshManager.getNotePosition(for: .snare) == .belowLine6,
                "Init-seeded positions must include persisted overrides"
            )
        }
    }

    @Test("DrumNotationSettingsManager loads defaults when no persisted state exists")
    func drumNotationSettingsManagerDefaultsOnFirstLoad() async throws {
        try await TestSetup.withTestSetup {
            let (userDefaults, _) = TestUserDefaults.makeIsolated()

            let manager = DrumNotationSettingsManager(userDefaults: userDefaults)
            manager.loadSettings()

            for drumType in DrumType.allCases {
                #expect(
                    manager.getNotePosition(for: drumType) == drumType.notePosition,
                    "Expected default position for \(drumType)"
                )
            }
        }
    }

    @Test("DrumNotationSettingsManager persists custom position across manager instances")
    func drumNotationSettingsManagerPersistenceAcrossInstances() async throws {
        try await TestSetup.withTestSetup {
            let (userDefaults, _) = TestUserDefaults.makeIsolated()

            let manager = DrumNotationSettingsManager(userDefaults: userDefaults)
            manager.loadSettings()
            manager.setNotePosition(.belowLine6, for: .snare)
            #expect(manager.getNotePosition(for: .snare) == .belowLine6)

            let reloaded = DrumNotationSettingsManager(userDefaults: userDefaults)
            reloaded.loadSettings()
            #expect(reloaded.getNotePosition(for: .snare) == .belowLine6)
        }
    }

    @Test("DrumNotationSettingsManager resetToDefaults restores all drum type positions")
    func drumNotationSettingsManagerReset() async throws {
        try await TestSetup.withTestSetup {
            let (userDefaults, _) = TestUserDefaults.makeIsolated()

            let manager = DrumNotationSettingsManager(userDefaults: userDefaults)
            manager.loadSettings()

            for drumType in DrumType.allCases {
                if let firstNonDefault = GameplayLayout.NotePosition.allCases.first(where: { $0 != drumType.notePosition }) {
                    manager.setNotePosition(firstNonDefault, for: drumType)
                }
            }

            manager.resetToDefaults()

            for drumType in DrumType.allCases {
                #expect(
                    manager.getNotePosition(for: drumType) == drumType.notePosition,
                    "Expected default restored for \(drumType)"
                )
            }
        }
    }

    /// Two iPad windows have a manager each, for the same setting.
    @Test("A drum moved through one DrumNotationSettingsManager appears in another, and both moves are kept")
    func drumNotationSettingsManagersShareTheSetting() async throws {
        try await TestSetup.withTestSetup {
            let (userDefaults, _) = TestUserDefaults.makeIsolated()
            let first = DrumNotationSettingsManager(userDefaults: userDefaults)
            let second = DrumNotationSettingsManager(userDefaults: userDefaults)

            first.setNotePosition(.spaceBetween3And4, for: .snare)
            // Straight away, before the second one has heard of the first move.
            second.setNotePosition(.line1, for: .kick)
            #expect(second.getNotePosition(for: .snare) == .spaceBetween3And4)

            for _ in 0..<100 where first.getNotePosition(for: .kick) != .line1 {
                try await Task.sleep(for: .milliseconds(10))
            }
            #expect(first.getNotePosition(for: .kick) == .line1)

            let stored = DrumNotationSettingsManager.loadPositions(from: userDefaults)
            #expect(stored[.snare] == .spaceBetween3And4)
            #expect(stored[.kick] == .line1)
        }
    }

    @Test("UI tests change settings in a store of their own, and the regular one stays as it was")
    func uiTestsHaveTheirOwnSettings() {
        let (regular, suite) = TestUserDefaults.makeIsolated()
        defer { regular.removePersistentDomain(forName: suite) }
        #expect(LaunchArguments.settingsStore(for: ["Virgo"]) === UserDefaults.standard)
        #expect(LaunchArguments.settingsStore(for: ["Virgo", LaunchArguments.resetState], regular: regular) === regular)

        DrumNotationSettingsManager(userDefaults: regular).setNotePosition(.line1, for: .snare)
        let before = regular.data(forKey: DrumNotationSettingsManager.settingsKey)
        let testing = LaunchArguments.settingsStore(for: ["Virgo", LaunchArguments.uiTesting], regular: regular)
        defer { testing.removePersistentDomain(forName: LaunchArguments.uiTestingSuite) }
        let manager = DrumNotationSettingsManager(userDefaults: testing)
        manager.setNotePosition(.line5, for: .kick)
        // The app gets the same store in its next launch.
        let next = LaunchArguments.settingsStore(for: [LaunchArguments.uiTesting], regular: regular)
        #expect(DrumNotationSettingsManager.loadPositions(from: next)[.kick] == .line5)
        manager.resetToDefaults()

        #expect(before != nil && regular.data(forKey: DrumNotationSettingsManager.settingsKey) == before)
    }

    @Test("DrumNotationSettingsManager setNotePosition persists immediately")
    func drumNotationSettingsManagerSetAndGet() async throws {
        try await TestSetup.withTestSetup {
            let (userDefaults, _) = TestUserDefaults.makeIsolated()
            let manager = DrumNotationSettingsManager(userDefaults: userDefaults)
            manager.loadSettings()

            let targetDrum = DrumType.kick
            let original = manager.getNotePosition(for: targetDrum)
            let newPos = try #require(
                GameplayLayout.NotePosition.allCases.first { $0 != original },
                "kick must offer more than one position"
            )
            manager.setNotePosition(newPos, for: targetDrum)

            // Persistence, not just the in-memory mirror: a fresh manager
            // over the same defaults must read the written value back.
            let reloaded = DrumNotationSettingsManager(userDefaults: userDefaults)
            reloaded.loadSettings()
            #expect(reloaded.getNotePosition(for: targetDrum) == newPos)
        }
    }
}
