//
//  PracticeSettingsService.swift
//  Virgo
//
//  Service for managing practice-related settings including speed control.
//  Designed for extensibility to support future practice features like
//  loop points, count-in, A-B repeat, etc.
//

import Foundation
import SwiftData

/// Service that manages practice settings for gameplay sessions.
/// Handles speed control state, validation, and per-chart persistence.
@MainActor
final class PracticeSettingsService: ObservableObject {
    // MARK: - Constants

    /// Minimum allowed speed multiplier (25%)
    static let minSpeed: Double = 0.25

    /// Maximum allowed speed multiplier (150%)
    static let maxSpeed: Double = 1.5

    /// Speed adjustment increment for slider (5%)
    static let speedIncrement: Double = 0.05

    /// Threshold below which speed changes are considered redundant
    private static let speedChangeThreshold: Double = 0.001

    /// Tick mark speeds on the speed slider
    static let speedTickMarks: [Double] = [0.50, 0.75, 1.00, 1.25]

    // MARK: - Published State

    /// Current speed multiplier (0.25 to 1.5, where 1.0 = 100%)
    @Published private(set) var speedMultiplier: Double = 1.0

    // MARK: - Dependencies

    private let userDefaults: UserDefaults
    private let settingsKey = "PracticeSettingsSpeedMultipliers"
    private var sessionSpeedCache: [PersistentIdentifier: Double] = [:]

    /// Reads persisted speed map with tolerant numeric decoding.
    /// UserDefaults may bridge numeric values as NSNumber on some OS/runtime combinations.
    private func readPersistedSpeeds() -> [String: Double] {
        guard let raw = userDefaults.dictionary(forKey: settingsKey) else {
            return [:]
        }

        var speeds: [String: Double] = [:]
        speeds.reserveCapacity(raw.count)

        for (key, value) in raw {
            if let doubleValue = value as? Double {
                speeds[key] = doubleValue
            } else if let numberValue = value as? NSNumber {
                speeds[key] = numberValue.doubleValue
            }
        }

        return speeds
    }

    // MARK: - Initialization

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    // MARK: - Speed Control API

    /// Sets the speed multiplier with validation and clamping.
    /// - Parameter speed: The desired speed multiplier (will be clamped to valid range)
    func setSpeed(_ speed: Double) {
        guard speed.isFinite else {
            Logger.error("PracticeSettingsService.setSpeed() received non-finite value (\(speed)) - indicates caller arithmetic bug")
            return
        }

        let clampedSpeed = max(Self.minSpeed, min(Self.maxSpeed, speed))

        // Skip redundant updates to prevent unnecessary @Published notifications
        // (e.g., when the slider view calls setSpeed immediately before the debounced ViewModel applies the same value)
        guard abs(clampedSpeed - speedMultiplier) > Self.speedChangeThreshold else { return }

        speedMultiplier = clampedSpeed

        Logger.userAction("Speed set to \(Int(clampedSpeed * 100))%")
    }

    /// Resets speed to 100% (1.0x multiplier)
    func resetSpeed() {
        setSpeed(1.0)
    }

    /// Calculates effective BPM based on base BPM and current speed multiplier.
    /// - Parameter baseBPM: The original BPM from the chart/song
    /// - Returns: The effective BPM after applying speed multiplier
    func effectiveBPM(baseBPM: Double) -> Double {
        return baseBPM * speedMultiplier
    }

    // MARK: - Speed Formatting

    /// True when a speed multiplier is effectively 1.0x.
    nonisolated static func isFullSpeed(_ multiplier: Double) -> Bool {
        abs(multiplier - 1.0) < 0.0001
    }

    /// Rounded display integer that never traps for non-finite or out-of-Int-range values.
    nonisolated static func roundedBPMText(_ value: Double) -> String {
        let rounded = value.rounded()
        if let integer = Int(exactly: rounded) {
            return String(integer)
        }
        return String(format: "%.3g", locale: Locale(identifier: "en_US_POSIX"), rounded)
    }

    /// Percent shared by the slider's readout and the results' speed chip. Reads `"100%"`
    /// at full speed only: a nearby speed keeps its decimals (`"99.6%"`).
    nonisolated static func speedPercentText(_ speed: Double) -> String {
        if isFullSpeed(speed) {
            return "100%"
        }
        var percent = roundedBPMText(speed * 100)
        if percent == "100" {
            var decimal = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), speed * 100)
            while decimal.hasSuffix("0") {
                decimal.removeLast()
            }
            if decimal.hasSuffix(".") {
                decimal.removeLast()
            }
            percent = decimal
        }
        return "\(percent)%"
    }

    /// Speed readout: `"100%"` at full speed, `"75% · 105 BPM"` otherwise.
    nonisolated static func speedReadout(speed: Double, baseBPM: Double) -> String {
        let percent = speedPercentText(speed)
        return isFullSpeed(speed) ? percent : "\(percent) · \(roundedBPMText(baseBPM * speed)) BPM"
    }

    // MARK: - Persistence (SC-06: Remember last-used speed per chart)

    /// Creates a stable persistence key from a PersistentIdentifier.
    /// Uses JSON encoding for a stable, deterministic representation across app launches.
    /// - Parameter chartID: The persistent identifier of the chart
    /// - Returns: A stable string key for UserDefaults storage
    private func persistenceKey(for chartID: PersistentIdentifier) -> String {
        PersistentIdentifierPersistenceKey.canonicalKey(
            for: chartID,
            logPrefix: "PracticeSettingsService"
        )
    }

    /// Loads the saved speed for a specific chart.
    /// - Parameter chartID: The persistent identifier of the chart
    /// - Returns: The saved speed multiplier, or 1.0 if none saved
    func loadSpeed(for chartID: PersistentIdentifier) -> Double {
        if let cachedSpeed = sessionSpeedCache[chartID] {
            return cachedSpeed
        }

        let key = persistenceKey(for: chartID)
        guard let savedSpeed = readPersistedSpeeds()[key] else {
            return 1.0
        }

        // Validate loaded value is within bounds and finite
        guard savedSpeed.isFinite else {
            Logger.warning("Loaded non-finite speed value for chart \(key), using default 1.0")
            return 1.0
        }

        let clampedSpeed = max(Self.minSpeed, min(Self.maxSpeed, savedSpeed))
        if clampedSpeed != savedSpeed {
            Logger.warning("Loaded out-of-range speed \(savedSpeed) for chart, clamped to \(clampedSpeed)")
        }

        sessionSpeedCache[chartID] = clampedSpeed
        return clampedSpeed
    }

    /// Saves the current speed for a specific chart.
    /// - Parameters:
    ///   - speed: The speed multiplier to save
    ///   - chartID: The persistent identifier of the chart
    func saveSpeed(_ speed: Double, for chartID: PersistentIdentifier) {
        // Validate speed value is finite
        guard speed.isFinite else {
            Logger.warning("Attempted to save non-finite speed value, ignoring")
            return
        }

        // Clamp speed to valid range
        let clampedSpeed = max(Self.minSpeed, min(Self.maxSpeed, speed))
        if clampedSpeed != speed {
            Logger.warning(
                "Speed \(speed) out of valid range [\(Self.minSpeed), \(Self.maxSpeed)], " +
                    "clamping to \(clampedSpeed)"
            )
        }

        let key = persistenceKey(for: chartID)
        var speeds = readPersistedSpeeds()
        speeds[key] = clampedSpeed
        sessionSpeedCache[chartID] = clampedSpeed
        userDefaults.set(speeds, forKey: settingsKey)

        // Verify persistence succeeded
        let verified = readPersistedSpeeds()
        if verified[key] == clampedSpeed {
            Logger.debug("Saved speed \(Int(clampedSpeed * 100))% for chart")
        } else {
            Logger.error("Failed to persist speed setting - value may not be saved")
        }
    }

    /// Loads saved speed for a chart and applies it to current state.
    /// - Parameter chartID: The persistent identifier of the chart
    func loadAndApplySpeed(for chartID: PersistentIdentifier) {
        let savedSpeed = loadSpeed(for: chartID)
        setSpeed(savedSpeed)
    }

    /// Clears all saved speed settings.
    func clearAllSavedSpeeds() {
        sessionSpeedCache.removeAll()
        userDefaults.removeObject(forKey: settingsKey)
        Logger.debug("Cleared all saved speed settings")
    }
}
