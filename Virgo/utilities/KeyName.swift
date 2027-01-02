//
//  KeyName.swift
//  Virgo
//
//  The name a key is stored under, for Settings and gameplay alike, and its text on a chip.
//

#if os(macOS)
import AppKit
#else
import Foundation
#endif

enum KeyName {
    static let escapeKeyCode: UInt16 = 53

    /// By place on the keyboard, so these keys also work on layouts that put another character there.
    private static let names: [UInt16: String] = [
        49: "space", escapeKeyCode: "escape", 36: "return", 48: "tab", 51: "delete",
        123: "left", 124: "right", 125: "down", 126: "up",
        3: "f", 38: "j", 2: "d", 40: "k", 1: "s", 37: "l", 41: "semicolon", 5: "g"
    ]

    /// Changing a name here breaks the mappings that players have stored.
    static func name(keyCode: UInt16, characters: String?) -> String {
        if let name = names[keyCode] { return name }
        if let characters = characters?.lowercased(), !characters.isEmpty { return characters }
        return "key\(keyCode)"
    }

    #if os(macOS)
    static func name(of event: NSEvent) -> String {
        name(keyCode: event.keyCode, characters: event.characters)
    }
    #endif

    private static let texts = [
        "space": "Space", "escape": "Esc", "return": "Return", "tab": "Tab", "delete": "Delete",
        "left": "←", "right": "→", "down": "↓", "up": "↑", "semicolon": ";",
        // Keys without a visible character. AppKit gives most of them one from a private range.
        "\u{3}": "Enter", "\u{F727}": "Insert", "\u{F728}": "Del", "\u{F729}": "Home", "\u{F72B}": "End",
        "\u{F72C}": "PgUp", "\u{F72D}": "PgDn", "\u{F739}": "Clear", "\u{F746}": "Help"
    ]

    static func text(for name: String) -> String {
        if let text = texts[name] { return text }
        if name.count > 3, name.hasPrefix("key") { return "Key \(name.dropFirst(3))" }
        guard let scalar = name.unicodeScalars.first else { return name }
        switch scalar.value {
        case 0xF704...0xF726: return "F\(scalar.value - 0xF703)"
        // With Control held, a letter arrives as its control character.
        case 1...26: return "⌃\(Character(UnicodeScalar(UInt8(scalar.value + 64))))"
        default: break
        }
        let hasNoShape = scalar.properties.isWhitespace
            || [.control, .format, .privateUse].contains(scalar.properties.generalCategory)
        return hasNoShape ? "Key" : name.uppercased()
    }

    /// VoiceOver may pass over a lone symbol, so those are read by name: "semicolon", "left", "comma".
    static func spokenText(for name: String) -> String {
        let text = text(for: name)
        guard text.count == 1, let scalar = text.unicodeScalars.first, !CharacterSet.alphanumerics.contains(scalar)
        else { return text }
        return name.count > 1 ? name : scalar.properties.name?.lowercased() ?? text
    }
}
