#if os(macOS)
import AppKit
import Testing
@testable import Virgo

@Suite("KeyName Tests", .serialized)
@MainActor
struct KeyNameTests {
    /// Players have these names stored.
    @Test("The default keys, and the other keys with a fixed name, keep the names gameplay has always used")
    func fixedNames() {
        let names: [UInt16: String] = [
            49: "space", 53: "escape", 36: "return", 48: "tab", 51: "delete",
            123: "left", 124: "right", 125: "down", 126: "up",
            3: "f", 38: "j", 2: "d", 40: "k", 1: "s", 37: "l", 41: "semicolon", 5: "g"
        ]
        for (keyCode, name) in names {
            #expect(KeyName.name(keyCode: keyCode, characters: "?") == name)
        }
        #expect(KeyName.name(keyCode: 12, characters: "Q") == "q")
        #expect(KeyName.name(keyCode: 10, characters: "") == "key10")
        #expect(KeyName.name(keyCode: 10, characters: nil) == "key10")
    }

    @Test("Every key has a short text that can be read", arguments: [
        ("space", "Space"), ("semicolon", ";"), ("left", "←"), ("return", "Return"), ("f", "F"), ("7", "7"),
        ("é", "É"), ("\u{F704}", "F1"), ("\u{F708}", "F5"), ("\u{F70F}", "F12"), ("\u{F72C}", "PgUp"),
        ("\u{1}", "⌃A"), ("\u{3}", "Enter"), ("key10", "Key 10"), ("\u{F8FF}", "Key"), ("\u{A0}", "Key")
    ])
    func texts(name: String, text: String) {
        #expect(KeyName.text(for: name) == text)
    }

    /// Keys as they arrive from AppKit: keyCode and characters.
    @Test("A key set in Settings plays that drum in gameplay", arguments: [
        (41, ";"), (41, "s"), (12, "q"), (3, "F"), (49, " "), (36, "\r"), (123, "\u{F702}"), (96, "\u{F708}"),
        (10, "")
    ] as [(UInt16, String)])
    func settingsAndGameplayAgree(keyCode: UInt16, characters: String) async throws {
        let (settings, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
            suiteName: "KeyNameTests.settingsAndGameplayAgree"
        )
        defer { userDefaults.removePersistentDomain(forName: suiteName) }
        let event = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode
        ))
        settings.setKeyBinding(KeyName.name(of: event), for: .cowbell)

        let delegate = InputManagerMIDIGameplayTests.RecordingInputManagerDelegate()
        let input = InputManager(settingsManager: settings)
        input.delegate = delegate
        input.configure(bpm: 120, timeSignature: .fourFour, notes: [])
        input.startListening(songStartTime: Date())
        defer { input.stopListening() }
        input.handleKeyboardEvent(event)

        for _ in 0..<100 where delegate.receivedHits.isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(delegate.receivedHits.map(\.drumType) == [.cowbell])
    }
}
#endif
