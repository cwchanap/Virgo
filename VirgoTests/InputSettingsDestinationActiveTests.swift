//
//  InputSettingsDestinationActiveTests.swift
//  VirgoTests
//
//  HPA-1014 Task 2: retained Input must be safe while hidden in another
//  shell slot — activation reconciles `appeared && isDestinationActive`
//  exactly once per transition, hardware listeners are gated by the
//  injectable `monitorsHardware`, and listening ends when it goes away.
//

import Testing
import SwiftUI
import Foundation
import CoreMIDI
#if os(macOS)
import AppKit
#endif
@testable import Virgo

private final class CountingSourceChangeListener: MIDISourceChangeListening {
    private(set) var startCount = 0
    private(set) var stopCount = 0

    func start(_ onChange: @escaping () -> Void) -> Bool {
        startCount += 1
        return true
    }

    func stop() {
        stopCount += 1
    }
}

private final class CountingPacketListener: MIDIPreviewPacketListening {
    private(set) var startCount = 0
    private(set) var stopCount = 0
    private var onPackets: ((UnsafePointer<MIDIPacketList>, Int32, String) -> Void)?

    var isListening: Bool { onPackets != nil }

    func start(_ onPackets: @escaping (UnsafePointer<MIDIPacketList>, Int32, String) -> Void) -> Bool {
        startCount += 1
        self.onPackets = onPackets
        return true
    }

    func stop() {
        stopCount += 1
        onPackets = nil
    }
}

private struct StubSourceProvider: MIDISourceProviding {
    let stubSources: [MIDISourceDescriptor]

    func currentSources() -> [MIDISourceDescriptor] {
        stubSources
    }
}

#if os(macOS)
/// Stand-in shell slot: buttons flip the destination-active value and
/// pop the detail, exactly the inputs `ToyboxAppShell` will drive.
private struct LifecycleHarness: View {
    @State private var isActiveDestination = true
    @State private var isPushed = true
    let inputView: InputSettingsView

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 16) {
                Button("Deactivate input") { isActiveDestination = false }
                Button("Activate input") { isActiveDestination = true }
                Button("Pop input") { isPushed = false }
            }
            if isPushed {
                inputView
                    .environment(\.isDestinationActive, isActiveDestination)
            } else {
                Text("Input popped")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Input popped")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
#endif

@Suite("InputSettings destination-active lifecycle", .serialized)
@MainActor
struct InputSettingsDestinationActiveTests {
    @Test("isDestinationActive defaults to true and monitorsHardware defaults off in tests")
    func envAndHardwareDefaults() {
        #expect(InputSettingsView(layout: .test, onBack: {}).monitorsHardware == false)
    }

    #if os(macOS)
    // MARK: - Hosted lifecycle

    @Test("isDestinationActive defaults true: Input without env override starts monitoring")
    func destinationActiveDefaultsTrueOutsideShell() {
        let fixture = makeFixture(monitorsHardware: true)
        defer { fixture.userDefaults.removePersistentDomain(forName: fixture.suiteName) }

        // No .environment(\.isDestinationActive, …) anywhere: only the
        // default-true key lets appeared && isDestinationActive activate.
        let session = HostedAccessibilitySession(
            of: fixture.inputView,
            viewport: CGSize(width: 1440, height: 1200)
        )
        defer { session.close() }

        #expect(waitUntil(on: session) {
            fixture.sourceListener.startCount == 1 && fixture.packetListener.startCount == 1
        })
        #expect(fixture.sourceListener.stopCount == 0 && fixture.packetListener.stopCount == 0)
    }

    @MainActor
    private struct InputFixture {
        let settings: InputSettingsManager
        let userDefaults: UserDefaults
        let suiteName: String
        let sourceListener: CountingSourceChangeListener
        let packetListener: CountingPacketListener
        let learnSession: MIDILearnSession
        let editor: InputMappingEditor
        let keyEventMonitor: SpyKeyEventMonitor
        let makeInput: SettingsView.MakeInput

        var inputView: InputSettingsView { makeInput(.test) {} }
    }

    /// Builds the fake-backed Input fixture. Monitoring is opted in ONLY
    /// here, with counting fakes — never real CoreMIDI listeners.
    private func makeFixture(monitorsHardware: Bool) -> InputFixture {
        let (settings, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "InputSettingsDestinationActiveTests.\(UUID().uuidString)"
        )
        settings.setSelectedMIDISource(id: "source-1", displayName: "Fake TD-17")
        settings.setMidiMapping(38, for: .snare)

        let sourceListener = CountingSourceChangeListener()
        let packetListener = CountingPacketListener()
        let registry = MIDIDeviceRegistry(
            settingsManager: settings,
            sourceProvider: StubSourceProvider(stubSources: [
                .init(id: "source-1", displayName: "Fake TD-17", isConnected: true)
            ]),
            sourceChangeListener: sourceListener
        )
        let preview = MIDIPreviewMonitor(
            diagnosticsStore: MIDIDiagnosticsStore(),
            settingsManager: settings,
            packetListener: packetListener
        )
        let learnSession = MIDILearnSession(
            settingsManager: settings,
            isSelectedSourceAvailable: { registry.isSelectedSourceAvailable }
        )
        let keyEventMonitor = SpyKeyEventMonitor()
        let editor = InputMappingEditor(
            settings: settings, learnSession: learnSession, keyEvents: keyEventMonitor, announce: { _ in }
        )
        let makeInput: SettingsView.MakeInput = { layout, onBack in
            InputSettingsView(
                layout: layout,
                onBack: onBack,
                settingsManager: settings,
                midiDeviceRegistry: registry,
                midiPreviewMonitor: preview,
                editor: editor,
                monitorsHardware: monitorsHardware
            )
        }
        return InputFixture(
            settings: settings,
            userDefaults: userDefaults,
            suiteName: suiteName,
            sourceListener: sourceListener,
            packetListener: packetListener,
            learnSession: learnSession,
            editor: editor,
            keyEventMonitor: keyEventMonitor,
            makeInput: makeInput
        )
    }

    private func waitUntil(
        on session: HostedAccessibilitySession,
        _ condition: () -> Bool
    ) -> Bool {
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            if condition() { return true }
            _ = session.labels()
        }
        return condition()
    }

    private func press(_ session: HostedAccessibilitySession, _ label: String) {
        let outcome = session.press(targetLabel: label)
        #expect(outcome.found && outcome.accepted, "press on “\(label)” failed")
    }

    /// Deactivate mid-learn: one stop each, listening ends, mappings preserved, nothing captures hidden.
    private func deactivateDuringLearn(_ fixture: InputFixture, on session: HostedAccessibilitySession) {
        fixture.editor.tap(.init(drum: .kick, kind: .pad))
        #expect(fixture.learnSession.isCapturing, "learn setup failed: source must be available")
        // For Escape.
        #expect(fixture.keyEventMonitor.activeCount == 1)

        press(session, "Deactivate input")
        #expect(waitUntil(on: session) {
            fixture.sourceListener.stopCount == 1 && fixture.packetListener.stopCount == 1
        })
        #expect(fixture.editor.state == .idle, "deactivation must end listening")
        #expect(fixture.keyEventMonitor.activeCount == 0)
        #expect(!fixture.learnSession.isCapturing, "deactivation during learn must cancel learn")

        #expect(fixture.settings.getMidiMappings()[38] == .snare)
        #expect(fixture.settings.getKeyBinding(for: .snare) == "f")

        #expect(!fixture.packetListener.isListening)
        let hiddenEvent = MIDINoteEvent(
            sourceID: "source-1", channel: 9, note: 60, velocity: 120, hostTime: 10
        )
        #expect(fixture.learnSession.consume(hiddenEvent, selectedSourceID: "source-1") == nil)
        #expect(fixture.settings.getMidiMappings()[60] != .kick)
    }

    @Test("hosted Input: one start, learn-cancel stop, hidden no-capture, restart, pop stop")
    func hostedLifecycleStartsStopsAndCancels() {
        let fixture = makeFixture(monitorsHardware: true)
        defer { fixture.userDefaults.removePersistentDomain(forName: fixture.suiteName) }

        let session = HostedAccessibilitySession(
            of: LifecycleHarness(inputView: fixture.inputView),
            viewport: CGSize(width: 1440, height: 1200)
        )
        defer { session.close() }

        // Initial activation: exactly one start each.
        #expect(waitUntil(on: session) {
            fixture.sourceListener.startCount == 1 && fixture.packetListener.startCount == 1
        })
        #expect(fixture.sourceListener.stopCount == 0 && fixture.packetListener.stopCount == 0)

        // Repeated notifications while already active must not restart.
        press(session, "Activate input")
        press(session, "Activate input")
        _ = session.labels()
        #expect(fixture.sourceListener.startCount == 1 && fixture.packetListener.startCount == 1)

        deactivateDuringLearn(fixture, on: session)

        // Repeated deactivation must not stop a second time.
        press(session, "Deactivate input")
        _ = session.labels()
        #expect(fixture.sourceListener.stopCount == 1 && fixture.packetListener.stopCount == 1)

        // Return: exactly one restart; repeating activation is a no-op.
        press(session, "Activate input")
        #expect(waitUntil(on: session) {
            fixture.sourceListener.startCount == 2 && fixture.packetListener.startCount == 2
        })
        press(session, "Activate input")
        _ = session.labels()
        #expect(fixture.sourceListener.startCount == 2 && fixture.packetListener.startCount == 2)
        #expect(fixture.sourceListener.stopCount == 1 && fixture.packetListener.stopCount == 1)

        // Pop while active: final stop.
        press(session, "Pop input")
        #expect(waitUntil(on: session) {
            fixture.sourceListener.stopCount == 2 && fixture.packetListener.stopCount == 2
        })
        #expect(session.labels().labels.contains("Input popped"))
        // No further key-capture cycle ran: monitor totals stay one-and-one.
        #expect(fixture.keyEventMonitor.installCount == 1 && fixture.keyEventMonitor.activeCount == 0)
    }

    @Test("hosted Input: pop while already inactive does not stop twice")
    func hostedPopWhileInactiveStopsOnce() {
        let fixture = makeFixture(monitorsHardware: true)
        defer { fixture.userDefaults.removePersistentDomain(forName: fixture.suiteName) }

        let session = HostedAccessibilitySession(
            of: LifecycleHarness(inputView: fixture.inputView),
            viewport: CGSize(width: 1440, height: 1200)
        )
        defer { session.close() }

        #expect(waitUntil(on: session) {
            fixture.sourceListener.startCount == 1 && fixture.packetListener.startCount == 1
        })

        press(session, "Deactivate input")
        #expect(waitUntil(on: session) {
            fixture.sourceListener.stopCount == 1 && fixture.packetListener.stopCount == 1
        })

        // Pop while inactive: disappearance must not double-stop.
        press(session, "Pop input")
        #expect(waitUntil(on: session) { session.labels().labels.contains("Input popped") })
        #expect(fixture.sourceListener.startCount == 1 && fixture.packetListener.startCount == 1)
        #expect(fixture.sourceListener.stopCount == 1 && fixture.packetListener.stopCount == 1)
    }

    @Test("hosted Input with default test guards installs no listeners")
    func hostedDefaultGuardsInstallNoListeners() {
        // Explicit false == the test-env default proven by envAndHardwareDefaults.
        let fixture = makeFixture(monitorsHardware: false)
        defer { fixture.userDefaults.removePersistentDomain(forName: fixture.suiteName) }
        #expect(fixture.inputView.monitorsHardware == false)

        let session = HostedAccessibilitySession(
            of: LifecycleHarness(inputView: fixture.inputView),
            viewport: CGSize(width: 1440, height: 1200)
        )
        defer { session.close() }

        #expect(waitUntil(on: session) {
            session.labels().labels.contains("Snare, key F")
        })
        press(session, "Deactivate input")
        press(session, "Activate input")
        press(session, "Pop input")
        #expect(waitUntil(on: session) { session.labels().labels.contains("Input popped") })
        #expect(fixture.sourceListener.startCount == 0 && fixture.packetListener.startCount == 0)
        #expect(fixture.sourceListener.stopCount == 0 && fixture.packetListener.stopCount == 0)
    }
    #endif
}

#if os(macOS)
// MARK: - In the Settings screen

extension InputSettingsDestinationActiveTests {
    private final class Shown: ObservableObject {
        @Published var isActive = true
    }

    private struct SettingsHost: View {
        @ObservedObject var shown: Shown
        let makeInput: SettingsView.MakeInput

        var body: some View {
            SettingsView(makeInput: makeInput).environment(\.isDestinationActive, shown.isActive)
        }
    }

    private func expectListening(
        _ fixture: InputFixture, on session: HostedAccessibilitySession, starts: Int, stops: Int, _ what: Comment
    ) {
        #expect(waitUntil(on: session) {
            fixture.packetListener.startCount == starts && fixture.packetListener.stopCount == stops
        }, what)
        #expect(fixture.packetListener.startCount == starts && fixture.packetListener.stopCount == stops, what)
        #expect(fixture.sourceListener.startCount == starts && fixture.sourceListener.stopCount == stops, what)
    }

    @Test("In Settings, Input listens once while shown and stops once each way it goes away, with the key capture")
    func settingsScreenLifecycle() {
        let fixture = makeFixture(monitorsHardware: true)
        defer { fixture.userDefaults.removePersistentDomain(forName: fixture.suiteName) }
        let wide = CGSize(width: 1280, height: 744)
        let narrow = CGSize(width: 390, height: 756)
        let shown = Shown()
        let session = HostedAccessibilitySession(
            of: SettingsHost(shown: shown, makeInput: fixture.makeInput), viewport: wide
        )
        defer { session.close() }

        var visits = 1
        func leave(_ how: Comment, _ action: () -> Void) {
            expectListening(fixture, on: session, starts: visits, stops: visits - 1, "before \(how)")
            fixture.editor.tap(.init(drum: .tom1, kind: .key))
            #expect(fixture.keyEventMonitor.activeCount == 1, how)
            action()
            expectListening(fixture, on: session, starts: visits, stops: visits, how)
            #expect(waitUntil(on: session) { fixture.keyEventMonitor.activeCount == 0 }, how)
            #expect(fixture.editor.state == .idle, how)
            visits += 1
        }

        leave("another section") { press(session, "Appearance") }
        press(session, "Input")
        leave("another destination") { shown.isActive = false }
        // Hidden, nothing wakes it: not a resize either.
        session.resize(to: narrow)
        session.resize(to: wide)
        expectListening(fixture, on: session, starts: visits - 1, stops: visits - 1, "hidden")
        shown.isActive = true
        leave("narrowing to the list") {
            // The section was tapped, so the detail stays open at narrow width; its Back shows the list.
            session.resize(to: narrow)
            expectListening(fixture, on: session, starts: visits, stops: visits - 1, "the detail survives a resize")
            press(session, "Back to Settings")
        }
        session.resize(to: wide)
        expectListening(fixture, on: session, starts: visits, stops: visits - 1, "widening from the list")
        leave("a resize to the list") { session.resize(to: narrow) }
        press(session, "Input")
        leave("Back") { press(session, "Back to Settings") }
    }
}
#endif
