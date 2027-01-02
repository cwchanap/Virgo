//
//  SettingsScreenTests.swift
//  VirgoTests
//
//  The Settings screen in a live offscreen window, over its own settings.
//

#if os(macOS)
import SwiftUI
import Testing
@testable import Virgo

@Suite("Settings screen", .serialized)
@MainActor
struct SettingsScreenTests {
    @Test("Each Appearance card sets its mode under the same stored value, and only that card is selected")
    func appearance() throws {
        let (userDefaults, suite) = TestUserDefaults.makeIsolated()
        defer { userDefaults.removePersistentDomain(forName: suite) }
        let session = HostedAccessibilitySession(
            of: GeometryReader { AppearanceSettingsView(layout: SettingsLayout(size: $0.size)) {} }
                .defaultAppStorage(userDefaults),
            viewport: CGSize(width: 1280, height: 744)
        )
        defer { session.close() }

        func selected() -> [String] {
            ["Light", "Dark", "System"].filter { session.node(labeled: $0)?.isSelected == true }
        }
        #expect(selected() == ["System"])
        for (label, stored) in [("Dark", "dark"), ("Light", "light"), ("System", "system")] {
            #expect(session.press(targetLabel: label).accepted)
            _ = session.labels()
            #expect(selected() == [label])
            #expect(userDefaults.string(forKey: "appearanceMode") == stored)
        }
    }
}
#endif
