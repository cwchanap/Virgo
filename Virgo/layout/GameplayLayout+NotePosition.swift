//
//  GameplayLayout+NotePosition.swift
//  Virgo
//
//  The names of the staff positions: the ones players read, and the stored ones.
//

extension GameplayLayout.NotePosition {
    /// Lines and spaces are counted from the bottom.
    var displayName: String {
        switch self {
        // Extended positions above staff
        case .aboveLine9: return "Fifth line above"
        case .aboveLine8: return "Fourth line above"
        case .aboveLine7: return "Third line above"
        case .aboveLine6: return "Second line above"
        case .aboveLine5: return "First line above"

        // Main staff positions
        case .line5: return "Fifth line"
        case .spaceBetween4And5: return "Fourth space"
        case .line4: return "Fourth line"
        case .spaceBetween3And4: return "Third space"
        case .line3: return "Third line"
        case .spaceBetween2And3: return "Second space"
        case .line2: return "Second line"
        case .spaceBetween1And2: return "First space"
        case .line1: return "First line"

        // Extended positions below staff
        case .spaceBetweenLine1AndBelow: return "Space below"
        case .belowLine1: return "First line below"
        case .belowLine2: return "Second line below"
        case .belowLine3: return "Third line below"
        case .belowLine4: return "Fourth line below"
        case .belowLine5: return "Fifth line below"
        case .belowLine6: return "Sixth line below"
        }
    }

    var rawValue: String {
        switch self {
        // Extended positions above staff
        case .aboveLine9: return "aboveLine9"
        case .aboveLine8: return "aboveLine8"
        case .aboveLine7: return "aboveLine7"
        case .aboveLine6: return "aboveLine6"
        case .aboveLine5: return "aboveLine5"

        // Main staff positions
        case .line5: return "line5"
        case .spaceBetween4And5: return "spaceBetween4And5"
        case .line4: return "line4"
        case .spaceBetween3And4: return "spaceBetween3And4"
        case .line3: return "line3"
        case .spaceBetween2And3: return "spaceBetween2And3"
        case .line2: return "line2"
        case .spaceBetween1And2: return "spaceBetween1And2"
        case .line1: return "line1"

        // Extended positions below staff
        case .spaceBetweenLine1AndBelow: return "spaceBetweenLine1AndBelow"
        case .belowLine1: return "belowLine1"
        case .belowLine2: return "belowLine2"
        case .belowLine3: return "belowLine3"
        case .belowLine4: return "belowLine4"
        case .belowLine5: return "belowLine5"
        case .belowLine6: return "belowLine6"
        }
    }
}
