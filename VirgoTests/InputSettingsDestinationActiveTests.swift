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

#if os(macOS)
/// Counting stand-in for the `NSEvent` local-monitor seam: records every
/// install/remove with token identity so mounted tests can prove the
/// overlay installed exactly one monitor and teardown removed that
/// exact token — deterministically, with no real event dispatch.
private final class CountingKeyEventMonitor: KeyEventMonitoring {
    private(set) var installedTokens: [NSObject] = []
    private(set) var removedTokens: [NSObject] = []

    var installCount: Int { installedTokens.count }
    var removeCount: Int { removedTokens.count }
    var activeCount: Int { installedTokens.count - removedTokens.count }

    func installLocalMonitor(handler: @escaping (Any) -> Any?) -> Any? {
        let token = NSObject()
        installedTokens.append(token)
        return token
    }

    func removeLocalMonitor(_ monitor: Any) {
        if let token = monitor as? NSObject {
            removedTokens.append(token)
        }
    }
}
#endif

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
        let keyCaptureState: InputKeyCaptureState
        let keyEventMonitor: CountingKeyEventMonitor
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
        let keyCaptureState = InputKeyCaptureState()
        let keyEventMonitor = CountingKeyEventMonitor()
        let makeInput: SettingsView.MakeInput = { layout, onBack in
            InputSettingsView(
                layout: layout,
                onBack: onBack,
                settingsManager: settings,
                keyCaptureState: keyCaptureState,
                midiDeviceRegistry: registry,
                midiLearnSession: learnSession,
                midiPreviewMonitor: preview,
                keyEventMonitor: keyEventMonitor,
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
            keyCaptureState: keyCaptureState,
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

    /// Deactivate mid-learn (with key capture also active): one stop each,
    /// both captures cancelled, mappings preserved, nothing captures hidden.
    private func deactivateDuringLearn(_ fixture: InputFixture, on session: HostedAccessibilitySession) {
        fixture.learnSession.beginCapture(for: .kick)
        #expect(fixture.learnSession.isCapturing, "learn setup failed: source must be available")
        fixture.keyCaptureState.selectedDrumType = .tom1
        fixture.keyCaptureState.isCapturingKey = true
        _ = session.labels()

        // The mounted overlay installed exactly one key monitor (spy token).
        #expect(waitUntil(on: session) { fixture.keyEventMonitor.installCount == 1 })
        #expect(fixture.keyEventMonitor.activeCount == 1)

        press(session, "Deactivate input")
        #expect(waitUntil(on: session) {
            fixture.sourceListener.stopCount == 1 && fixture.packetListener.stopCount == 1
        })
        // Deactivation cancelled key capture → overlay removal removed the
        // exact installed monitor token (no leaked monitor while hidden).
        #expect(waitUntil(on: session) { fixture.keyEventMonitor.removeCount == 1 })
        #expect(fixture.keyEventMonitor.activeCount == 0)
        #expect(fixture.keyEventMonitor.removedTokens.first === fixture.keyEventMonitor.installedTokens.first)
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
        #expect(fixture.keyEventMonitor.installCount == 1 && fixture.keyEventMonitor.removeCount == 1)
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

    // The handler contract is asserted here without installing a monitor:
    // an unmounted install's token lives in unreadable @State storage and
    // could never be removed (it would leak and swallow later tests' key
    // events). Mounted install/removal is proven via CountingKeyEventMonitor
    // in the overlay + lifecycle tests below, on the mounted view itself.
    @Test("macOS key monitor: Command passes through, ordinary key binds")
    func keyMonitorCommandPassthroughAndOrdinaryBind() {
        let (settings, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "InputSettingsDestinationActiveTests.keyMonitor"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let keyCaptureState = InputKeyCaptureState()
        var view = InputSettingsView(
            layout: .test,
            onBack: {},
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

        // Once capture is cancelled (e.g. a dock switch before overlay
        // disappearance removes the monitor), ordinary keys pass through.
        let afterCancelEvent = keyEvent(characters: "z", keyCode: 6, modifiers: [])
        let afterCancel = view.handleKeyMonitorEvent(afterCancelEvent)
        #expect(afterCancel === afterCancelEvent, "post-cancel key must pass through unchanged")
        #expect(settings.getKeyBinding(for: .kick) == "x", "post-cancel key must not rebind")
    }

    /// Mounted proof via the spy seam: with capture preset, the overlay
    /// mounts and installs exactly one monitor token; pressing Cancel
    /// cancels capture, removes the overlay, and its disappearance path
    /// removes that exact token (spy-verified, no real dispatch needed).
    /// Destination-deactivation removal is asserted in the lifecycle test.
    @Test("macOS mounted overlay: Cancel installs one monitor and removes its exact token")
    func mountedOverlayRemovalRunsTeardown() {
        let (settings, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "InputSettingsDestinationActiveTests.overlayRemoval"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let keyCaptureState = InputKeyCaptureState()
        keyCaptureState.selectedDrumType = .snare
        keyCaptureState.isCapturingKey = true
        let spy = CountingKeyEventMonitor()
        let inputView = InputSettingsView(
            layout: .test,
            onBack: {},
            settingsManager: settings,
            keyCaptureState: keyCaptureState,
            keyEventMonitor: spy,
            monitorsHardware: false
        )

        let session = HostedAccessibilitySession(
            of: inputView,
            viewport: CGSize(width: 1440, height: 1200)
        )
        defer { session.close() }

        #expect(keyCaptureState.isCapturingKey)
        #expect(waitUntil(on: session) { session.labels().labels.contains("Cancel") })
        #expect(waitUntil(on: session) { spy.installCount == 1 })
        #expect(spy.activeCount == 1)
        #expect(spy.removeCount == 0)

        press(session, "Cancel")
        #expect(waitUntil(on: session) {
            !keyCaptureState.isCapturingKey && keyCaptureState.selectedDrumType == nil
        })
        #expect(waitUntil(on: session) { !session.labels().labels.contains("Cancel") })
        #expect(waitUntil(on: session) { spy.removeCount == 1 })
        #expect(spy.activeCount == 0)
        #expect(spy.removedTokens.first === spy.installedTokens.first)
        // No binding was taken by the cancelled capture.
        #expect(settings.getKeyBinding(for: .snare) == "f")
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
            fixture.keyCaptureState.selectedDrumType = .tom1
            fixture.keyCaptureState.isCapturingKey = true
            #expect(waitUntil(on: session) { fixture.keyEventMonitor.activeCount == 1 }, how)
            action()
            expectListening(fixture, on: session, starts: visits, stops: visits, how)
            #expect(waitUntil(on: session) { fixture.keyEventMonitor.activeCount == 0 }, how)
            #expect(!fixture.keyCaptureState.isCapturingKey && fixture.keyCaptureState.selectedDrumType == nil, how)
            visits += 1
        }

        // The capture overlay covers the detail only, so the list stays usable.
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
