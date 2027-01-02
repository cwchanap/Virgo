import Testing
import Foundation
import CoreMIDI
@testable import Virgo

@Suite("MIDIPreviewMonitor Tests", .serialized)
@MainActor
struct MIDIPreviewMonitorTests {
    final class StubMIDISourceIDResolver: MIDISourceIDResolving {
        var idsByUniqueID: [Int32: String]

        init(idsByUniqueID: [Int32: String] = [:]) {
            self.idsByUniqueID = idsByUniqueID
        }

        func stableSourceID(for uniqueID: Int32) -> String {
            idsByUniqueID[uniqueID] ?? "coremidi:\(uniqueID)"
        }
    }

    final class StubMIDIPreviewPacketListener: MIDIPreviewPacketListening {
        private var onPackets: ((UnsafePointer<MIDIPacketList>, Int32, String) -> Void)?
        private(set) var startCallCount = 0
        private(set) var stopCallCount = 0
        var startResult = true

        func start(_ onPackets: @escaping (UnsafePointer<MIDIPacketList>, Int32, String) -> Void) -> Bool {
            startCallCount += 1
            self.onPackets = onPackets
            return startResult
        }

        func stop() {
            stopCallCount += 1
            onPackets = nil
        }

        func emit(timestamp: UInt64, bytes: [UInt8], sourceUniqueID: Int32, sourceDisplayName: String) {
            withSinglePacketList(timestamp: timestamp, bytes: bytes) { packetList in
                onPackets?(packetList, sourceUniqueID, sourceDisplayName)
            }
        }

        private func withSinglePacketList(
            timestamp: UInt64,
            bytes: [UInt8],
            body: (UnsafePointer<MIDIPacketList>) -> Void
        ) {
            let bufferSize = MemoryLayout<MIDIPacketList>.size
            let buffer = UnsafeMutableRawPointer.allocate(
                byteCount: bufferSize,
                alignment: MemoryLayout<MIDIPacketList>.alignment
            )
            defer { buffer.deallocate() }

            let packetListPointer = buffer.bindMemory(to: MIDIPacketList.self, capacity: 1)
            let initialPacket = MIDIPacketListInit(packetListPointer)
            var mutableBytes = bytes
            guard MIDIPacketListAdd(
                packetListPointer,
                bufferSize,
                initialPacket,
                timestamp,
                mutableBytes.count,
                &mutableBytes
            ) != nil else {
                Issue.record("Failed to create MIDIPacketList for test input")
                return
            }

            body(UnsafePointer(packetListPointer))
        }
    }

    @Test("preview monitor forwards idle events into diagnostics")
    func previewMonitorForwardsIdleEventsIntoDiagnostics() {
        let (settings, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "MIDIPreviewMonitorTests.previewMonitorForwardsIdleEventsIntoDiagnostics"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        settings.setSelectedMIDISource(id: "coremidi:2", displayName: "TD-17")
        settings.setMidiMapping(40, for: .snare)

        let diagnostics = MIDIDiagnosticsStore()
        let monitor = MIDIPreviewMonitor(
            eventRouter: MIDIEventRouter(),
            diagnosticsStore: diagnostics,
            settingsManager: settings
        )

        monitor.handle(
            packets: [.init(timestamp: 10, bytes: [0x99, 40, 120])],
            sourceID: "coremidi:2",
            sourceDisplayName: "TD-17"
        )

        #expect(diagnostics.lastEvent?.sourceID == "coremidi:2")
        #expect(diagnostics.lastEvent?.sourceDisplayName == "TD-17")
        #expect(diagnostics.lastEvent?.note == 40)
        #expect(diagnostics.lastEvent?.mappedDrumType == .snare)
    }

    @Test("with a chosen source only its hits are recorded, with none the hits of any device")
    func recordsOnlyTheChosenSource() {
        let (settings, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated()
        defer { userDefaults.removePersistentDomain(forName: suiteName) }
        let diagnostics = MIDIDiagnosticsStore()
        let monitor = MIDIPreviewMonitor(diagnosticsStore: diagnostics, settingsManager: settings)
        func hit(_ note: UInt8, _ source: String) {
            monitor.handle(packets: [.init(timestamp: 1, bytes: [0x99, note, 90])], sourceID: source,
                           sourceDisplayName: source)
        }

        hit(40, "other")
        #expect(diagnostics.lastEvent?.note == 40)
        settings.setSelectedMIDISource(id: "kit", displayName: "Kit")
        hit(41, "kit")
        hit(42, "other")
        #expect(diagnostics.lastEvent?.note == 41 && diagnostics.hitCount == 2)
    }

    @Test("start and stop delegate live preview listening through the injected listener")
    func startAndStopDelegateLivePreviewListening() {
        let (settings, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "MIDIPreviewMonitorTests.startAndStopDelegateLivePreviewListening"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        settings.setMidiMapping(38, for: .snare)

        let diagnostics = MIDIDiagnosticsStore()
        let listener = StubMIDIPreviewPacketListener()
        let resolver = StubMIDISourceIDResolver(idsByUniqueID: [17: "coremidi:17"])
        let monitor = MIDIPreviewMonitor(
            diagnosticsStore: diagnostics,
            settingsManager: settings,
            sourceIDResolver: resolver,
            packetListener: listener
        )

        monitor.start()
        listener.emit(timestamp: 10, bytes: [0x99, 38, 100], sourceUniqueID: 17, sourceDisplayName: "TD-17")
        monitor.stop()

        #expect(listener.startCallCount == 1)
        #expect(listener.stopCallCount == 1)
        #expect(diagnostics.lastEvent?.sourceID == "coremidi:17")
        #expect(diagnostics.lastEvent?.sourceDisplayName == "TD-17")
        #expect(diagnostics.lastEvent?.note == 38)
        #expect(diagnostics.lastEvent?.mappedDrumType == .snare)
    }

    @Test("start reports injected listener startup failure")
    func startReportsInjectedListenerStartupFailure() {
        let (settings, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "MIDIPreviewMonitorTests.startReportsInjectedListenerStartupFailure"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let diagnostics = MIDIDiagnosticsStore()
        let listener = StubMIDIPreviewPacketListener()
        listener.startResult = false
        let monitor = MIDIPreviewMonitor(
            diagnosticsStore: diagnostics,
            settingsManager: settings,
            packetListener: listener
        )

        let didStart = monitor.start()

        #expect(didStart == false)
        #expect(listener.startCallCount == 1)
    }

    @Test("preview monitor forwards decoded events through the optional callback")
    func previewMonitorForwardsDecodedEventsThroughTheOptionalCallback() {
        let (settings, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "MIDIPreviewMonitorTests.previewMonitorForwardsDecodedEventsThroughTheOptionalCallback"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        settings.setMidiMapping(36, for: .kick)

        let diagnostics = MIDIDiagnosticsStore()
        let monitor = MIDIPreviewMonitor(
            diagnosticsStore: diagnostics,
            settingsManager: settings
        )

        var receivedEvent: MIDINoteEvent?
        monitor.onEvent = { event in
            receivedEvent = event
        }

        monitor.handle(
            packets: [.init(timestamp: 25, bytes: [0x90, 36, 96])],
            sourceID: "coremidi:99",
            sourceDisplayName: "Practice Kit"
        )

        #expect(receivedEvent?.sourceID == "coremidi:99")
        #expect(receivedEvent?.note == 36)
        #expect(receivedEvent?.velocity == 96)
        #expect(diagnostics.lastEvent?.mappedDrumType == .kick)
    }

    @Test("preview monitor records learned mapping changes on the first hit")
    func previewMonitorRecordsLearnedMappingChangesOnTheFirstHit() {
        let (settings, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "MIDIPreviewMonitorTests.previewMonitorRecordsLearnedMappingChangesOnTheFirstHit"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        settings.setSelectedMIDISource(id: "coremidi:2", displayName: "TD-17")

        let diagnostics = MIDIDiagnosticsStore()
        let learnSession = MIDILearnSession(settingsManager: settings)
        let monitor = MIDIPreviewMonitor(
            diagnosticsStore: diagnostics,
            settingsManager: settings
        )

        learnSession.beginCapture(for: .ride, timeoutSeconds: 1)
        monitor.onEvent = { event in
            _ = learnSession.consume(event, selectedSourceID: settings.getSelectedMIDISource()?.id)
        }

        monitor.handle(
            packets: [.init(timestamp: 50, bytes: [0x90, 40, 110])],
            sourceID: "coremidi:2",
            sourceDisplayName: "TD-17"
        )

        #expect(settings.getMidiMappings()[40] == .ride)
        #expect(diagnostics.lastEvent?.note == 40)
        #expect(diagnostics.lastEvent?.mappedDrumType == .ride)
    }

    @Test("stop prevents already-enqueued main-queue publishes from firing")
    func stopPreventsEnqueuedPublishes() async throws {
        let (settings, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "MIDIPreviewMonitorTests.stopPreventsEnqueuedPublishes"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let diagnostics = MIDIDiagnosticsStore()
        let monitor = MIDIPreviewMonitor(
            diagnosticsStore: diagnostics,
            settingsManager: settings
        )

        var eventCount = 0
        monitor.onEvent = { _ in
            eventCount += 1
        }

        monitor.start()

        // Simulate a packet arriving on a background thread, which enqueues
        // a DispatchQueue.main.async block.
        let semaphore = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            monitor.handle(
                packets: [.init(timestamp: 10, bytes: [0x99, 40, 120])],
                sourceID: "coremidi:1",
                sourceDisplayName: "Test Source"
            )
            semaphore.signal()
        }
        semaphore.wait()

        // stop() sets isActive = false and advances sessionGeneration
        // before the enqueued block runs.
        monitor.stop()

        // Yield to let any pending main-queue blocks execute.
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(eventCount == 0, "Event should NOT have been delivered after stop()")
        #expect(diagnostics.lastEvent == nil, "Diagnostics should NOT have been recorded after stop()")
    }

    @Test("handle on main thread after stop still publishes (synchronous, no race)")
    func handleOnMainThreadAfterStopStillPublishes() {
        // Main-thread handle() calls are synchronous and not susceptible to
        // the async-dispatch race that isActive guards against. They publish
        // regardless of the active state — the caller explicitly invoked it.
        let (settings, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "MIDIPreviewMonitorTests.handleOnMainThreadAfterStopStillPublishes"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let diagnostics = MIDIDiagnosticsStore()
        let monitor = MIDIPreviewMonitor(
            diagnosticsStore: diagnostics,
            settingsManager: settings
        )

        var eventCount = 0
        monitor.onEvent = { _ in
            eventCount += 1
        }

        monitor.start()
        monitor.stop()

        // Calling handle() directly on main thread publishes — no race condition.
        monitor.handle(
            packets: [.init(timestamp: 10, bytes: [0x99, 40, 120])],
            sourceID: "coremidi:1",
            sourceDisplayName: "Test Source"
        )

        #expect(eventCount == 1, "Main-thread handle() should still publish after stop()")
        #expect(diagnostics.lastEvent?.note == 40)
    }

    @Test("background-thread handle after stop is blocked by session generation guard")
    func backgroundThreadHandleAfterStopIsBlocked() async throws {
        let (settings, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "MIDIPreviewMonitorTests.backgroundThreadHandleAfterStopIsBlocked"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let diagnostics = MIDIDiagnosticsStore()
        let monitor = MIDIPreviewMonitor(
            diagnosticsStore: diagnostics,
            settingsManager: settings
        )

        var eventCount = 0
        monitor.onEvent = { _ in
            eventCount += 1
        }

        // Stop without ever starting — isActive is false.
        monitor.stop()

        let semaphore = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            monitor.handle(
                packets: [.init(timestamp: 10, bytes: [0x99, 40, 120])],
                sourceID: "coremidi:1",
                sourceDisplayName: "Test Source"
            )
            semaphore.signal()
        }
        semaphore.wait()

        // Yield to let any pending main-queue blocks execute.
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(eventCount == 0, "Background-thread handle should be blocked when not active")
    }

    @Test("start resets session generation to allow background events through again")
    func startResetsSessionGeneration() async throws {
        let (settings, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "MIDIPreviewMonitorTests.startResetsSessionGeneration"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let diagnostics = MIDIDiagnosticsStore()
        let monitor = MIDIPreviewMonitor(
            diagnosticsStore: diagnostics,
            settingsManager: settings
        )

        var eventCount = 0
        monitor.onEvent = { _ in
            eventCount += 1
        }

        monitor.start()
        monitor.stop()

        // After stop, background-thread events should be blocked.
        let semaphore1 = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            monitor.handle(
                packets: [.init(timestamp: 10, bytes: [0x99, 40, 120])],
                sourceID: "coremidi:1",
                sourceDisplayName: "Test Source"
            )
            semaphore1.signal()
        }
        semaphore1.wait()
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(eventCount == 0)

        // After restart, background-thread events should flow again.
        monitor.start()
        let semaphore2 = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            monitor.handle(
                packets: [.init(timestamp: 20, bytes: [0x99, 36, 80])],
                sourceID: "coremidi:1",
                sourceDisplayName: "Test Source"
            )
            semaphore2.signal()
        }
        semaphore2.wait()
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(eventCount == 1)
        #expect(diagnostics.lastEvent?.note == 36)
    }

    @Test("failed start resets session generation to 0")
    func failedStartResetsSessionGeneration() async throws {
        let (settings, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "MIDIPreviewMonitorTests.failedStartResetsSessionGeneration"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let diagnostics = MIDIDiagnosticsStore()
        let listener = StubMIDIPreviewPacketListener()
        listener.startResult = false
        let monitor = MIDIPreviewMonitor(
            diagnosticsStore: diagnostics,
            settingsManager: settings,
            packetListener: listener
        )

        let didStart = monitor.start()
        #expect(didStart == false)

        // Even though start() was called, it failed, so isActive is false.
        var eventCount = 0
        monitor.onEvent = { _ in
            eventCount += 1
        }

        // Test from background thread since isActive only guards that path.
        let semaphore = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            monitor.handle(
                packets: [.init(timestamp: 10, bytes: [0x99, 40, 120])],
                sourceID: "coremidi:1",
                sourceDisplayName: "Test Source"
            )
            semaphore.signal()
        }
        semaphore.wait()
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(eventCount == 0, "Background events should not flow after failed start")
    }

    @Test("stale enqueued block from previous session is rejected after stop-then-start")
    func staleEnqueuedBlockRejectedAfterStopStart() async throws {
        let (settings, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "MIDIPreviewMonitorTests.staleEnqueuedBlockRejectedAfterStopStart"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let diagnostics = MIDIDiagnosticsStore()
        let monitor = MIDIPreviewMonitor(
            diagnosticsStore: diagnostics,
            settingsManager: settings
        )

        var receivedNotes: [UInt8] = []
        monitor.onEvent = { event in
            receivedNotes.append(event.note)
        }

        monitor.start()

        // Enqueue a stale event from session 1 on a background thread.
        let semaphore = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            monitor.handle(
                packets: [.init(timestamp: 10, bytes: [0x99, 40, 120])],
                sourceID: "coremidi:1",
                sourceDisplayName: "Stale Source"
            )
            semaphore.signal()
        }
        semaphore.wait()

        // Stop session 1, then start session 2. The stale block from session 1
        // is still on the main queue but captured generation 1; session 2 is now
        // generation 2.
        monitor.stop()
        monitor.start()

        // Send a fresh event in session 2 from the main thread (synchronous).
        monitor.handle(
            packets: [.init(timestamp: 20, bytes: [0x99, 36, 80])],
            sourceID: "coremidi:1",
            sourceDisplayName: "Fresh Source"
        )

        // Yield to let the stale main-queue block execute (and be rejected).
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(receivedNotes == [36], "Only the fresh session-2 event should arrive; stale session-1 event (note 40) must be rejected")
        #expect(diagnostics.lastEvent?.note == 36)
    }
}
