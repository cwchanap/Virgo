//
//  InputSettingsDestinationActiveTests.swift
//  VirgoTests
//
//  HPA-1014 Task 2: retained Input must be safe while hidden in another
//  shell slot — activation reconciles `appeared && isDestinationActive`
//  exactly once per transition, hardware listeners are gated by the
//  injectable `monitorsHardware`, and key capture never swallows
//  Command-modified events on macOS.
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
        #expect(InputSettingsView().monitorsHardware == false)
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

    private struct InputFixture {
        let settings: InputSettingsManager
        let userDefaults: UserDefaults
        let suiteName: String
        let sourceListener: CountingSourceChangeListener
        let packetListener: CountingPacketListener
        let learnSession: MIDILearnSession
        let keyCaptureState: InputKeyCaptureState
        let inputView: InputSettingsView
    }

    /// Builds the fake-backed Input fixture. Monitoring is opted in ONLY
    /// here, with counting fakes — never real CoreMIDI listeners.
    private func makeFixture(monitorsHardware: Bool?) -> InputFixture {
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
        let keyCaptureState = InputKeyCaptureState()
        let inputView = makeInputView(
            settings: settings,
            keyCaptureState: keyCaptureState,
            registry: registry,
            learnSession: learnSession,
            preview: preview,
            monitorsHardware: monitorsHardware
        )
        return InputFixture(
            settings: settings,
            userDefaults: userDefaults,
            suiteName: suiteName,
            sourceListener: sourceListener,
            packetListener: packetListener,
            learnSession: learnSession,
            keyCaptureState: keyCaptureState,
            inputView: inputView
        )
    }

    private func makeInputView(
        settings: InputSettingsManager,
        keyCaptureState: InputKeyCaptureState,
        registry: MIDIDeviceRegistry,
        learnSession: MIDILearnSession,
        preview: MIDIPreviewMonitor,
        monitorsHardware: Bool?
    ) -> InputSettingsView {
        if let monitorsHardware {
            return InputSettingsView(
                settingsManager: settings,
                keyCaptureState: keyCaptureState,
                midiDeviceRegistry: registry,
                midiLearnSession: learnSession,
                midiPreviewMonitor: preview,
                monitorsHardware: monitorsHardware
            )
        }
        return InputSettingsView(
            settingsManager: settings,
            keyCaptureState: keyCaptureState,
            midiDeviceRegistry: registry,
            midiLearnSession: learnSession,
            midiPreviewMonitor: preview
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

    /// Deactivate mid-learn (with key capture also active): one stop each,
    /// both captures cancelled, mappings preserved, nothing captures hidden.
    private func deactivateDuringLearn(_ fixture: InputFixture, on session: HostedAccessibilitySession) {
        fixture.learnSession.beginCapture(for: .kick)
        #expect(fixture.learnSession.isCapturing, "learn setup failed: source must be available")
        fixture.keyCaptureState.selectedDrumType = .tom1
        fixture.keyCaptureState.isCapturingKey = true
        _ = session.labels()

        press(session, "Deactivate input")
        #expect(waitUntil(on: session) {
            fixture.sourceListener.stopCount == 1 && fixture.packetListener.stopCount == 1
        })
        #expect(!fixture.learnSession.isCapturing, "deactivation during learn must cancel learn")
        #expect(waitUntil(on: session) {
            !fixture.keyCaptureState.isCapturingKey && fixture.keyCaptureState.selectedDrumType == nil
        }, "deactivation must cancel key capture")

        #expect(fixture.settings.getMidiMappings()[38] == .snare)
        #expect(fixture.settings.getKeyBinding(for: .snare) == "f")

        #expect(!fixture.packetListener.isListening)
        let hiddenEvent = MIDINoteEvent(
            sourceID: "source-1", channel: 9, note: 60, velocity: 120, hostTime: 10
        )
        #expect(fixture.learnSession.consume(hiddenEvent, selectedSourceID: "source-1") == false)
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
        let fixture = makeFixture(monitorsHardware: nil)
        defer { fixture.userDefaults.removePersistentDomain(forName: fixture.suiteName) }
        #expect(fixture.inputView.monitorsHardware == false)

        let session = HostedAccessibilitySession(
            of: LifecycleHarness(inputView: fixture.inputView),
            viewport: CGSize(width: 1440, height: 1200)
        )
        defer { session.close() }

        #expect(waitUntil(on: session) {
            session.labels().labels.contains("Reset All Mappings to Default")
        })
        press(session, "Deactivate input")
        press(session, "Activate input")
        press(session, "Pop input")
        #expect(waitUntil(on: session) { session.labels().labels.contains("Input popped") })
        #expect(fixture.sourceListener.startCount == 0 && fixture.packetListener.startCount == 0)
        #expect(fixture.sourceListener.stopCount == 0 && fixture.packetListener.stopCount == 0)
    }

    // MARK: - macOS key capture

    private func keyEvent(
        characters: String,
        keyCode: UInt16,
        modifiers: NSEvent.ModifierFlags
    ) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: modifiers,
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: characters,
            charactersIgnoringModifiers: characters,
            isARepeat: false,
            keyCode: keyCode
        )!
    }

    // `keyMonitor` is @State, unreadable from an unmounted struct copy, so
    // the handler contract is asserted here without installing a monitor
    // (an unmounted install would leak it: its token could never be read
    // back for removal, and it would swallow later tests' key events).
    // The mounted install/removal is proven by the overlay test below.
    @Test("macOS key monitor: Command passes through, ordinary key binds")
    func keyMonitorCommandPassthroughAndOrdinaryBind() {
        let (settings, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "InputSettingsDestinationActiveTests.keyMonitor"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let keyCaptureState = InputKeyCaptureState()
        var view = InputSettingsView(
            settingsManager: settings,
            keyCaptureState: keyCaptureState,
            monitorsHardware: false
        )
        view.startKeyCapture(for: .kick)
        #expect(keyCaptureState.isCapturingKey && keyCaptureState.selectedDrumType == .kick)
        #expect(view.selectedDrumType == .kick)

        // Cmd-1 must never become a binding and must pass through unchanged.
        let commandEvent = keyEvent(characters: "1", keyCode: 18, modifiers: [.command])
        let passthrough = view.handleKeyMonitorEvent(commandEvent)
        #expect(passthrough === commandEvent, "Command event must be returned unchanged")
        #expect(settings.getKeyBinding(for: .kick) == "space", "Command shortcut became a binding")
        #expect(keyCaptureState.isCapturingKey, "Command event must not complete capture")

        // An ordinary key still binds and completes capture.
        let ordinaryEvent = keyEvent(characters: "x", keyCode: 7, modifiers: [])
        let consumed = view.handleKeyMonitorEvent(ordinaryEvent)
        #expect(consumed == nil)
        #expect(settings.getKeyBinding(for: .kick) == "x")
        #expect(!keyCaptureState.isCapturingKey && keyCaptureState.selectedDrumType == nil)
    }

    /// Mounted proof: with capture preset, the overlay mounts (its Cancel
    /// button vends) and pressing Cancel removes it — the overlay's
    /// disappearance path is the production `stopKeyEventMonitoring()`
    /// teardown. `keyMonitor` itself is @State and cannot be read back
    /// from the originating struct copy once SwiftUI installs its own
    /// storage, so removal is proven by the lifecycle it drives; the
    /// monitor's fire/bind/passthrough contract is asserted above.
    @Test("macOS mounted overlay removal runs capture teardown")
    func mountedOverlayRemovalRunsTeardown() {
        let (settings, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "InputSettingsDestinationActiveTests.overlayRemoval"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let keyCaptureState = InputKeyCaptureState()
        keyCaptureState.selectedDrumType = .snare
        keyCaptureState.isCapturingKey = true
        let inputView = InputSettingsView(
            settingsManager: settings,
            keyCaptureState: keyCaptureState,
            monitorsHardware: false
        )

        let session = HostedAccessibilitySession(
            of: inputView,
            viewport: CGSize(width: 1440, height: 1200)
        )
        defer { session.close() }

        #expect(keyCaptureState.isCapturingKey)
        #expect(waitUntil(on: session) { session.labels().labels.contains("Cancel") })

        press(session, "Cancel")
        #expect(waitUntil(on: session) {
            !keyCaptureState.isCapturingKey && keyCaptureState.selectedDrumType == nil
        })
        #expect(waitUntil(on: session) { !session.labels().labels.contains("Cancel") })
        // No binding was taken by the cancelled capture.
        #expect(settings.getKeyBinding(for: .snare) == "f")
    }
    #endif
}
