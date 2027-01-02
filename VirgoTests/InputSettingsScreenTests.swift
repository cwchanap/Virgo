//
//  InputSettingsScreenTests.swift
//  VirgoTests
//
//  Settings > Input in a live offscreen window: what its controls do, and renders for the boards of VIRGO-45.
//  Sizes are the space above the dock.
//

#if os(macOS)
import SwiftUI
import Testing
@testable import Virgo

@Suite("Input settings screen", .serialized)
@MainActor
struct InputSettingsScreenTests {
    private static let wide = CGSize(width: 1280, height: 744)
    private static let macWindow = CGSize(width: 1024, height: 452)
    private static let narrow = CGSize(width: 390, height: 756)

    private enum Source { case missing, connected, notChosen, noDevice }

    /// Stands in for CoreMIDI.
    private final class Devices: MIDISourceProviding {
        var sources: [MIDISourceDescriptor]
        init(_ sources: [MIDISourceDescriptor]) { self.sources = sources }
        func currentSources() -> [MIDISourceDescriptor] { sources }
    }

    /// The Settings screen on Input, over settings and a kit of its own.
    @MainActor
    private final class Screen {
        let settings: InputSettingsManager
        let editor: InputMappingEditor
        let keys = SpyKeyEventMonitor()
        let registry: MIDIDeviceRegistry
        let devices: Devices
        let session: HostedAccessibilitySession
        private let monitor: MIDIPreviewMonitor
        let userDefaults: UserDefaults
        private let suite: String

        init(
            _ size: CGSize, source: Source = .connected, name: String = "USB MIDI drum kit", hasKeys: Bool = true
        ) {
            let (settings, userDefaults, suite) = TestInputSettingsManager.makeIsolated()
            let kit = MIDISourceDescriptor(id: "kit", displayName: name, isConnected: true)
            let devices = Devices(source == .connected || source == .notChosen ? [kit] : [])
            if source == .connected || source == .missing {
                settings.setSelectedMIDISource(id: kit.id, displayName: name)
            }
            let registry = MIDIDeviceRegistry(settingsManager: settings, sourceProvider: devices)
            let diagnostics = MIDIDiagnosticsStore()
            let monitor = MIDIPreviewMonitor(diagnosticsStore: diagnostics, settingsManager: settings)
            let editor = InputMappingEditor(
                settings: settings,
                learnSession: MIDILearnSession(
                    settingsManager: settings, isSelectedSourceAvailable: { registry.isSelectedSourceAvailable }
                ),
                keyEvents: keys,
                announce: { _ in }
            )
            session = HostedAccessibilitySession(
                of: SettingsView(
                    section: .input, showsDetail: true, userDefaults: userDefaults,
                    makeInput: {
                        InputSettingsView(
                            layout: $0, onBack: $1, settingsManager: settings, midiDeviceRegistry: registry,
                            midiDiagnosticsStore: diagnostics, midiPreviewMonitor: monitor, editor: editor,
                            hasKeys: hasKeys, monitorsHardware: false
                        )
                    }
                )
                .defaultAppStorage(userDefaults)
                // An animated scroll stands still while the display is off.
                .environment(\._accessibilityReduceMotion, true)
                .appThemeRoot(),
                viewport: size
            )
            (self.settings, self.userDefaults, self.suite) = (settings, userDefaults, suite)
            (self.devices, self.registry, self.monitor, self.editor) = (devices, registry, monitor, editor)
            _ = session.labels()
        }

        func close() {
            session.close()
            userDefaults.removePersistentDomain(forName: suite)
        }

        func hit(_ note: UInt8, velocity: UInt8 = 96, source: String = "kit") {
            monitor.handle(
                packets: [.init(timestamp: 1, bytes: [0x99, note, velocity])], sourceID: source,
                sourceDisplayName: source
            )
        }

        func element(_ identifier: String) -> HostedAccessibilityElementFrameInfo? {
            session.frames().first { $0.identifier == identifier }
        }

        func chip(_ drum: DrumType, _ kind: InputMappingEditor.Kind) -> HostedAccessibilityElementFrameInfo? {
            element(InputMappingEditor.Chip(drum: drum, kind: kind).identifier)
        }

        func press(_ label: String) {
            #expect(session.press(targetLabel: label).accepted, "cannot press “\(label)”")
            _ = session.labels()
        }

        func shows(_ text: String) -> Bool {
            let labels = session.labels()
            return (labels.labels + labels.values).contains(text)
        }

        /// Suspends, because the main queue does not run inside a synchronous test.
        func waitUntil(_ condition: () -> Bool) async throws -> Bool {
            for _ in 0..<100 where !condition() { try await Task.sleep(for: .milliseconds(20)) }
            return condition()
        }

        /// Lets the list scroll to a conflict.
        func settle() async throws {
            try await Task.sleep(for: .milliseconds(200))
            _ = session.labels()
        }

        func render(_ name: String) throws {
            for (scheme, suffix) in [(ColorScheme.light, "light"), (.dark, "dark")] {
                let file = "input-\(name)-\(suffix).png"
                try session.snapshot(
                    to: SongSheetHostedSupport.artifactDirectory().appendingPathComponent(file), colorScheme: scheme
                )
            }
        }
    }

    private func withScreen(_ screen: Screen, _ body: (Screen) async throws -> Void) async rethrows {
        defer { screen.close() }
        try await body(screen)
    }

    // MARK: - Controls

    @Test("A chip sets, replaces and clears a key through its own controls")
    func chips() async throws {
        try await withScreen(Screen(Self.wide)) { screen in
            screen.press("Hi-Hat Pedal, no key")
            #expect(screen.shows("Hi-Hat Pedal, Press a key…"))
            screen.keys.send("p", keyCode: 35)
            #expect(screen.chip(.hiHatPedal, .key)?.label == "Hi-Hat Pedal, key P")

            screen.press("Hi-Hat, key J")
            screen.keys.send("f", keyCode: 3)
            #expect(screen.shows("F is already used by Snare."))
            screen.press("Replace")
            #expect(screen.chip(.hiHat, .key)?.label == "Hi-Hat, key F")
            #expect(screen.chip(.snare, .key)?.label == "Snare, no key")

            screen.press("Hi-Hat, key F")
            screen.press("Clear key for Hi-Hat")
            #expect(screen.chip(.hiHat, .key)?.label == "Hi-Hat, no key")
            #expect(screen.settings.getKeyBinding(for: .hiHat) == nil)

            screen.press("Snare, pad 38")
            screen.hit(36)
            #expect(screen.shows("Pad 36 is already used by Kick."))
            screen.press("Cancel")
            #expect(screen.settings.getMidiMapping(for: .snare) == 38)
        }
    }

    @Test("Reset ends listening and changes nothing until it is confirmed, and keeps the source")
    func reset() async throws {
        let screen = Screen(Self.wide)
        defer { screen.close() }
        screen.settings.setKeyBinding("x", for: .snare)
        screen.press("Kick, pad 36")
        #expect(screen.editor.state != .idle)
        for (button, key) in [("Cancel", "x"), ("Reset", "f")] {
            screen.press("Reset all…")
            #expect(screen.editor.state == .idle)
            #expect(screen.settings.getKeyBinding(for: .snare) == "x")
            #expect(screen.session.presentedSheetWindow() != nil)
            #expect(screen.session.pressInPresentedSheet(targetLabel: button).accepted)
            #expect(await screen.session.waitUntilSheetsDismissed())
            #expect(screen.settings.getKeyBinding(for: .snare) == key, "\(button)")
        }
        #expect(screen.settings.getSelectedMIDISource()?.id == "kit")
    }

    @Test("The source bar and the pad chips follow the source")
    func source() async throws {
        for (source, title, hint) in [
            (Source.connected, "USB MIDI drum kit", "No MIDI activity yet"),
            (.missing, "USB MIDI drum kit, not connected", "Not connected. Keys still work."),
            (.notChosen, "Choose a source", "Needed to set pads."),
            (.noDevice, "No MIDI device", "Connect one to set pads.")
        ] {
            try await withScreen(Screen(Self.wide, source: source)) { screen in
                let picker = screen.element("inputSource")
                #expect(picker?.label == "MIDI source" && picker?.value == title, "\(String(describing: picker))")
                #expect(screen.shows(hint), "\(source)")
                #expect(screen.chip(.snare, .pad)?.isEnabled == (source == .connected), "\(source)")
                #expect(screen.chip(.snare, .key)?.isEnabled == true, "\(source)")
            }
        }
        try await withScreen(Screen(Self.wide, source: .missing, hasKeys: false)) { screen in
            #expect(screen.shows("Not connected.") && screen.shows("Tap a chip, then hit a pad."))
            #expect(screen.chip(.snare, .key) == nil)
        }
        try await withScreen(Screen(Self.wide)) { screen in
            screen.hit(38)
            screen.hit(50, source: "another")
            #expect(screen.shows("Last hit: pad 38, velocity 96, channel 10"))
            // Losing it ends listening.
            screen.press("Snare, pad 38")
            screen.devices.sources = []
            screen.registry.refreshSources()
            let stopped = try await screen.waitUntil { screen.editor.state == .idle }
            #expect(stopped)
            #expect(screen.shows("Not connected. Keys still work."))
        }
    }

    @Test("A key and a source set in another window appear")
    func otherWindow() async throws {
        try await withScreen(Screen(Self.wide, source: .notChosen)) { screen in
            let other = InputSettingsManager(userDefaults: screen.userDefaults)
            other.setKeyBinding("x", for: .snare)
            other.setSelectedMIDISource(id: "kit", displayName: "USB MIDI drum kit")
            let appeared = try await screen.waitUntil {
                screen.shows("Snare, key X") && screen.shows("No MIDI activity yet")
            }
            #expect(appeared)
            #expect(screen.chip(.snare, .pad)?.isEnabled == true)
        }
    }

    // MARK: - Renders

    private func listen(_ drum: DrumType, _ kind: InputMappingEditor.Kind, in screen: Screen) {
        screen.editor.tap(.init(drum: drum, kind: kind))
    }

    @Test("the boards at every size")
    func boards() async throws {
        try await withScreen(Screen(Self.wide)) { screen in
            screen.hit(38)
            try screen.render("1280-rest")
            let scroll = try #require(screen.session.scrollGeometry())
            #expect(scroll.contentHeight <= scroll.viewportHeight + 0.5, "\(scroll)")
            listen(.snare, .pad, in: screen)
            try screen.render("1280-update-listening-pad")
            listen(.hiHat, .key, in: screen)
            try screen.render("1280-listening-key")
            screen.keys.send("f", keyCode: 3)
            try screen.render("1280-conflict")
        }
        for (name, source) in [("missing", Source.missing), ("not-chosen", .notChosen), ("no-device", .noDevice)] {
            try await withScreen(Screen(Self.wide, source: source)) { try $0.render("1280-\(name)") }
        }
        for (name, size) in [("mac-window", Self.macWindow), ("390", Self.narrow)] {
            try await withScreen(Screen(size)) { screen in
                screen.hit(38)
                try screen.render("\(name)-rest")
                listen(.hiHat, .key, in: screen)
                try screen.render("\(name)-listening")
                screen.keys.send("f", keyCode: 3)
                try await screen.settle()
                try screen.render("\(name)-conflict")
            }
        }
        for (name, size) in [
            ("ipad-landscape", CGSize(width: 1180, height: 732)), ("ipad-portrait", CGSize(width: 834, height: 1106))
        ] {
            try await withScreen(Screen(size, hasKeys: false)) { screen in
                screen.hit(38)
                listen(.snare, .pad, in: screen)
                try screen.render(name)
                let scroll = try #require(screen.session.scrollGeometry())
                #expect(scroll.contentHeight <= scroll.viewportHeight + 0.5, "\(name): \(scroll)")
            }
        }
    }

    private static func textWidth(_ text: String) -> CGFloat {
        NSHostingView(rootView: Text(text).font(ToyboxType.rubik(17, weight: .extraBold))).fittingSize.width
    }

    @Test(
        "Nothing is wider than the window, names are whole, and controls are large enough",
        arguments: [(320, 744), (390, 756), (640, 320), (799, 744), (800, 744), (1024, 300), (1180, 732)]
            .map { CGSize(width: $0.0, height: $0.1) }, [true, false]
    )
    func fits(size: CGSize, hasKeys: Bool) async throws {
        let name = "Roland TD-50X V-Drums Sound Module MIDI In 1"
        try await withScreen(Screen(size, name: name, hasKeys: hasKeys)) { screen in
            screen.hit(127, velocity: 127)
            @MainActor func check(_ state: String) throws {
                try screen.render("fit-\(Int(size.width))\(hasKeys ? "" : "-no-keys")-\(state)")
                let window = screen.session.hostingWindowFrame
                let elements = screen.session.frames()
                for element in elements {
                    #expect(
                        element.frame.minX >= window.minX - 0.5 && element.frame.maxX <= window.maxX + 0.5,
                        "\(state): \(element.label)\(element.value) is \(element.frame) in \(window)"
                    )
                    if element.identifier.hasPrefix("input") && element.identifier != "inputLastHit" {
                        #expect(
                            element.frame.width >= 43.9 && element.frame.height >= 43.9,
                            "\(state): \(element.identifier) is \(element.frame)"
                        )
                    }
                }
                for drum in DrumType.allCases {
                    let text = try #require(
                        elements.first { [$0.label, $0.value].contains(drum.displayName) }, "\(drum)"
                    )
                    // On one line, or on two with each word whole.
                    let widest = drum.displayName.split(separator: " ").map { Self.textWidth(String($0)) }.max() ?? 0
                    #expect(text.frame.width >= widest - 1, "\(state): \(drum.displayName) is \(text.frame.width)")
                }
            }

            try check("rest")
            listen(.hiHatPedal, hasKeys ? .key : .pad, in: screen)
            try check("listening")
            if hasKeys { screen.keys.send("semicolon", keyCode: 41) } else { screen.hit(51) }
            #expect(screen.editor.state != .idle)
            try await screen.settle()
            try check("conflict")

            // The longest message.
            screen.settings.setKeyBinding("space", for: .hiHatPedal)
            screen.settings.setMidiMapping(127, for: .hiHatPedal)
            listen(.kick, hasKeys ? .key : .pad, in: screen)
            if hasKeys { screen.keys.send(" ", keyCode: 49) } else { screen.hit(127) }
            #expect(screen.editor.state != .idle)
            try await screen.settle()
            try check("long-conflict")
        }
    }
}
#endif
