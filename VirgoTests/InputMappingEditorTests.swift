#if os(macOS)
import AppKit
import Testing
@testable import Virgo

/// Stands in for AppKit's local key monitor, and sends events to what is installed.
final class SpyKeyEventMonitor: KeyEventMonitoring {
    private var handlers: [(token: NSObject, handler: (Any) -> Any?)] = []
    private(set) var installCount = 0
    var activeCount: Int { handlers.count }

    func installLocalMonitor(handler: @escaping (Any) -> Any?) -> Any? {
        let token = NSObject()
        handlers.append((token, handler))
        installCount += 1
        return token
    }

    func removeLocalMonitor(_ monitor: Any) {
        handlers.removeAll { $0.token === monitor as? NSObject }
    }

    /// Whether the event was used up. As in AppKit, nobody uses it up when nothing is installed.
    @discardableResult
    func send(
        _ characters: String, keyCode: UInt16, modifiers: NSEvent.ModifierFlags = [], isRepeat: Bool = false
    ) -> Bool {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: isRepeat, keyCode: keyCode
        )!
        return handlers.contains { $0.handler(event) == nil }
    }
}

@Suite("InputMappingEditor Tests", .serialized)
@MainActor
struct InputMappingEditorTests {
    typealias Chip = InputMappingEditor.Chip
    typealias Conflict = InputMappingEditor.Conflict

    /// A kit "src" that is connected, the default mappings, and the timeout in the test's hands.
    @MainActor
    private final class Fixture {
        let settings: InputSettingsManager
        let userDefaults: UserDefaults
        let learnSession: MIDILearnSession
        let keys = SpyKeyEventMonitor()
        let editor: InputMappingEditor
        private let timer: Timer
        private let heard: Heard
        private let suiteName: String

        final class Timer { var fire: (@MainActor () -> Void)? }
        final class Heard { var texts: [String] = [] }
        var announced: [String] { heard.texts }

        init(isConnected: Bool = true) {
            (settings, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated()
            settings.setSelectedMIDISource(id: "src", displayName: "TD-17")
            let timer = Timer()
            let heard = Heard()
            learnSession = MIDILearnSession(
                settingsManager: settings,
                isSelectedSourceAvailable: { isConnected },
                makeTimeoutTimer: { _, action in
                    timer.fire = action
                    let source = DispatchSource.makeTimerSource()
                    source.resume()
                    return source
                }
            )
            editor = InputMappingEditor(
                settings: settings, learnSession: learnSession, keyEvents: keys, announce: { heard.texts.append($0) }
            )
            self.timer = timer
            self.heard = heard
        }

        deinit { UserDefaults.standard.removePersistentDomain(forName: suiteName) }

        func timeOut() { timer.fire?() }

        func hit(_ note: UInt8, source: String = "src", velocity: UInt8 = 100) {
            editor.receive(
                MIDINoteEvent(sourceID: source, channel: 9, note: note, velocity: velocity, hostTime: 0),
                selectedSourceID: "src"
            )
        }

        /// What a window opened now would show.
        var stored: InputSettingsManager { InputSettingsManager(userDefaults: userDefaults) }

        func expectIdle(_ what: Comment) {
            #expect(editor.state == .idle, what)
            #expect(keys.activeCount == 0, what)
            #expect(!learnSession.isCapturing, what)
        }
    }

    private let snareKey = Chip(drum: .snare, kind: .key)
    private let snarePad = Chip(drum: .snare, kind: .pad)
    private let hiHatKey = Chip(drum: .hiHat, kind: .key)
    private let hiHatPad = Chip(drum: .hiHat, kind: .pad)
    private let pedalKey = Chip(drum: .hiHatPedal, kind: .key)

    // MARK: - Set and clear

    @Test("A key is set on an empty chip, changed and cleared, and the other drums keep theirs")
    func setChangeAndClearKey() {
        let fixture = Fixture()
        let others = fixture.settings.getKeyboardMappings()
        for (name, keyCode) in [("p", 35), ("z", 6)] as [(String, UInt16)] {
            fixture.editor.tap(pedalKey)
            #expect(fixture.editor.state == .listening(pedalKey))
            #expect(fixture.keys.send(name, keyCode: keyCode))
            fixture.expectIdle("after \(name)")
            #expect(fixture.stored.getKeyBinding(for: .hiHatPedal) == name)
        }
        fixture.editor.tap(pedalKey)
        fixture.editor.clear()
        fixture.expectIdle("after clearing")
        #expect(fixture.stored.getKeyBinding(for: .hiHatPedal) == nil)
        #expect(fixture.stored.getKeyboardMappings() == others)
    }

    @Test("A pad is set, cleared and set on an empty chip, and the other drums keep theirs")
    func setChangeAndClearPad() {
        let fixture = Fixture()
        let others = fixture.settings.getMidiMappings().filter { $0.value != .snare }
        fixture.editor.tap(snarePad)
        fixture.hit(40)
        fixture.expectIdle("after a hit")
        #expect(fixture.stored.getMidiMapping(for: .snare) == 40)

        fixture.editor.tap(snarePad)
        fixture.editor.clear()
        fixture.expectIdle("after clearing")
        #expect(fixture.stored.getMidiMappings() == others)

        fixture.editor.tap(snarePad)
        fixture.hit(41)
        #expect(fixture.stored.getMidiMapping(for: .snare) == 41)
    }

    // MARK: - Conflicts

    private func makeConflict(_ kind: InputMappingEditor.Kind, in fixture: Fixture) -> Conflict {
        fixture.editor.tap(Chip(drum: .hiHat, kind: kind))
        if kind == .key { fixture.keys.send("f", keyCode: 3) } else { fixture.hit(38) }
        let mapping = kind == .key ? InputMappingEditor.Mapping.key("f") : .pad(38)
        let conflict = Conflict(drum: .hiHat, mapping: mapping, owner: .snare)
        #expect(fixture.editor.state == .conflict(conflict))
        return conflict
    }

    @Test("A key or pad in use saves nothing until Replace, which moves it", arguments: [
        InputMappingEditor.Kind.key, .pad
    ])
    func conflict(kind: InputMappingEditor.Kind) {
        let fixture = Fixture()
        let keys = fixture.settings.getKeyboardMappings()
        let pads = fixture.settings.getMidiMappings()
        func expectUnchanged(_ what: Comment) {
            fixture.expectIdle(what)
            #expect(fixture.stored.getKeyboardMappings() == keys, what)
            #expect(fixture.stored.getMidiMappings() == pads, what)
        }

        let conflict = makeConflict(kind, in: fixture)
        #expect(conflict.message == (kind == .key ? "F" : "Pad 38") + " is already used by Snare.")
        #expect(!fixture.learnSession.isCapturing)
        #expect(fixture.stored.getKeyboardMappings() == keys && fixture.stored.getMidiMappings() == pads)
        // A further hit or key does nothing.
        fixture.hit(99)
        #expect(!fixture.keys.send("x", keyCode: 7))
        #expect(fixture.editor.state == .conflict(conflict))
        fixture.editor.cancel()
        expectUnchanged("Cancel")

        _ = makeConflict(kind, in: fixture)
        #expect(fixture.keys.send("\u{1B}", keyCode: 53))
        expectUnchanged("Escape")

        _ = makeConflict(kind, in: fixture)
        fixture.editor.replace()
        fixture.expectIdle("Replace")
        if kind == .key {
            #expect(fixture.stored.getKeyBinding(for: .hiHat) == "f")
            #expect(fixture.stored.getKeyBinding(for: .snare) == nil)
            #expect(fixture.stored.getMidiMappings() == pads)
        } else {
            #expect(fixture.stored.getMidiMapping(for: .hiHat) == 38)
            #expect(fixture.stored.getMidiMapping(for: .snare) == nil)
            #expect(fixture.stored.getKeyboardMappings() == keys)
        }
    }

    @Test("The key or pad the drum already has just ends listening")
    func ownMapping() {
        let fixture = Fixture()
        fixture.editor.tap(snareKey)
        fixture.keys.send("f", keyCode: 3)
        fixture.expectIdle("own key")
        fixture.editor.tap(snarePad)
        fixture.hit(38)
        fixture.expectIdle("own pad")
        #expect(fixture.stored.getKeyBinding(for: .snare) == "f")
        #expect(fixture.stored.getMidiMapping(for: .snare) == 38)
    }

    @Test("A conflict goes away when the other drum gives up the key in another window")
    func conflictSettledElsewhere() async throws {
        let fixture = Fixture()
        let conflict = makeConflict(.key, in: fixture)
        let otherWindow = fixture.stored
        otherWindow.setKeyBinding("x", for: .kick)
        for _ in 0..<100 where fixture.settings.getKeyBinding(for: .kick) != "x" {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(fixture.editor.state == .conflict(conflict), "another drum's key does not matter")

        otherWindow.removeKeyBinding(for: .snare)
        for _ in 0..<100 where fixture.editor.state != .idle {
            try await Task.sleep(for: .milliseconds(10))
        }
        fixture.expectIdle("the key is free")
        #expect(fixture.stored.getKeyBinding(for: .hiHat) == "j")
    }

    // MARK: - Listening

    @Test("Listening ends, keeps the mapping and leaves no key monitor behind")
    func listeningEnds() {
        let fixture = Fixture()
        let ways: [(String, [Chip], () -> Void)] = [
            ("the same chip", [snareKey, snarePad], {
                if case .listening(let chip) = fixture.editor.state { fixture.editor.tap(chip) }
            }),
            ("Escape", [snareKey, snarePad], { #expect(fixture.keys.send("\u{1B}", keyCode: 53)) }),
            ("timeout", [snarePad], fixture.timeOut),
            ("reset or leaving", [snareKey, snarePad], fixture.editor.cancel),
            ("another source", [snareKey, snarePad], fixture.editor.stopListening),
            ("window not in front", [snareKey], {
                NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: NSApp?.keyWindow)
            })
        ]
        for (what, chips, end) in ways {
            for chip in chips {
                fixture.editor.tap(chip)
                #expect(fixture.editor.state == .listening(chip))
                #expect(fixture.keys.activeCount == 1)
                end()
                fixture.expectIdle("\(what), \(chip.kind)")
            }
        }
        #expect(fixture.stored.getKeyBinding(for: .snare) == "f")
        #expect(fixture.stored.getMidiMapping(for: .snare) == 38)
    }

    @Test("There is one listening chip or one conflict at a time")
    func oneAtATime() {
        let fixture = Fixture()
        fixture.editor.tap(snareKey)
        fixture.editor.tap(hiHatPad)
        #expect(fixture.editor.state == .listening(hiHatPad) && fixture.learnSession.isCapturing)
        #expect(!fixture.keys.send("x", keyCode: 7), "a key is not for a pad chip")
        fixture.editor.tap(snareKey)
        #expect(fixture.editor.state == .listening(snareKey) && !fixture.learnSession.isCapturing)
        fixture.hit(99)
        #expect(fixture.editor.state == .listening(snareKey), "a pad is not for a key chip")
        fixture.editor.cancel()

        _ = makeConflict(.key, in: fixture)
        fixture.editor.tap(pedalKey)
        #expect(fixture.editor.state == .listening(pedalKey) && fixture.keys.activeCount == 1)
        fixture.keys.send("p", keyCode: 35)
        #expect(fixture.stored.getKeyBinding(for: .hiHat) == "j" && fixture.stored.getKeyBinding(for: .snare) == "f")
        #expect(fixture.stored.getMidiMapping(for: .hiHat) == 42 && fixture.stored.getMidiMapping(for: .snare) == 38)
    }

    @Test("Command shortcuts pass through, and a held key counts only from its next press")
    func notTakenAsAKey() {
        let fixture = Fixture()
        fixture.editor.tap(pedalKey)
        #expect(!fixture.keys.send("1", keyCode: 18, modifiers: .command))
        #expect(fixture.keys.send("x", keyCode: 7, isRepeat: true))
        #expect(fixture.editor.state == .listening(pedalKey))
        #expect(fixture.stored.getKeyBinding(for: .hiHatPedal) == nil)
        fixture.keys.send("x", keyCode: 7)
        #expect(fixture.stored.getKeyBinding(for: .hiHatPedal) == "x")
    }

    @Test("Without a connected source only keys listen, and other devices are not heard")
    func source() {
        let offline = Fixture(isConnected: false)
        offline.editor.tap(snarePad)
        offline.expectIdle("no source")
        offline.editor.tap(pedalKey)
        #expect(offline.editor.state == .listening(pedalKey))
        offline.editor.cancel()

        let fixture = Fixture()
        fixture.editor.tap(snarePad)
        fixture.hit(40, source: "other")
        fixture.hit(40, velocity: 0)
        #expect(fixture.editor.state == .listening(snarePad))
        #expect(fixture.stored.getMidiMapping(for: .snare) == 38)
        fixture.editor.cancel()
    }

    // MARK: - VoiceOver

    @Test("Chips have a label, and listening, a new mapping, a conflict and a timeout are announced")
    func voiceOver() {
        let fixture = Fixture()
        let editor = fixture.editor
        #expect(snareKey.label(editor.mapping(of: snareKey)) == "Snare, key F")
        #expect(snarePad.label(editor.mapping(of: snarePad)) == "Snare, pad 38")
        #expect(pedalKey.label(editor.mapping(of: pedalKey)) == "Hi-Hat Pedal, no key")
        #expect(snarePad.label(nil) == "Snare, no pad")
        #expect(Chip(drum: .ride, kind: .key).label(.key("semicolon")) == "Ride, key semicolon")

        editor.tap(pedalKey)
        fixture.keys.send("p", keyCode: 35)
        editor.tap(snarePad)
        fixture.timeOut()
        _ = makeConflict(.pad, in: fixture)
        editor.replace()
        editor.tap(hiHatPad)
        editor.clear()
        #expect(fixture.announced == [
            "Press a key for Hi-Hat Pedal", "Hi-Hat Pedal, key P",
            "Hit a pad for Snare", "No pad was hit.",
            "Hit a pad for Hi-Hat", "Pad 38 is already used by Snare.", "Hi-Hat, pad 38",
            "Hit a pad for Hi-Hat", "Hi-Hat, no pad"
        ])
    }
}
#endif
