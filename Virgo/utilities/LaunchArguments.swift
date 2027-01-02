//
//  LaunchArguments.swift
//  Virgo
//
//  Shared launch arguments used by the app and tests.
//

import Foundation

enum LaunchArguments {
    static let uiTesting = "-UITesting"
    static let resetState = "-ResetState"
    /// Skip seeding sample data after reset - used for tests that assert empty state
    static let skipSeed = "-SkipSeed"
    static let uiTestingBGMFailure = "-UITestingBGMFailure"
    static let uiTestingSuite = "cwchanap.Virgo.UITesting"

    /// Where the Settings screen keeps the drum positions, keys and pads. UI tests change and reset them, so
    /// they get a store of their own. Gameplay always reads the regular one.
    static func settingsStore(for arguments: [String], regular: UserDefaults = .standard) -> UserDefaults {
        guard arguments.contains(uiTesting) else { return regular }
        return UserDefaults(suiteName: uiTestingSuite) ?? regular
    }
}
