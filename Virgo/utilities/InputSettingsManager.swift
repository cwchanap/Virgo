//
//  InputSettingsManager.swift
//  Virgo
//
//  Created by Claude Code on 9/8/2025.
//

import Foundation
import Combine

protocol InputSettingsCoding {
    func encode<T: Encodable>(_ value: T) throws -> Data
    func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T
}

struct JSONInputSettingsCoding: InputSettingsCoding {
    func encode<T: Encodable>(_ value: T) throws -> Data {
        try JSONEncoder().encode(value)
    }

    func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        try JSONDecoder().decode(type, from: data)
    }
}

struct SelectedMIDISource: Codable, Equatable {
    let id: String
    let displayName: String
}

class InputSettingsManager: ObservableObject {
    @Published private var keyboardMappings: [String: DrumType] = [:]
    @Published private var midiMappings: [UInt8: DrumType] = [:]
    @Published private var selectedMIDISource: SelectedMIDISource?
    
    private let userDefaults: UserDefaults
    private var changes: AnyCancellable?
    private let coding: InputSettingsCoding
    private let keyboardMappingsKey = "InputSettingsKeyboardMappings"
    private let midiMappingsKey = "InputSettingsMidiMappings"
    private let selectedMIDISourceKey = "InputSettingsSelectedMIDISource"
    
    // Default mappings
    private let defaultKeyboardMappings: [String: DrumType] = [
        "space": .kick,      // Kick drum
        "f": .snare,         // Snare
        "j": .hiHat,         // Hi-hat
        "d": .tom1,          // High tom
        "k": .tom2,          // Mid tom  
        "s": .tom3,          // Low tom
        "l": .crash,         // Crash
        "semicolon": .ride,  // Ride
        "g": .cowbell        // Cowbell
    ]
    
    private let defaultMidiMappings: [UInt8: DrumType] = [
        36: .kick,        // Bass Drum 1
        38: .snare,       // Acoustic Snare
        42: .hiHat,       // Closed Hi-Hat
        44: .hiHatPedal,  // Pedal Hi-Hat
        47: .tom2,        // Low-Mid Tom
        48: .tom1,        // Hi-Mid Tom
        45: .tom3,        // Low Tom
        49: .crash,       // Crash Cymbal 1
        51: .ride,        // Ride Cymbal 1
        56: .cowbell      // Cowbell
    ]
    
    init(userDefaults: UserDefaults = .standard, coding: InputSettingsCoding = JSONInputSettingsCoding()) {
        self.userDefaults = userDefaults
        self.coding = coding
        loadSettings()
        // Another window has its own manager for the same settings.
        changes = NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.loadSettings() }
    }
    
    // MARK: - Public Methods
    
    /// Writes nothing, because each write calls this again.
    func loadSettings() {
        let (keyboard, midi, source) = (storedKeyboardMappings(), storedMidiMappings(), storedMIDISource())
        if keyboardMappings != keyboard { keyboardMappings = keyboard }
        if midiMappings != midi { midiMappings = midi }
        if selectedMIDISource != source { selectedMIDISource = source }
    }
    
    /// The chosen MIDI source stays.
    func resetToDefaults() {
        saveKeyboardMappings(defaultKeyboardMappings)
        saveMidiMappings(defaultMidiMappings)
    }
    
    // MARK: - Keyboard Mapping Methods
    
    func getKeyBinding(for drumType: DrumType) -> String? {
        return keyboardMappings.first { $0.value == drumType }?.key
    }
    
    // Changes go on top of the stored set, so that one made in another window is kept.

    func setKeyBinding(_ key: String, for drumType: DrumType) {
        var mappings = storedKeyboardMappings().filter { $0.value != drumType }
        mappings[key] = drumType
        saveKeyboardMappings(mappings)
    }
    
    func removeKeyBinding(for drumType: DrumType) {
        saveKeyboardMappings(storedKeyboardMappings().filter { $0.value != drumType })
    }
    
    func getKeyboardMappings() -> [String: DrumType] {
        return keyboardMappings
    }
    
    // MARK: - MIDI Mapping Methods
    
    func getMidiMapping(for drumType: DrumType) -> UInt8? {
        return midiMappings.first { $0.value == drumType }?.key
    }
    
    func setMidiMapping(_ note: UInt8, for drumType: DrumType) {
        var mappings = storedMidiMappings().filter { $0.value != drumType }
        mappings[note] = drumType
        saveMidiMappings(mappings)
    }
    
    func removeMidiMapping(for drumType: DrumType) {
        saveMidiMappings(storedMidiMappings().filter { $0.value != drumType })
    }
    
    func getMidiMappings() -> [UInt8: DrumType] {
        return midiMappings
    }
    
    // MARK: - Selected MIDI Source Methods
    
    func getSelectedMIDISource() -> SelectedMIDISource? {
        return selectedMIDISource
    }
    
    func setSelectedMIDISource(id: String, displayName: String) {
        selectedMIDISource = SelectedMIDISource(id: id, displayName: displayName)
        saveSelectedMIDISource()
    }
    
    func clearSelectedMIDISource() {
        selectedMIDISource = nil
        saveSelectedMIDISource()
    }
    
    // MARK: - Private Persistence Methods
    
    private func storedKeyboardMappings() -> [String: DrumType] {
        guard let data = userDefaults.data(forKey: keyboardMappingsKey) else { return defaultKeyboardMappings }

        do {
            let decoded = try coding.decode([String: String].self, from: data)
            return decodeDrumTypeMappings(
                decoded,
                keyDescription: { $0 },
                settingName: "keyboard"
            )
        } catch {
            Logger.error("Failed to decode keyboard input settings for key \(keyboardMappingsKey): \(error.localizedDescription)")
            return defaultKeyboardMappings
        }
    }
    
    private func saveKeyboardMappings(_ mappings: [String: DrumType]) {
        keyboardMappings = mappings
        do {
            let data = try coding.encode(mappings.mapValues { $0.description })
            userDefaults.set(data, forKey: keyboardMappingsKey)
        } catch {
            Logger.error("Failed to encode keyboard input settings for key \(keyboardMappingsKey): \(error.localizedDescription)")
        }
    }
    
    private func storedMidiMappings() -> [UInt8: DrumType] {
        guard let data = userDefaults.data(forKey: midiMappingsKey) else { return defaultMidiMappings }

        do {
            let decoded = try coding.decode([UInt8: String].self, from: data)
            return decodeDrumTypeMappings(
                decoded,
                keyDescription: { String($0) },
                settingName: "MIDI"
            )
        } catch {
            Logger.error("Failed to decode MIDI input settings for key \(midiMappingsKey): \(error.localizedDescription)")
            return defaultMidiMappings
        }
    }
    
    private func saveMidiMappings(_ mappings: [UInt8: DrumType]) {
        midiMappings = mappings
        do {
            let data = try coding.encode(mappings.mapValues { $0.description })
            userDefaults.set(data, forKey: midiMappingsKey)
        } catch {
            Logger.error("Failed to encode MIDI input settings for key \(midiMappingsKey): \(error.localizedDescription)")
        }
    }
    
    private func storedMIDISource() -> SelectedMIDISource? {
        guard let data = userDefaults.data(forKey: selectedMIDISourceKey) else { return nil }

        do {
            return try coding.decode(SelectedMIDISource.self, from: data)
        } catch {
            Logger.error(
                "Failed to decode selected MIDI source for key \(selectedMIDISourceKey): \(error.localizedDescription)"
            )
            return nil
        }
    }
    
    private func saveSelectedMIDISource() {
        guard let selectedMIDISource else {
            userDefaults.removeObject(forKey: selectedMIDISourceKey)
            return
        }

        do {
            let data = try coding.encode(selectedMIDISource)
            userDefaults.set(data, forKey: selectedMIDISourceKey)
        } catch {
            Logger.error(
                "Failed to encode selected MIDI source for key \(selectedMIDISourceKey): \(error.localizedDescription)"
            )
        }
    }

    private func decodeDrumTypeMappings<Key>(
        _ encodedMappings: [Key: String],
        keyDescription: (Key) -> String,
        settingName: String
    ) -> [Key: DrumType] where Key: Hashable {
        var decodedMappings: [Key: DrumType] = [:]
        decodedMappings.reserveCapacity(encodedMappings.count)

        for (key, value) in encodedMappings {
            guard let drumType = DrumType.fromString(value) else {
                Logger.warning(
                    "Ignoring unrecognized \(settingName) drum type '\(value)' for key \(keyDescription(key))"
                )
                continue
            }
            decodedMappings[key] = drumType
        }

        return decodedMappings
    }
}

// MARK: - DrumType String Conversion Extension

extension DrumType {
    // swiftlint:disable:next cyclomatic_complexity
    static func fromString(_ string: String) -> DrumType? {
        switch string {
        case "kick": return .kick
        case "snare": return .snare
        case "hiHat": return .hiHat
        case "hiHatPedal": return .hiHatPedal
        case "crash": return .crash
        case "ride": return .ride
        case "tom1": return .tom1
        case "tom2": return .tom2
        case "tom3": return .tom3
        case "cowbell": return .cowbell
        default: return nil
        }
    }
}
