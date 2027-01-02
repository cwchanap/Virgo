//
//  DrumNotationSettingsManager.swift
//  Virgo
//
//  Where each drum sits on the staff, kept in UserDefaults.
//

import Combine
import Foundation

final class DrumNotationSettingsManager: ObservableObject {
    static let settingsKey = "DrumNotationSettings"

    @Published private var notePositions: [DrumType: GameplayLayout.NotePosition]

    private let userDefaults: UserDefaults
    private var changes: AnyCancellable?

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        notePositions = Self.loadPositions(from: userDefaults)
        // Another window has its own manager for the same setting.
        changes = NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.loadSettings() }
    }

    /// Pure loader usable from non-UI contexts (e.g. gameplay view model).
    /// Returns every drum type, falling back to its default note position when no override is persisted.
    static func loadPositions(
        from userDefaults: UserDefaults = .standard
    ) -> [DrumType: GameplayLayout.NotePosition] {
        var positions: [DrumType: GameplayLayout.NotePosition] = [:]

        if let data = userDefaults.data(forKey: settingsKey),
           let decoded = try? JSONDecoder().decode([String: String].self, from: data) {
            for (keyString, positionString) in decoded {
                let drumType = DrumType(storageKey: keyString)
                    ?? DrumType.allCases.first(where: { $0.description == keyString })
                if let drumType,
                   let position = GameplayLayout.NotePosition.allCases.first(where: { $0.rawValue == positionString }) {
                    positions[drumType] = position
                }
            }
        }

        for drumType in DrumType.allCases where positions[drumType] == nil {
            positions[drumType] = drumType.notePosition
        }

        return positions
    }

    func loadSettings() {
        let positions = Self.loadPositions(from: userDefaults)
        if notePositions != positions { notePositions = positions }
    }

    func getNotePosition(for drumType: DrumType) -> GameplayLayout.NotePosition {
        notePositions[drumType] ?? drumType.notePosition
    }

    func setNotePosition(_ position: GameplayLayout.NotePosition, for drumType: DrumType) {
        // From the stored set, so that a move in another window is kept.
        var positions = Self.loadPositions(from: userDefaults)
        positions[drumType] = position
        save(positions)
    }

    func resetToDefaults() {
        save(Dictionary(uniqueKeysWithValues: DrumType.allCases.map { ($0, $0.notePosition) }))
    }

    private func save(_ positions: [DrumType: GameplayLayout.NotePosition]) {
        notePositions = positions
        let encoded = positions.reduce(into: [String: String]()) { result, pair in
            result[pair.key.storageKey] = pair.value.rawValue
        }
        if let data = try? JSONEncoder().encode(encoded) {
            userDefaults.set(data, forKey: Self.settingsKey)
        }
    }
}
