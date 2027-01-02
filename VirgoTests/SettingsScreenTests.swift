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
    private final class Shown: ObservableObject {
        @Published var destination = AppDestination.settings
    }

    private struct Shell: View {
        @ObservedObject var shown: Shown
        var section = SettingsSection.input
        var showsDetail = false
        let input: InputSettingsManager
        var editor: InputMappingEditor?
        let userDefaults: UserDefaults

        var body: some View {
            ToyboxAppShell(selection: $shown.destination) { destination in
                if destination == .settings {
                    SettingsView(
                        section: section, showsDetail: showsDetail, userDefaults: userDefaults,
                        makeInput: {
                            InputSettingsView(
                                layout: $0, onBack: $1, settingsManager: input, editor: editor, monitorsHardware: false
                            )
                        }
                    )
                } else {
                    Text("Another screen")
                }
            }
        }
    }

    private static func dockTop(_ elements: [HostedAccessibilityElementFrameInfo]) throws -> CGFloat {
        let buttons = elements.filter { $0.identifier.hasPrefix("dock.") }
        return try #require(buttons.map(\.frame.maxY).max()) + ToyboxMetrics.dockPadding
    }

    @Test("Settings opens on Input when wide and on the list when narrow, and keeps its section")
    func sections() {
        let wide = CGSize(width: 1280, height: 832)
        let narrow = CGSize(width: 390, height: 844)
        let shown = Shown()
        let (manager, userDefaults, suite) = TestInputSettingsManager.makeIsolated(
            suiteName: "SettingsScreenTests.\(UUID().uuidString)"
        )
        defer { userDefaults.removePersistentDomain(forName: suite) }
        let session = HostedAccessibilitySession(
            of: Shell(shown: shown, input: manager, userDefaults: userDefaults).defaultAppStorage(userDefaults),
            viewport: narrow
        )
        defer { session.close() }

        let back = "Back to Settings"
        func shows(_ present: [String], without absent: [String], _ when: Comment) {
            let labels = session.labels()
            let all = labels.labels + labels.values
            #expect(present.allSatisfy(all.contains) && !absent.contains(where: all.contains), "\(when): \(all)")
        }
        func press(_ label: String) {
            #expect(session.press(targetLabel: label).accepted, "cannot press “\(label)”")
        }
        // The open section's title has the same label as its row.
        func selected() -> [SettingsSection] {
            let rows = session.frames().filter { $0.isSelected == true }.map(\.identifier)
            return SettingsSection.allCases.filter { rows.contains($0.accessibilityIdentifier) }
        }
        let list = SettingsSection.allCases.map(\.title)
        let input = "Snare, key F"

        shows(list, without: [input, back], "narrow opens on the list")
        #expect(selected().isEmpty, "a narrow list selects nothing")
        session.resize(to: wide)
        shows(list + [input], without: [back], "wide opens on Input")
        #expect(selected() == [.input])

        session.resize(to: narrow)
        press("Appearance")
        shows(["Light", "Dark", "System", back], without: ["Input", "Drum notation", input], "the detail is open")
        press(back)
        shows(list, without: ["System", back], "Back shows the list")

        press("Appearance")
        session.resize(to: wide)
        shows(list + ["System"], without: [back, input], "the section survives widening")
        #expect(selected() == [.appearance])
        shown.destination = .metronome
        shows([], without: list, "another destination")
        shown.destination = .settings
        shows(list + ["System"], without: [input], "the section survives a visit elsewhere")
        session.resize(to: narrow)
        shows(["System", back], without: [input, "Input"], "the section survives narrowing")
    }

    @Test(
        "A conflict scrolls into view above the dock, also in a low window, and Cancel keeps the mappings",
        arguments: [(1280, 832), (1024, 300), (800, 400), (640, 320), (320, 744)]
            .map { CGSize(width: $0.0, height: $0.1) }
    )
    func conflictIsInSight(size: CGSize) async throws {
        let (manager, userDefaults, suite) = TestInputSettingsManager.makeIsolated(
            suiteName: "SettingsScreenTests.\(UUID().uuidString)"
        )
        defer { userDefaults.removePersistentDomain(forName: suite) }
        let mappings = manager.getKeyboardMappings()
        let keys = SpyKeyEventMonitor()
        let editor = InputMappingEditor(
            settings: manager, learnSession: MIDILearnSession(settingsManager: manager), keyEvents: keys,
            announce: { _ in }
        )
        let session = HostedAccessibilitySession(
            of: Shell(shown: Shown(), showsDetail: true, input: manager, editor: editor, userDefaults: userDefaults)
                // An animated scroll stands still while the display is off.
                .environment(\._accessibilityReduceMotion, true),
            viewport: size
        )
        defer { session.close() }
        // The last row, which is furthest from sight.
        editor.tap(.init(drum: .cowbell, kind: .key))
        #expect(keys.send("f", keyCode: 3))

        func frame(_ identifier: String) throws -> CGRect {
            try #require(session.frames().first { $0.identifier == identifier }, "\(identifier)").frame
        }
        // The list scrolls there on the main queue, which does not run inside a synchronous test.
        try await Task.sleep(for: .milliseconds(200))
        try session.snapshot(
            to: SongSheetHostedSupport.artifactDirectory()
                .appendingPathComponent("input-conflict-dock-\(Int(size.width)).png"),
            colorScheme: .light
        )
        for identifier in ["inputReplace", "inputConflictCancel"] {
            let button = try frame(identifier)
            #expect(button.width >= 43.9 && button.height >= 43.9, "\(identifier): \(button)")
            #expect(try button.minY >= Self.dockTop(session.frames()), "\(identifier): \(button)")
            #expect(try button.maxY <= frame("inputReset").minY, "\(identifier): \(button)")
        }
        #expect(session.click(targetLabel: "Cancel"))
        _ = session.labels()
        #expect(editor.state == .idle)
        #expect(manager.getKeyboardMappings() == mappings)
    }

    @Test(
        "In a low window the sections scroll: they leave the heading free, and the last one can go above the dock",
        arguments: [(1024, 300), (800, 300), (640, 320)].map { CGSize(width: $0.0, height: $0.1) }
    )
    func listScrolls(size: CGSize) throws {
        let (manager, userDefaults, suite) = TestInputSettingsManager.makeIsolated(
            suiteName: "SettingsScreenTests.\(UUID().uuidString)"
        )
        defer { userDefaults.removePersistentDomain(forName: suite) }
        let session = HostedAccessibilitySession(
            of: Shell(shown: Shown(), input: manager, userDefaults: userDefaults), viewport: size
        )
        defer { session.close() }
        func snapshot(_ name: String) throws {
            try session.snapshot(
                to: SongSheetHostedSupport.artifactDirectory()
                    .appendingPathComponent("settings-list-\(Int(size.width))-\(name).png"),
                colorScheme: .light
            )
        }
        func frame(_ section: SettingsSection) throws -> CGRect {
            try #require(session.frames().first { $0.identifier == section.accessibilityIdentifier }).frame
        }

        let elements = session.frames()
        let heading = try #require(elements.first { $0.label == "Settings" && !$0.identifier.hasPrefix("dock.") })
        #expect(try frame(.input).maxY <= heading.frame.minY)
        try snapshot("top")

        let list = try #require(session.scrollGeometry())
        session.scrollTo(y: list.contentHeight - list.viewportHeight)
        // With the shadow of a selected row.
        #expect(try frame(.appearance).minY - ToyboxMetrics.smallShadow >= Self.dockTop(elements))
        #expect(try frame(.appearance).maxY <= heading.frame.minY)
        try snapshot("end")
    }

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
