// Virgo/design/Toybox/ToyboxCandy.swift
import SwiftUI

/// The six fixed candy accent hues in the mockups' immutable order — never
/// reorder for display. Candy fills always take dark (`textOnCandy`) text,
/// even on the dark surface.
enum ToyboxCandy: String, CaseIterable, Equatable, Hashable, Sendable {
    case tomato
    case mint
    case sun
    case sky
    case pink
    case grape

    var hex: UInt32 {
        switch self {
        case .tomato: return 0xFF6B4A
        case .mint: return 0x35D6AE
        case .sun: return 0xFFD23F
        case .sky: return 0x6BB2FF
        case .pink: return 0xFF94CE
        case .grape: return 0xB79CFF
        }
    }

    var color: Color { Color(hex: hex) }

    var displayName: String {
        switch self {
        case .tomato: return "Tomato"
        case .mint: return "Mint"
        case .sun: return "Sun"
        case .sky: return "Sky"
        case .pink: return "Pink"
        case .grape: return "Grape"
        }
    }
}

extension TimingAccuracy {
    /// Candy hue signaling this judgment (Perfect=mint, Great=sky, Good=sun,
    /// Miss=tomato). No duplicate judgment enum — this extends the gameplay one.
    var toyboxCandy: ToyboxCandy {
        switch self {
        case .perfect: return .mint
        case .great: return .sky
        case .good: return .sun
        case .miss: return .tomato
        }
    }

    var toyboxColor: Color { toyboxCandy.color }

    var toyboxLabel: String {
        switch self {
        case .perfect: return "Perfect"
        case .great: return "Great"
        case .good: return "Good"
        case .miss: return "Miss"
        }
    }
}

extension Difficulty {
    /// Level colour, reusing the judgment palette on purpose (a level always
    /// shows its name, so colour is never the only cue).
    var toyboxCandy: ToyboxCandy {
        switch self {
        case .easy: return .mint
        case .medium: return .sky
        case .hard: return .sun
        case .expert: return .tomato
        }
    }
}

extension DrumType {
    /// Drum colour used by the drum picture and legends.
    var toyboxCandy: ToyboxCandy {
        switch self {
        case .kick: return .tomato
        case .snare: return .sky
        case .tom1, .tom2, .tom3: return .mint
        case .crash: return .pink
        case .ride: return .grape
        case .hiHat, .hiHatPedal, .cowbell: return .sun
        }
    }
}

extension AppDestination {
    /// Dock icon tile colour for this destination.
    var toyboxCandy: ToyboxCandy {
        switch self {
        case .songs: return .tomato
        case .metronome: return .sky
        case .scores: return .sun
        case .settings: return .grape
        }
    }
}
